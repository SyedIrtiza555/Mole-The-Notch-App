import 'dart:io';
import 'dart:math';

import 'file_tools.dart' show baseName, isTextFile;
import 'units.dart';

class LaunchItem {
  const LaunchItem(this.title, this.command, {this.hint = ''});
  final String title, command, hint;
}

const _builtIns = [
  LaunchItem('Up next', 'panel:planner', hint: 'Notch'),
  LaunchItem('Now playing', 'panel:media', hint: 'Notch'),
  LaunchItem('Clipboard history', 'panel:clipboard', hint: 'Notch'),
  LaunchItem('Snippets', 'panel:snippets', hint: 'Notch'),
  LaunchItem('Notes and stickies', 'panel:notes', hint: 'Notch'),
  LaunchItem('File shelf', 'panel:shelf', hint: 'Notch'),
  LaunchItem('Focus timer', 'panel:timer', hint: 'Notch'),
  LaunchItem('Time zones', 'panel:world', hint: 'Notch'),
  LaunchItem('Extensions', 'panel:extensions', hint: 'Notch'),
  LaunchItem('Open Planner', 'window:planner', hint: 'Window'),
  LaunchItem('Open Notes', 'window:notes', hint: 'Window'),
  LaunchItem('Open Teleprompter', 'window:teleprompter', hint: 'Window'),
  LaunchItem('Stick a file to the desktop', 'stick:', hint: 'Notes'),
  LaunchItem('Window controls', 'panel:windows', hint: 'Notch'),
  LaunchItem('Shortcut reference', 'panel:manual', hint: 'Notch'),
  LaunchItem('Notch settings', 'panel:settings', hint: 'Notch'),
  LaunchItem('Lock screen', 'action:sys:lock', hint: 'System'),
  LaunchItem('Task view', 'action:desktop:taskview', hint: 'System'),
  LaunchItem('Show desktop', 'action:desktop:show', hint: 'System'),
  LaunchItem('Mute microphone', 'action:mic:toggle', hint: 'Audio'),
  LaunchItem('Play or pause', 'action:media:toggle', hint: 'Media'),
  LaunchItem('Task Manager', 'open:taskmgr.exe', hint: 'System'),
  LaunchItem('Windows Settings', 'open:ms-settings:', hint: 'System'),
  LaunchItem('Quit Notch', 'quit', hint: 'Notch'),
];

const _engines = {
  'g': ('Google', 'https://www.google.com/search?q='),
  'yt': ('YouTube', 'https://www.youtube.com/results?search_query='),
  'gh': ('GitHub', 'https://github.com/search?q='),
  'w': ('Wikipedia', 'https://en.wikipedia.org/w/index.php?search='),
  'maps': ('Maps', 'https://www.google.com/maps/search/'),
};

final _host = RegExp(
    r'^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(:\d+)?([/?#]\S*)?$',
    caseSensitive: false);

List<LaunchItem> launcherResults(String query, List<LaunchItem> apps,
    {List<LaunchItem> extra = const []}) {
  final q = query.trim();
  if (q.isEmpty) return [..._builtIns.take(8)];
  final out = <LaunchItem>[];

  final u = convert(q);
  if (u != null) {
    out.add(LaunchItem('${tidy(u.to)} ${u.toUnit}', 'copy:${tidy(u.to)}',
        hint: 'Copy result'));
  }
  final n = u == null ? evaluate(q) : null;
  if (n != null) {
    final s = formatNumber(n);
    out.add(LaunchItem('= $s', 'copy:$s', hint: 'Copy result'));
  }
  // A pasted path, as Explorer's "Copy as path" gives it.
  final path = q.replaceAll('"', '');
  if (RegExp(r'^[A-Za-z]:\\').hasMatch(path) &&
      isTextFile(path) &&
      FileSystemEntity.isFileSync(path)) {
    out.add(LaunchItem('Stick ${baseName(path)} to the desktop', 'stick:$path',
        hint: 'Notes'));
  }
  if (RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(q)) {
    out.add(LaunchItem('Open $q', 'open:$q', hint: 'Browser'));
  } else if (n == null && _host.hasMatch(q)) {
    out.add(LaunchItem('Open $q', 'open:https://$q', hint: 'Browser'));
  }
  final sp = q.indexOf(' ');
  if (sp > 0) {
    final e = _engines[q.substring(0, sp).toLowerCase()];
    final term = q.substring(sp + 1).trim();
    if (e != null && term.isNotEmpty) {
      out.add(LaunchItem('Search ${e.$1} for “$term”',
          'open:${e.$2}${Uri.encodeQueryComponent(term)}',
          hint: e.$1));
    }
  }

  final scored = [
    for (final i in [...apps, ...extra, ..._builtIns])
      if (_score(q.toLowerCase(), i.title.toLowerCase()) case final s when s > 0)
        (s, i),
  ]..sort((a, b) {
      final c = b.$1.compareTo(a.$1);
      return c != 0 ? c : a.$2.title.length.compareTo(b.$2.title.length);
    });
  out.addAll(scored.take(8).map((e) => e.$2));
  out.add(LaunchItem('Search the web for “$q”',
      'open:https://www.google.com/search?q=${Uri.encodeQueryComponent(q)}',
      hint: 'Browser'));
  return out;
}

int _score(String q, String title) {
  if (title.startsWith(q)) return 4;
  if (title.contains(' $q')) return 3;
  if (title.contains(q)) return 2;
  final initials = title.split(' ').where((w) => w.isNotEmpty).map((w) => w[0]);
  if (q.length > 1 && initials.join().startsWith(q)) return 3;
  if (q.length < 3) return 0;
  var i = 0;
  for (var j = 0; j < title.length && i < q.length; j++) {
    if (title[j] == q[i]) i++;
  }
  return i == q.length ? 1 : 0;
}

/// Start Menu shortcuts, without blocking the UI.
Future<List<LaunchItem>> findApps(Map<String, String> env) async {
  final found = <String, LaunchItem>{};
  for (final root in [env['ProgramData'], env['APPDATA']]) {
    if (root == null) continue;
    final dir = Directory('$root\\Microsoft\\Windows\\Start Menu\\Programs');
    if (!await dir.exists()) continue;
    await for (final f in dir
        .list(recursive: true, followLinks: false)
        .handleError((_) {}, test: (e) => e is FileSystemException)) {
      final p = f.path;
      if (!p.toLowerCase().endsWith('.lnk')) continue;
      final name = p.substring(p.lastIndexOf('\\') + 1, p.length - 4);
      if (name.toLowerCase().contains('uninstall')) continue;
      found.putIfAbsent(
          name.toLowerCase(), () => LaunchItem(name, 'open:$p', hint: 'App'));
    }
  }
  return found.values.toList();
}

String formatNumber(double n) {
  if (n == n.roundToDouble() && n.abs() < 1e15) return n.toInt().toString();
  return double.parse(n.toStringAsPrecision(12)).toString();
}

/// Arithmetic only. Null unless [s] is a complete expression with an operator.
double? evaluate(String s) {
  final p = _Parser(s.replaceAll(RegExp(r'\s+'), ' ').trim());
  try {
    final v = p.sum();
    p.skip();
    return p.done && p.ops > 0 && v.isFinite ? v : null;
  } on FormatException {
    return null;
  }
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0, ops = 0, depth = 0;

  bool get done => i >= s.length;
  void skip() {
    while (!done && s[i] == ' ') {
      i++;
    }
  }

  bool take(String c) {
    skip();
    if (done || s[i] != c) return false;
    i++;
    return true;
  }

  double sum() {
    if (++depth > 64) throw const FormatException();
    var v = product();
    for (;;) {
      if (take('+')) {
        ops++;
        v += product();
      } else if (take('-')) {
        ops++;
        v -= product();
      } else {
        depth--;
        return v;
      }
    }
  }

  double product() {
    var v = unary();
    for (;;) {
      if (take('*')) {
        ops++;
        v *= unary();
      } else if (take('/')) {
        ops++;
        v /= unary();
      } else if (take('%')) {
        ops++;
        v %= unary();
      } else {
        return v;
      }
    }
  }

  double unary() {
    if (++depth > 64) throw const FormatException();
    final v = take('-') ? -unary() : power();
    depth--;
    return v;
  }

  double power() {
    final b = atom();
    if (!take('^')) return b;
    ops++;
    return pow(b, unary()).toDouble();
  }

  double atom() {
    if (take('(')) {
      final v = sum();
      if (!take(')')) throw const FormatException();
      return v;
    }
    skip();
    final start = i;
    while (!done && RegExp(r'[0-9.]').hasMatch(s[i])) {
      i++;
    }
    return double.parse(s.substring(start, i));
  }
}
