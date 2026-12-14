import 'dart:async';

import '../core/module.dart';
import '../core/net.dart';
import 'media.dart';

class LyricLine {
  const LyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

/// "[01:23.45] words" lines; anything else is skipped.
List<LyricLine> parseLrc(String s) {
  final out = <LyricLine>[];
  final tag = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  for (final line in s.split('\n')) {
    final tags = tag.allMatches(line).toList();
    if (tags.isEmpty) continue;
    final text = line.replaceAll(tag, '').trim();
    for (final m in tags) {
      out.add(LyricLine(
          Duration(
              minutes: int.parse(m[1]!),
              seconds: int.parse(m[2]!),
              milliseconds: int.parse((m[3] ?? '0').padRight(3, '0'))),
          text));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// The line being sung at [at], or -1 before the first.
int lineAt(List<LyricLine> l, Duration at) {
  var i = -1;
  while (i + 1 < l.length && l[i + 1].at <= at) {
    i++;
  }
  return i;
}

/// Looks up lyrics for the playing track, only while they are shown.
class LyricsModule extends NotchModule {
  LyricsModule(this._net, this._media);

  final Net _net;
  final MediaModule _media;
  final _cache = <String, List<LyricLine>>{};
  bool shown = false, loading = false;
  String note = '';
  List<LyricLine> lines = [];
  String _for = '';

  @override
  String get id => 'lyrics';

  bool get allowed => _net.allowed('lyrics');

  @override
  Future<void> enable() async {
    await super.enable();
    _media.addListener(_check);
  }

  @override
  Future<void> disable() async {
    await super.disable();
    _media.removeListener(_check);
    _cache.clear();
    lines = [];
  }

  void show(bool v) {
    shown = v;
    notifyListeners();
    _check();
  }

  void _check() {
    if (!shown || !allowed || !_media.has) return;
    final key = '${_media.artist}\n${_media.title}';
    if (key == _for) return;
    _for = key;
    unawaited(_find(key));
  }

  Future<void> _find(String key) async {
    final hit = _cache[key];
    if (hit != null) {
      lines = hit;
      note = hit.isEmpty ? 'No lyrics found.' : '';
      notifyListeners();
      return;
    }
    lines = [];
    note = '';
    loading = true;
    notifyListeners();
    final url = Uri.https('lrclib.net', '/api/search', {
      'track_name': _media.title,
      if (_media.artist.isNotEmpty) 'artist_name': _media.artist,
    });
    List<LyricLine> found = [];
    try {
      final r = await _net.send('lyrics', 'GET', url);
      final j = r.json;
      if (j is List) found = _best(j, _media.duration.inSeconds);
      _cache[key] = found;
      if (_cache.length > 20) _cache.remove(_cache.keys.first);
      note = found.isEmpty ? 'No lyrics found.' : '';
    } on NetError catch (e) {
      note = e.offline ? 'No connection.' : 'Lyrics are not available now.';
      if (key == _for) _for = ''; // try again later
    }
    loading = false;
    if (key == '${_media.artist}\n${_media.title}') lines = found;
    notifyListeners();
  }

  // Timed lyrics whose length is closest to the track.
  static List<LyricLine> _best(List<dynamic> list, int seconds) {
    Map<dynamic, dynamic>? pick;
    num gap = double.infinity;
    for (final e in list.whereType<Map<dynamic, dynamic>>()) {
      final s = e['syncedLyrics'];
      if (s is! String || s.isEmpty) continue;
      final d = e['duration'] is num ? e['duration'] as num : 0;
      final g = seconds == 0 ? 0 : (d - seconds).abs();
      if (g < gap) {
        gap = g;
        pick = e;
      }
    }
    if (pick == null || (seconds > 0 && gap > 12)) return [];
    return parseLrc(pick['syncedLyrics'] as String);
  }
}
