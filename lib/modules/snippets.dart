import 'dart:async';

import '../core/bridge.dart';
import '../core/module.dart';
import '../core/store.dart';

class Snippet {
  const Snippet(this.title, this.body);
  final String title, body;
  Map<String, Object> toJson() => {'title': title, 'body': body};
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Replaces placeholders in one pass, so inserted text is never re-expanded.
String expandSnippet(String body,
        {required DateTime now, required String clipboard}) =>
    body.replaceAllMapped(
        RegExp(r'\{(date|time|clipboard)\}'),
        (m) => switch (m[1]) {
              'date' => '${now.year}-${_two(now.month)}-${_two(now.day)}',
              'time' => '${_two(now.hour)}:${_two(now.minute)}',
              _ => clipboard,
            });

class SnippetsModule extends NotchModule {
  SnippetsModule(this._bridge, this._store, {required this.lastClip}) {
    _save = DebouncedSave(_store, () => [for (final s in items) s.toJson()]);
  }

  final Bridge _bridge;
  final JsonStore _store;
  final String Function() lastClip;
  late final DebouncedSave _save;
  List<Snippet> items = [];

  @override
  String get id => 'snippets';

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    items = j is List
        ? [
            for (final s in j)
              if (s is Map && s['title'] is String && s['body'] is String)
                Snippet(s['title'] as String, s['body'] as String),
          ]
        : [
            const Snippet('Today', '{date}'),
            const Snippet('Date and time', '{date} {time}'),
            const Snippet('Quote clipboard', '"{clipboard}"'),
          ];
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    if (_save.pending) await _save.flush();
    items = [];
    notifyListeners();
  }

  /// Adds, or replaces the item at [index]. False when a field is blank.
  bool put(int? index, String title, String body) {
    if (title.trim().isEmpty || body.isEmpty) return false;
    final s = Snippet(title.trim(), body);
    if (index == null) {
      items.insert(0, s);
    } else {
      items[index] = s;
    }
    _changed();
    return true;
  }

  void remove(Snippet s) {
    items.remove(s);
    _changed();
  }

  void paste(Snippet s) => unawaited(_bridge.call<void>('paste', {
        'text':
            expandSnippet(s.body, now: DateTime.now(), clipboard: lastClip()),
        'restore': true,
      }));

  Future<void> flush() => _save.flush();

  void _changed() {
    _save.touch();
    notifyListeners();
  }

  @override
  void dispose() {
    _save.cancel();
    super.dispose();
  }
}
