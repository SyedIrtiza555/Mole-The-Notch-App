import '../core/module.dart';
import '../core/store.dart';
import '../core/sys.dart';
import 'widgets_doc.dart';

/// The home panel's layouts, and which one to show.
class WidgetsModule extends NotchModule {
  WidgetsModule(this._store, this._sys,
      {required this.context, DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _save = DebouncedSave(_store, toJson);
  }

  /// After a person picks a layout, nothing else opens by itself for a while.
  static const manualFor = Duration(minutes: 30);

  final JsonStore _store;
  final Sys _sys;
  final DateTime Function() _now;

  /// What is going on now, apart from the network.
  final LayoutContext Function(DateTime now, String wifi) context;
  late final DebouncedSave _save;

  List<WidgetLayout> layouts = defaultLayouts();
  String current = 'work';
  String? suggested;
  String wifi = '';
  DateTime? _picked;

  // Editing works on a copy, so Cancel is always possible.
  List<WidgetItem>? _draft;
  final _undo = <List<WidgetItem>>[];
  WidgetItem? selected;

  bool get editing => _draft != null;
  bool get canUndo => _undo.isNotEmpty;
  WidgetLayout get layout => layouts.firstWhere((l) => l.id == current,
      orElse: () => layouts.first);
  List<WidgetItem> get items => _draft ?? layout.items;

  @override
  String get id => 'home';

  Map<String, Object> toJson() => {
        'v': 1,
        'current': current,
        'layouts': [for (final l in layouts) l.toJson()],
      };

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    if (j is Map && j['layouts'] is List) {
      final seen = <String>{};
      final l = [
        for (final e in (j['layouts'] as List)
            .map(WidgetLayout.fromJson)
            .whereType<WidgetLayout>())
          if (seen.add(e.id)) e,
      ];
      if (l.isNotEmpty) layouts = l;
      if (j['current'] is String) current = j['current'] as String;
    }
    notifyListeners();
  }

  /// Run when the panel opens. The first layout whose rule holds is shown, or
  /// only marked when a person chose another a moment ago.
  Future<void> refresh() async {
    _decide();
    final name = await _sys.networkName();
    if (name != wifi) {
      wifi = name;
      _decide();
    }
  }

  void _decide() {
    if (editing) return;
    final c = context(_now(), wifi);
    // The most specific kinds of rule come before plain hours.
    WidgetLayout? hit;
    for (final kinds in const [
      {'focus', 'event', 'away'},
      {'wifi'},
      {'hours'},
    ]) {
      for (final l in layouts) {
        if (l.rules.any((r) => kinds.contains(r.kind) && r.matches(c))) {
          hit = l;
          break;
        }
      }
      if (hit != null) break;
    }
    final held = _picked != null && _now().difference(_picked!) < manualFor;
    final was = (current, suggested);
    if (hit != null && !held) current = hit.id;
    suggested = hit != null && hit.id != current ? hit.id : null;
    if (was != (current, suggested)) notifyListeners();
  }

  void pick(String id) {
    if (editing) return;
    current = id;
    _picked = _now();
    if (suggested == id) suggested = null;
    _changed();
  }

  // ------------------------------------------------------------------ editing

  void edit() {
    _draft = [for (final i in layout.items) i.copy()];
    _undo.clear();
    selected = null;
    notifyListeners();
  }

  void cancel() {
    _draft = null;
    selected = null;
    notifyListeners();
  }

  void keep() {
    if (_draft == null) return;
    layout.items = _draft!;
    cancel();
    _changed();
  }

  void _mark() {
    _undo.add([for (final i in _draft!) i.copy()]);
    if (_undo.length > 40) _undo.removeAt(0);
  }

  void undo() {
    if (!editing || _undo.isEmpty) return;
    _draft = _undo.removeLast();
    selected = null;
    notifyListeners();
  }

  void reset() {
    if (!editing) return;
    _mark();
    final d = defaultLayouts().where((l) => l.id == current);
    _draft = d.isEmpty ? [] : d.first.items;
    selected = null;
    notifyListeners();
  }

  void select(WidgetItem? i) {
    selected = i;
    notifyListeners();
  }

  bool add(WidgetKind k) {
    if (!editing) return false;
    final (w, h) = sizesOf(k).first;
    final spot = firstFree(_draft!, w, h);
    if (spot == null) return false;
    _mark();
    final i = WidgetItem(k, spot.$1, spot.$2, w, h);
    _draft!.add(i);
    selected = i;
    notifyListeners();
    return true;
  }

  void remove(WidgetItem i) {
    if (!editing) return;
    _mark();
    _draft!.removeWhere((o) => o == i);
    if (selected == i) selected = null;
    notifyListeners();
  }

  bool move(WidgetItem i, int x, int y) =>
      _place(i, x, y, i.w, i.h);

  bool resize(WidgetItem i, int w, int h) =>
      _place(i, i.x.clamp(0, gridCols - w), i.y.clamp(0, maxRows - h), w, h);

  bool _place(WidgetItem i, int x, int y, int w, int h) {
    if (!editing || !_draft!.contains(i)) return false;
    x = x.clamp(0, gridCols - w);
    y = y.clamp(0, maxRows - h);
    if (x == i.x && y == i.y && w == i.w && h == i.h) return false;
    final old = (i.x, i.y, i.w, i.h);
    _mark();
    i
      ..x = x
      ..y = y
      ..w = w
      ..h = h;
    if (settle(_draft!, i)) {
      notifyListeners();
      return true;
    }
    _undo.removeLast();
    i
      ..x = old.$1
      ..y = old.$2
      ..w = old.$3
      ..h = old.$4;
    return false;
  }

  // ------------------------------------------------------------------ layouts

  void addLayout(String name) {
    final n = name.trim();
    if (n.isEmpty || layouts.length >= 8) return;
    final id = 'l${_now().microsecondsSinceEpoch}';
    layouts.add(WidgetLayout(id, n, 'star', layouts.length % 5));
    pick(id);
    edit();
  }

  void removeLayout() {
    if (layouts.length < 2) return;
    cancel();
    layouts.removeWhere((l) => l.id == current);
    current = layouts.first.id;
    _changed();
  }

  void setRules(List<LayoutRule> rules) {
    layout.rules
      ..clear()
      ..addAll(rules);
    _changed();
  }

  void _changed() {
    _save.touch();
    notifyListeners();
  }

  Future<void> flush() => _save.flush();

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
