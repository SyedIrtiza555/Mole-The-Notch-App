/// Offline unit conversion for the palette: "12 in to cm", "72f c", "5 gb mb".
class Converted {
  const Converted(this.from, this.to, this.fromUnit, this.toUnit, this.ratio);
  final double from, to;
  final String fromUnit, toUnit;

  /// How many target units make one source unit, for the ruler; null when the
  /// scales start at different points, as temperatures do.
  final double? ratio;
}

/// name: (dimension, size in the base unit, offset, label)
final Map<String, (String, double, double, String)> _units = () {
  final m = <String, (String, double, double, String)>{};
  void add(String dim, double size, String label, String names,
      [double offset = 0]) {
    for (final n in [label.toLowerCase(), ...names.split(' ')]) {
      if (n.isNotEmpty) m[n] = (dim, size, offset, label);
    }
  }

  add('length', 1e-3, 'mm', 'millimetre millimetres millimeter millimeters');
  add('length', 1e-2, 'cm', 'centimetre centimetres centimeter centimeters');
  add('length', 1, 'm', 'metre metres meter meters');
  add('length', 1e3, 'km', 'kilometre kilometres kilometer kilometers');
  add('length', .0254, 'in', 'inch inches "');
  add('length', .3048, 'ft', 'foot feet');
  add('length', .9144, 'yd', 'yard yards');
  add('length', 1609.344, 'mi', 'mile miles');
  add('mass', 1e-6, 'mg', 'milligram milligrams');
  add('mass', 1e-3, 'g', 'gram grams');
  add('mass', 1, 'kg', 'kilo kilos kilogram kilograms');
  add('mass', 1e3, 't', 'tonne tonnes');
  add('mass', .45359237, 'lb', 'lbs pound pounds');
  add('mass', .028349523125, 'oz', 'ounce ounces');
  add('mass', 6.35029318, 'st', 'stone');
  add('volume', 1e-3, 'ml', 'millilitre millilitres milliliter milliliters');
  add('volume', 1, 'L', 'l litre litres liter liters');
  add('volume', 3.785411784, 'gal', 'gallon gallons');
  add('volume', .473176473, 'pt', 'pint pints');
  add('volume', .2365882365, 'cup', 'cups');
  add('volume', .01478676478125, 'tbsp', 'tablespoon tablespoons');
  add('volume', .00492892159375, 'tsp', 'teaspoon teaspoons');
  add('speed', 1, 'm/s', 'mps');
  add('speed', 1 / 3.6, 'km/h', 'kmh kph');
  add('speed', .44704, 'mph', '');
  add('speed', .514444, 'kn', 'knot knots');
  add('data', 1, 'B', 'b byte bytes');
  add('data', 1e3, 'kB', 'kilobyte kilobytes');
  add('data', 1e6, 'MB', 'megabyte megabytes');
  add('data', 1e9, 'GB', 'gigabyte gigabytes');
  add('data', 1e12, 'TB', 'terabyte terabytes');
  add('data', 1024, 'KiB', '');
  add('data', 1048576, 'MiB', '');
  add('data', 1073741824, 'GiB', '');
  add('time', 1, 's', 'sec secs second seconds');
  add('time', 60, 'min', 'mins minute minutes');
  add('time', 3600, 'h', 'hr hrs hour hours');
  add('time', 86400, 'day', 'd days');
  add('time', 604800, 'week', 'wk weeks');
  add('area', 1, 'm²', 'm2 sqm');
  add('area', .09290304, 'ft²', 'ft2 sqft');
  add('area', 1e4, 'ha', 'hectare hectares');
  add('area', 4046.8564224, 'acre', 'acres');
  add('area', 1e6, 'km²', 'km2');
  add('temp', 1, '°C', 'c celsius');
  add('temp', 5 / 9, '°F', 'f fahrenheit', -32);
  add('temp', 1, 'K', 'kelvin', -273.15);
  return m;
}();

final _ask = RegExp(
    r'^(-?\d+(?:\.\d+)?)\s*([a-z°"²/][a-z0-9°"²/]*)\s+(?:to\s+|in\s+|as\s+|=\s*)?([a-z°"²/][a-z0-9°"²/]*)$',
    caseSensitive: false);

/// Null unless [q] asks for a conversion between units of one kind.
Converted? convert(String q) {
  final m = _ask.firstMatch(q.trim());
  if (m == null) return null;
  final a = _units[m[2]!.toLowerCase()], b = _units[m[3]!.toLowerCase()];
  if (a == null || b == null || a.$1 != b.$1 || a.$4 == b.$4) return null;
  final v = double.parse(m[1]!);
  final out = (v + a.$3) * a.$2 / b.$2 - b.$3;
  return Converted(v, out, a.$4, b.$4, a.$1 == 'temp' ? null : a.$2 / b.$2);
}

/// Enough digits to be useful, without noise.
String tidy(double n) {
  if (n == 0) return '0';
  final a = n.abs();
  if (a >= 1e15 || a < 1e-6) return n.toStringAsExponential(4);
  if (n == n.roundToDouble()) return n.toInt().toString();
  var s = a >= 1e6 ? n.toStringAsFixed(0) : n.toStringAsPrecision(6);
  if (s.contains('e')) s = n.toStringAsFixed(8);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}
