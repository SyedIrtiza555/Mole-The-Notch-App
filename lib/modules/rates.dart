import 'dart:async';

import '../core/module.dart';
import '../core/net.dart';
import '../core/store.dart';
import 'units.dart' show tidy;

class Currency {
  const Currency(this.code, this.sign, this.name, this.tint);
  final String code, sign, name;
  final int tint;
}

/// Names and signs for the ones people type most; every other code still works.
const currencies = <Currency>[
  Currency('USD', '\$', 'US dollar', 0xFF1F5B3A),
  Currency('EUR', '€', 'Euro', 0xFF24466A),
  Currency('GBP', '£', 'Pound', 0xFF5A2440),
  Currency('JPY', '¥', 'Yen', 0xFF5A3512),
  Currency('AED', 'د', 'Dirham, fixed to the dollar', 0xFF17463C),
  Currency('INR', '₹', 'Indian rupee', 0xFF3A3222),
  Currency('BDT', '৳', 'Taka', 0xFF17463C),
  Currency('PKR', '₨', 'Pakistani rupee', 0xFF1F5B3A),
  Currency('CNY', '¥', 'Yuan', 0xFF5A1E1E),
  Currency('AUD', '\$', 'Australian dollar', 0xFF24466A),
  Currency('CAD', '\$', 'Canadian dollar', 0xFF5A1E1E),
  Currency('CHF', '₣', 'Swiss franc', 0xFF5A1E1E),
  Currency('SGD', '\$', 'Singapore dollar', 0xFF5A2440),
  Currency('HKD', '\$', 'Hong Kong dollar', 0xFF5A1E1E),
  Currency('KRW', '₩', 'Won', 0xFF24466A),
  Currency('SAR', '﷼', 'Riyal, fixed to the dollar', 0xFF1F5B3A),
  Currency('QAR', '﷼', 'Qatari riyal, fixed to the dollar', 0xFF5A2440),
  Currency('TRY', '₺', 'Lira', 0xFF5A1E1E),
  Currency('BRL', 'R\$', 'Real', 0xFF1F5B3A),
  Currency('MXN', '\$', 'Mexican peso', 0xFF1F5B3A),
  Currency('ZAR', 'R', 'Rand', 0xFF3A3222),
  Currency('MYR', 'RM', 'Ringgit', 0xFF24466A),
  Currency('THB', '฿', 'Baht', 0xFF24466A),
  Currency('IDR', 'Rp', 'Rupiah', 0xFF5A1E1E),
  Currency('SEK', 'kr', 'Swedish krona', 0xFF24466A),
  Currency('NOK', 'kr', 'Norwegian krone', 0xFF5A1E1E),
  Currency('DKK', 'kr', 'Danish krone', 0xFF5A1E1E),
  Currency('PLN', 'zł', 'Złoty', 0xFF5A1E1E),
  Currency('EGP', 'E£', 'Egyptian pound', 0xFF3A3222),
  Currency('KES', 'KSh', 'Kenyan shilling', 0xFF1F5B3A),
  Currency('NZD', '\$', 'New Zealand dollar', 0xFF24466A),
];

/// Units per US dollar for currencies whose government fixes the rate.
const pegged = <String, double>{
  'AED': 3.6725,
  'SAR': 3.75,
  'QAR': 3.64,
  'OMR': .3845,
  'BHD': .376,
  'USD': 1,
};

const _words = {
  'dollar': 'USD', 'dollars': 'USD', 'euro': 'EUR', 'euros': 'EUR', //
  'pound': 'GBP', 'pounds': 'GBP', 'yen': 'JPY', 'taka': 'BDT',
  'rupee': 'INR', 'rupees': 'INR', 'dirham': 'AED', 'dirhams': 'AED',
  'yuan': 'CNY', 'riyal': 'SAR',
  '\$': 'USD', '€': 'EUR', '£': 'GBP', '¥': 'JPY', '₹': 'INR', '৳': 'BDT',
};

/// "50 usd to eur", "€20 in bdt", "100 yen". A null [to] means the pinned ones.
({double amount, String from, String? to})? askedRate(
    String q, bool Function(String code) known) {
  final m = RegExp(
          r'^([$€£¥₹৳])?\s*(\d+(?:[.,]\d+)?)\s*([a-z]{3,8}|[$€£¥₹৳])?(?:\s+(?:to\s+|in\s+|as\s+)?([a-z]{3,8}|[$€£¥₹৳]))?$',
          caseSensitive: false)
      .firstMatch(q.trim());
  if (m == null) return null;
  String? code(String? s) {
    if (s == null) return null;
    final w = _words[s.toLowerCase()] ?? s.toUpperCase();
    return known(w) ? w : null;
  }

  final sign = code(m[1]);
  final from = sign ?? code(m[3]);
  // With a leading sign, "$50 eur" names the target.
  final raw = sign != null && m[4] == null ? m[3] : m[4];
  final to = code(raw);
  if (from == null || (raw != null && to == null) || from == to) return null;
  return (
    amount: double.parse(m[2]!.replaceAll(',', '.')),
    from: from,
    to: to,
  );
}

class RatesModule extends NotchModule {
  RatesModule(this._store, this._net, {DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _save = DebouncedSave(_store, _toJson);
  }

  static final _url = Uri.parse('https://open.er-api.com/v6/latest/USD');
  static const fresh = Duration(hours: 12), _retry = Duration(minutes: 5);

  final JsonStore _store;
  final Net _net;
  final DateTime Function() _now;
  late final DebouncedSave _save;

  /// Units per US dollar.
  Map<String, double> rates = {};
  DateTime? at;
  bool offline = false, loading = false;
  DateTime? _tried;
  List<String> pins = ['EUR', 'GBP', 'AED'];
  List<String> recent = [];

  /// One reading a day for currencies that were used, oldest first.
  List<(int day, Map<String, double> rates)> history = [];

  @override
  String get id => 'rates';

  bool get on => _net.allowed('rates');
  bool known(String c) => rates.containsKey(c) || pegged.containsKey(c) ||
      currencies.any((e) => e.code == c);

  Object _toJson() => {
        'rates': rates,
        'at': at?.millisecondsSinceEpoch,
        'pins': pins,
        'recent': recent,
        'history': [for (final (d, r) in history) {'d': d, 'r': r}],
      };

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    if (j is! Map) return;
    Map<String, double> read(Object? o) => {
          if (o is Map)
            for (final e in o.entries)
              if (e.key is String && e.value is num && (e.value as num) > 0)
                e.key as String: (e.value as num).toDouble(),
        };
    List<String> codes(Object? o, int max) => [
          if (o is List)
            for (final c in o.whereType<String>())
              if (RegExp(r'^[A-Z]{3}$').hasMatch(c)) c,
        ].take(max).toList();
    rates = read(j['rates']);
    if (j['at'] is int) {
      at = DateTime.fromMillisecondsSinceEpoch(j['at'] as int);
    }
    final p = codes(j['pins'], 8);
    if (p.isNotEmpty) pins = p;
    recent = codes(j['recent'], 8);
    if (j['history'] is List) {
      history = [
        for (final h in (j['history'] as List).whereType<Map<dynamic, dynamic>>())
          if (h['d'] is int) (h['d'] as int, read(h['r'])),
      ];
    }
    notifyListeners();
  }

  double? rate(String code) => pegged[code] ?? rates[code];

  double? convert(double v, String from, String to) {
    final a = rate(from), b = rate(to);
    return a == null || b == null ? null : v / a * b;
  }

  bool fixed(String from, String to) =>
      pegged.containsKey(from) && pegged.containsKey(to);

  /// How old the rates are, as people say it.
  String age(String from, String to) {
    if (fixed(from, to)) return 'Fixed';
    final a = at;
    if (a == null) return '';
    final n = _now();
    final days = DateTime(n.year, n.month, n.day)
        .difference(DateTime(a.year, a.month, a.day))
        .inDays;
    if (days <= 0) {
      return '${a.hour.toString().padLeft(2, '0')}:${a.minute.toString().padLeft(2, '0')}';
    }
    return days == 1 ? 'Yesterday' : '$days days ago';
  }

  /// The stored readings of one pair, for a sparkline.
  List<double> trail(String from, String to) => [
        for (final (_, r) in history)
          if ((pegged[from] ?? r[from], pegged[to] ?? r[to])
              case (final a?, final b?))
            b / a,
      ];

  void used(String from, String? to) {
    for (final c in [from, ?to]) {
      recent
        ..remove(c)
        ..insert(0, c);
    }
    if (recent.length > 8) recent.length = 8;
    _save.touch();
  }

  void togglePin(String code) {
    if (!pins.remove(code)) {
      pins.add(code);
      if (pins.length > 8) pins.removeAt(0);
    }
    _save.touch();
    notifyListeners();
  }

  /// Fetches when the rates are old. Failing keeps the old ones.
  Future<void> refresh({bool force = false}) async {
    if (!enabled || !on || loading) return;
    final n = _now();
    if (!force && at != null && n.difference(at!) < fresh) return;
    if (!force && _tried != null && n.difference(_tried!) < _retry) return;
    _tried = n;
    loading = true;
    notifyListeners();
    try {
      final r = await _net.send('rates', 'GET', _url);
      final j = r.json;
      final m = j is Map ? j['rates'] : null;
      if (r.status != 200 || m is! Map || m['USD'] == null) {
        throw const NetError(502, 'Unexpected answer');
      }
      rates = {
        for (final e in m.entries)
          if (e.key is String && e.value is num && (e.value as num) > 0)
            e.key as String: (e.value as num).toDouble(),
      };
      at = n;
      offline = false;
      _remember(n);
      _save.touch();
    } on NetError {
      offline = true;
    }
    loading = false;
    notifyListeners();
  }

  void _remember(DateTime n) {
    final day = DateTime.utc(n.year, n.month, n.day).millisecondsSinceEpoch ~/
        86400000;
    final keep = {...pins, ...recent, 'EUR', 'GBP'};
    history
      ..removeWhere((h) => h.$1 == day)
      ..add((day, {
        for (final c in keep)
          c: ?rates[c],
      }));
    if (history.length > 60) history.removeRange(0, history.length - 60);
  }

  @override
  Future<void> disable() async {
    await super.disable();
    if (_save.pending) await _save.flush();
    rates = {};
  }

  @override
  void dispose() {
    _save.cancel();
    super.dispose();
  }
}

/// Money: two decimals, thousands grouped, more digits when tiny.
String money(double v) {
  if (v != 0 && v.abs() < .1) return tidy(v);
  final whole = v.abs() >= 1000;
  final s = v.toStringAsFixed(whole ? 0 : 2);
  final p = s.split('.');
  final g = p[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return p.length > 1 ? '$g.${p[1]}' : g;
}
