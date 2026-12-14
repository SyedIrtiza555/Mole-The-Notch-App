import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Path;

import 'package:flutter/services.dart' show rootBundle;

import '../core/icons.dart' show parsePath;
import '../core/module.dart';
import '../core/store.dart';
import '../core/sys.dart';

class City {
  City(this.name, this.zone, this.lon, this.lat, this.art, this.soft);
  final String name, zone;
  final double lon, lat;

  /// A landmark as two path strings: outline and lighter detail.
  final String art, soft;
  late final Path outline = parsePath(art);
  late final Path detail = parsePath(soft);
}

/// The map and the landmark drawings, read only while the clock is open.
class WorldData {
  WorldData(this.w, this.h, this.step, this.x0, this.rows, this.cities);
  final double w, h, step, x0;
  final List<(double, String)> rows;
  final List<City> cities;

  static Future<WorldData> load() async =>
      parse(await rootBundle.loadString('assets/world.json', cache: false));

  static WorldData parse(String text) {
    final j = jsonDecode(text) as Map;
    double n(Object? v) => (v! as num).toDouble();
    return WorldData(n(j['w']), n(j['h']), n(j['step']), n(j['x0']), [
      for (final r in j['rows'] as List) (n((r as List)[0]), r[1] as String),
    ], [
      for (final c in (j['cities'] as List).cast<Map<dynamic, dynamic>>())
        City(c['n'] as String, c['z'] as String, n(c['lo']), n(c['la']),
            c['a'] as String, c['b'] as String),
    ]);
  }
}

/// Names and zones are small enough to keep; the drawings are not.
const cityZones = <String, String>{
  'New York': 'America/New_York',
  'Washington': 'America/New_York',
  'San Francisco': 'America/Los_Angeles',
  'Toronto': 'America/Toronto',
  'Ottawa': 'America/Toronto',
  'Mexico City': 'America/Mexico_City',
  'Brasília': 'America/Sao_Paulo',
  'Rio': 'America/Sao_Paulo',
  'Buenos Aires': 'America/Argentina/Buenos_Aires',
  'London': 'Europe/London',
  'Lisbon': 'Europe/Lisbon',
  'Madrid': 'Europe/Madrid',
  'Paris': 'Europe/Paris',
  'Amsterdam': 'Europe/Amsterdam',
  'Berlin': 'Europe/Berlin',
  'Rome': 'Europe/Rome',
  'Athens': 'Europe/Athens',
  'Istanbul': 'Europe/Istanbul',
  'Moscow': 'Europe/Moscow',
  'Cairo': 'Africa/Cairo',
  'Nairobi': 'Africa/Nairobi',
  'Cape Town': 'Africa/Johannesburg',
  'Riyadh': 'Asia/Riyadh',
  'Dubai': 'Asia/Dubai',
  'Islamabad': 'Asia/Karachi',
  'New Delhi': 'Asia/Kolkata',
  'Dhaka': 'Asia/Dhaka',
  'Bangkok': 'Asia/Bangkok',
  'Kuala Lumpur': 'Asia/Kuala_Lumpur',
  'Singapore': 'Asia/Singapore',
  'Jakarta': 'Asia/Jakarta',
  'Hong Kong': 'Asia/Hong_Kong',
  'Beijing': 'Asia/Shanghai',
  'Shanghai': 'Asia/Shanghai',
  'Seoul': 'Asia/Seoul',
  'Tokyo': 'Asia/Tokyo',
  'Sydney': 'Australia/Sydney',
  'Auckland': 'Pacific/Auckland',
};

/// Where the sun is overhead: declination in radians, longitude in degrees.
({double dec, double lon}) sunAt(DateTime utc) {
  final start = DateTime.utc(utc.year);
  final n = utc.difference(start).inMinutes / 1440;
  return (
    dec: -23.44 * cos(2 * pi * (n + 10) / 365) * pi / 180,
    lon: (12 - utc.hour - utc.minute / 60) * 15,
  );
}

/// The sine of the sun's height over a place; below zero is night.
double sunHeight(DateTime utc, double lon, double lat) {
  final s = sunAt(utc);
  const r = pi / 180;
  return sin(lat * r) * sin(s.dec) +
      cos(lat * r) * cos(s.dec) * cos((lon - s.lon) * r);
}

class WorldModule extends NotchModule {
  WorldModule(this._store, this._sys, {DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _save = DebouncedSave(
        _store, () => {'pins': pins, 'selected': selected, 'home': homeZone});
  }

  static const maxPins = 5;

  final JsonStore _store;
  final Sys _sys;
  final DateTime Function() _now;
  late final DebouncedSave _save;

  List<String> pins = ['New York', 'London', 'Cairo', 'Tokyo', 'Sydney'];
  String selected = 'London';

  /// The zone this PC was first seen in; a different one now means travel.
  String homeZone = '', zoneNow = '';
  final _offsets = <String, int>{}; // minutes, for the last moment asked
  int _asked = 0;

  bool get away =>
      homeZone.isNotEmpty && zoneNow.isNotEmpty && zoneNow != homeZone;

  @override
  String get id => 'world';

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    if (j is Map) {
      final p = j['pins'];
      if (p is List) {
        final l = [
          for (final c in p.whereType<String>())
            if (cityZones.containsKey(c)) c,
        ];
        if (l.isNotEmpty) pins = l.take(maxPins).toList();
      }
      if (cityZones.containsKey(j['selected'])) {
        selected = j['selected'] as String;
      }
      if (j['home'] is String) homeZone = j['home'] as String;
    }
    if (!pins.contains(selected)) selected = pins.first;
    zoneNow = await _sys.localZone();
    if (homeZone.isEmpty && zoneNow.isNotEmpty) {
      homeZone = zoneNow;
      _save.touch();
    }
    notifyListeners();
  }

  /// Reads every needed offset for [at]; older answers never overwrite newer.
  Future<void> refresh([DateTime? at]) async {
    final ask = ++_asked;
    final names = cityZones.keys.toList();
    final l = await _sys.zoneOffsets(
        [for (final n in names) cityZones[n]!], at ?? _now());
    if (ask != _asked) return;
    for (var i = 0; i < names.length; i++) {
      final o = l[i];
      if (o != null) _offsets[names[i]] = o;
    }
    notifyListeners();
  }

  int? offsetOf(String city) => _offsets[city];

  /// Wall time in a city, as a UTC-typed value for reading its parts.
  DateTime? timeIn(String city, [DateTime? at]) {
    final o = _offsets[city];
    return o == null ? null : (at ?? _now()).toUtc().add(Duration(minutes: o));
  }

  void select(String city) {
    selected = city;
    _changed();
  }

  /// Adds or removes a city. A sixth replaces the first that is not selected.
  void toggle(String city, Map<String, double> lon) {
    if (pins.contains(city)) {
      if (pins.length < 2) return;
      pins.remove(city);
      if (selected == city) selected = pins.first;
    } else {
      if (pins.length >= maxPins) {
        pins.remove(pins.firstWhere((p) => p != selected));
      }
      pins.add(city);
    }
    pins.sort((a, b) => (lon[a] ?? 0).compareTo(lon[b] ?? 0));
    _changed();
  }

  void _changed() {
    _save.touch();
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    if (_save.pending) await _save.flush();
  }

  @override
  void dispose() {
    _save.cancel();
    super.dispose();
  }
}
