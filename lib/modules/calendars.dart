import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/net.dart';
import '../core/oauth.dart';
import '../core/sys.dart';
import 'file_tools.dart' show baseName, stemOf;
import 'ics.dart';
import 'planner.dart';
import 'planner_doc.dart';

/// App registrations for calendar accounts. Empty means not set up.
class CalendarKeys {
  const CalendarKeys(
      {this.googleId = '', this.googleSecret = '', this.microsoftId = ''});
  final String googleId, googleSecret, microsoftId;

  static CalendarKeys fromJson(Object? j) {
    String s(String k) => j is Map && j[k] is String ? j[k] as String : '';
    return CalendarKeys(
        googleId: s('googleClientId'),
        googleSecret: s('googleClientSecret'),
        microsoftId: s('microsoftClientId'));
  }
}

/// Files, links and accounts that feed the planner. Read only.
class Calendars {
  Calendars(this._planner, this._net, this._sys, this._tokens,
      {this.keys = const CalendarKeys(),
      this.openUrl,
      this.ports = Loopback.ports,
      DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final PlannerModule _planner;
  final Net _net;
  final Sys _sys;
  final File _tokens;
  CalendarKeys keys;
  final void Function(String url)? openUrl;
  final List<int> ports;
  final DateTime Function() _now;
  bool busy = false;
  Loopback? _back;

  /// The browser has the sign-in; it can still be cancelled here.
  bool get waiting => _back != null;
  void cancel() => _back?.close();
  String error = '';
  void Function()? onChange;
  Timer? _hourly;

  static const past = 60, ahead = 400;

  void start() {
    _hourly?.cancel();
    _hourly =
        Timer.periodic(const Duration(hours: 1), (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void stop() {
    _hourly?.cancel();
    cancel();
  }

  Future<List<int?>> _zones(String zone, List<DateTime> at) =>
      _sys.zoneTable(zone, at);

  Future<IcsCalendar> _read(String text, String id) {
    final today = dayOf(_now());
    return parseIcs(text,
        cal: id, fromDay: today - past, toDay: today + ahead, zones: _zones);
  }

  Future<void> _try(Future<void> Function() f) async {
    if (busy) return;
    busy = true;
    error = '';
    onChange?.call();
    try {
      await f();
    } on IcsError catch (e) {
      error = e.message;
    } on NetError catch (e) {
      error = e.message;
    } on FileSystemException {
      error = 'That file could not be read.';
    } finally {
      busy = false;
      onChange?.call();
    }
  }

  void _put(PlanCal c, List<PlanItem> items) {
    _planner.run({'op': 'putCal', 'cal': c.toJson()});
    _planner.run({
      'op': 'fillCal',
      'cal': c.id,
      'items': [for (final i in items) i.toJson()],
    });
  }

  /// Opens a copy of an .ics file as its own calendar.
  Future<void> addFile(String path) => _try(() async {
        final f = File(path);
        if (await f.length() > 20 << 20) {
          throw const IcsError('That file is larger than 20 MB.');
        }
        final id = 'f${newPlanId()}';
        final r = await _read(
            utf8.decode(await f.readAsBytes(), allowMalformed: true), id);
        _put(
            PlanCal(
                id: id,
                name: r.name.isEmpty ? stemOf(path) : r.name,
                emoji: '📄',
                kind: CalKind.file,
                source: baseName(path),
                checked: _now().millisecondsSinceEpoch),
            r.items);
      });

  /// Follows an address that serves .ics.
  Future<void> subscribe(String address) => _try(() async {
        final a = address.trim().replaceFirst(RegExp(r'^webcal://'), 'https://');
        final u = Uri.tryParse(a);
        if (u == null || u.host.isEmpty || u.scheme != 'https') {
          throw const IcsError('Enter a link that starts with https or webcal.');
        }
        if (_planner.doc.cals.any((c) => c.source == a)) {
          throw const IcsError('You already follow that link.');
        }
        final id = 'l${newPlanId()}';
        final r = await _read(await _get(u), id);
        _put(
            PlanCal(
                id: id,
                name: r.name.isEmpty ? u.host : r.name,
                emoji: '🔗',
                kind: CalKind.link,
                source: a,
                checked: _now().millisecondsSinceEpoch),
            r.items);
      });

  Future<String> _get(Uri u) async {
    final r = await _net.send('calendars', 'GET', u);
    if (r.status != 200) {
      throw NetError(r.status, 'The link answered ${r.status}.');
    }
    return r.body;
  }

  /// Reads links and accounts again.
  Future<void> refresh() async {
    final list = [
      for (final c in _planner.doc.cals)
        if (c.kind != CalKind.local && c.kind != CalKind.file) c,
    ];
    if (list.isEmpty) return;
    await _try(() async {
      for (final c in list) {
        try {
          final items = c.kind == CalKind.link
              ? (await _read(await _get(Uri.parse(c.source)), c.id)).items
              : await _account(c);
          _put(
              PlanCal.fromJson(c.toJson())!
                ..checked = _now().millisecondsSinceEpoch
                ..error = '',
              items);
        } on NetError catch (e) {
          // Keep what was read before; only say why it is old.
          _planner.run({
            'op': 'putCal',
            'cal': (PlanCal.fromJson(c.toJson())!..error = e.message).toJson(),
          });
        } on IcsError catch (e) {
          _planner.run({
            'op': 'putCal',
            'cal': (PlanCal.fromJson(c.toJson())!..error = e.message).toJson(),
          });
        }
      }
    });
  }

  void addLocal(String name) {
    final n = name.trim();
    if (n.isEmpty) return;
    _planner.run({
      'op': 'putList',
      'list': PlanList(id: 'l${newPlanId()}', name: n).toJson(),
    });
  }

  void remove(String id) {
    _planner.run({'op': 'delCal', 'cal': id});
    unawaited(_forget(id));
  }

  /// Copies a read-only calendar's items into Personal, where they can change.
  void keepAsMine(String id) {
    for (final i in [..._planner.doc.items]) {
      if (i.cal != id) continue;
      final j = i.toJson()
        ..['id'] = newPlanId()
        ..['cal'] = '';
      _planner.run({'op': 'put', 'item': j});
    }
    remove(id);
  }

  Future<void> export(String path) => _try(() async {
        final mine = [
          for (final i in _planner.doc.items)
            if (!_planner.doc.readOnly(i) && i.live && !i.wont) i,
        ];
        await File(path)
            .writeAsString(writeIcs(mine, stamp: _now()), flush: true);
      });

  // ---------------------------------------------------------------- accounts

  bool hasKeys(CalKind k) => k == CalKind.google
      ? keys.googleId.isNotEmpty
      : keys.microsoftId.isNotEmpty;

  Future<Map<String, Object?>> _secrets() async {
    try {
      final b = await _sys.unprotect(await _tokens.readAsBytes());
      final j = b.isEmpty ? null : jsonDecode(utf8.decode(b));
      return j is Map ? j.cast<String, Object?>() : {};
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    }
  }

  Future<void> _seal(Map<String, Object?> m) async {
    final b = await _sys.protect(Uint8List.fromList(utf8.encode(jsonEncode(m))));
    if (b.isEmpty) return;
    await _tokens.parent.create(recursive: true);
    await _tokens.writeAsBytes(b, flush: true);
  }

  Future<void> _forget(String id) async {
    final m = await _secrets();
    if (m.remove(id) != null) await _seal(m);
  }

  static const _google = 'https://www.googleapis.com/auth/calendar.readonly';
  static const _ms = 'offline_access Calendars.Read';

  /// Sign-in happens in the person's own browser.
  Future<void> connect(CalKind kind) => _try(() async {
        if (!hasKeys(kind)) {
          throw NetError(400,
              '${kind == CalKind.google ? 'Google' : 'Outlook'} is not set up in this build yet.');
        }
        final back = await Loopback.start(ports: ports);
        final key = Pkce(), state = Pkce().verifier;
        final google = kind == CalKind.google;
        final q = Uri(queryParameters: {
          'client_id': google ? keys.googleId : keys.microsoftId,
          'redirect_uri': back.redirect,
          'response_type': 'code',
          'scope': google ? _google : _ms,
          'code_challenge': key.challenge,
          'code_challenge_method': 'S256',
          'state': state,
          if (google) ...{'access_type': 'offline', 'prompt': 'consent'},
        }).query;
        openUrl?.call(google
            ? 'https://accounts.google.com/o/oauth2/v2/auth?$q'
            : 'https://login.microsoftonline.com/common/oauth2/v2.0/authorize?$q');
        _back = back;
        onChange?.call();
        final String code;
        try {
          code = await back.code(state: state);
        } finally {
          _back = null;
        }
        final t = await _token(kind, {
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': back.redirect,
          'code_verifier': key.verifier,
        });
        final refresh = t['refresh_token'];
        if (refresh is! String) {
          throw const NetError(400, 'The sign-in was not complete.');
        }
        final id = '${google ? 'g' : 'o'}${newPlanId()}';
        await _seal({...await _secrets(), id: refresh});
        final c = PlanCal(
            id: id,
            name: google ? 'Google' : 'Outlook',
            emoji: '💼',
            kind: kind,
            checked: _now().millisecondsSinceEpoch);
        _put(c, await _events(c, t['access_token'] as String));
      });

  Future<Map<dynamic, dynamic>> _token(
      CalKind kind, Map<String, String> form) async {
    final google = kind == CalKind.google;
    final r = await _net.send(
      'calendars',
      'POST',
      Uri.parse(google
          ? 'https://oauth2.googleapis.com/token'
          : 'https://login.microsoftonline.com/common/oauth2/v2.0/token'),
      headers: {'content-type': 'application/x-www-form-urlencoded'},
      body: Uri(queryParameters: {
        'client_id': google ? keys.googleId : keys.microsoftId,
        if (google && keys.googleSecret.isNotEmpty)
          'client_secret': keys.googleSecret,
        ...form,
      }).query,
    );
    final j = r.json;
    if (r.status != 200 || j is! Map || j['access_token'] is! String) {
      throw NetError(r.status, 'Sign in to this calendar again.');
    }
    return j;
  }

  Future<List<PlanItem>> _account(PlanCal c) async {
    final m = await _secrets();
    final refresh = m[c.id];
    if (refresh is! String) {
      throw const NetError(401, 'Sign in to this calendar again.');
    }
    final t = await _token(c.kind,
        {'grant_type': 'refresh_token', 'refresh_token': refresh});
    if (t['refresh_token'] case final String next when next != refresh) {
      await _seal({...m, c.id: next});
    }
    return _events(c, t['access_token'] as String);
  }

  Future<List<PlanItem>> _events(PlanCal c, String token) async {
    final from = _now().subtract(const Duration(days: past)).toUtc();
    final to = _now().add(const Duration(days: ahead)).toUtc();
    final google = c.kind == CalKind.google;
    Uri? url = google
        ? Uri.https('www.googleapis.com', '/calendar/v3/calendars/primary/events', {
            'singleEvents': 'true',
            'maxResults': '2500',
            'timeMin': from.toIso8601String(),
            'timeMax': to.toIso8601String(),
          })
        : Uri.https('graph.microsoft.com', '/v1.0/me/calendarView', {
            'startDateTime': from.toIso8601String(),
            'endDateTime': to.toIso8601String(),
            '\$top': '500',
            '\$select':
                'id,subject,start,end,isAllDay,location,onlineMeeting,webLink,isCancelled',
          });
    final out = <PlanItem>[];
    for (var page = 0; url != null && page < 10; page++) {
      final r = await _net.send('calendars', 'GET', url, headers: {
        'authorization': 'Bearer $token',
        if (!google) 'prefer': 'outlook.timezone="UTC"',
      });
      final j = r.json;
      if (r.status != 200 || j is! Map) {
        throw NetError(r.status, 'The calendar answered ${r.status}.');
      }
      final list = (j[google ? 'items' : 'value'] as List? ?? const [])
          .whereType<Map<dynamic, dynamic>>();
      for (final e in list) {
        out.addAll(google ? googleItems(e, c.id) : outlookItems(e, c.id));
      }
      final next = j[google ? 'nextPageToken' : '@odata.nextLink'];
      url = next is! String
          ? null
          : google
              ? url.replace(
                  queryParameters: {...url.queryParameters, 'pageToken': next})
              : Uri.parse(next);
      // A next link must stay with the service that gave it.
      if (url != null && !google && url.host != 'graph.microsoft.com') url = null;
    }
    return out;
  }
}

List<PlanItem> _spread(String cal, String id, String title, DateTime start,
    DateTime end, bool allDay, String url, String place) {
  if (allDay) {
    final first = dayOf(start);
    final n = (dayOf(end) - first).clamp(1, 60);
    return [
      for (var d = first; d < first + n; d++)
        PlanItem(
            id: '$cal:$id:$d',
            kind: PlanKind.event,
            title: title,
            emoji: '🗓️',
            day: d,
            place: place,
            url: url,
            cal: cal),
    ];
  }
  final s = start.toLocal();
  return [
    PlanItem(
        id: '$cal:$id',
        kind: PlanKind.event,
        title: title,
        emoji: '🗓️',
        day: dayOf(s),
        start: s.hour * 60 + s.minute,
        len: end.difference(start).inMinutes.clamp(15, 1440),
        place: place,
        url: url,
        cal: cal),
  ];
}

List<PlanItem> googleItems(Map<dynamic, dynamic> e, String cal) {
  if (e['status'] == 'cancelled' || e['id'] is! String) return const [];
  final s = e['start'], t = e['end'];
  if (s is! Map || t is! Map) return const [];
  final day = s['date'] is String;
  final a = DateTime.tryParse('${s[day ? 'date' : 'dateTime']}');
  final b = DateTime.tryParse('${t[day ? 'date' : 'dateTime']}');
  if (a == null || b == null) return const [];
  return _spread(
      cal,
      e['id'] as String,
      e['summary'] as String? ?? 'Busy',
      a,
      b,
      day,
      e['hangoutLink'] as String? ?? '',
      (e['location'] as String? ?? '').split('\n').first);
}

List<PlanItem> outlookItems(Map<dynamic, dynamic> e, String cal) {
  if (e['isCancelled'] == true || e['id'] is! String) return const [];
  final s = e['start'], t = e['end'];
  if (s is! Map || t is! Map) return const [];
  // Asked for in UTC, written without a zone.
  DateTime? at(Object? v) => DateTime.tryParse('${v}Z'.replaceAll('ZZ', 'Z'));
  final a = at(s['dateTime']), b = at(t['dateTime']);
  if (a == null || b == null) return const [];
  final meet = e['onlineMeeting'];
  final where = e['location'];
  return _spread(
      cal,
      e['id'] as String,
      e['subject'] as String? ?? 'Busy',
      a,
      b,
      e['isAllDay'] == true,
      meet is Map ? meet['joinUrl'] as String? ?? '' : '',
      where is Map ? where['displayName'] as String? ?? '' : '');
}
