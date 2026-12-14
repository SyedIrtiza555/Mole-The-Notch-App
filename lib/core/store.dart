import 'dart:async';
import 'dart:convert';
import 'dart:io';

Directory resolveDataDir({
  required String exeDir,
  required Map<String, String> env,
}) {
  final override = env['NOTCH_DATA_DIR'];
  if (override != null && override.isNotEmpty) return Directory(override);
  final portable = Directory('$exeDir${Platform.pathSeparator}notch-data');
  if (portable.existsSync()) return portable;
  final base = env['LOCALAPPDATA'] ?? exeDir;
  return Directory('$base${Platform.pathSeparator}NotchApp');
}

/// Puts [tmp] in place of [path]. Windows refuses the swap while another
/// program (an antivirus, the search indexer) briefly holds the file, so it
/// waits a moment and tries again, up to eight times.
Future<void> swapIn(File tmp, String path) async {
  for (var tries = 1; ; tries++) {
    try {
      await tmp.rename(path);
      return;
    } on FileSystemException {
      if (tries == 8) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 25 * tries));
    }
  }
}

/// Crash-safe JSON file: temp write, flush, rename, three backups.
class JsonStore {
  JsonStore(this.file);

  final File file;
  Future<void> _tail = Future.value();

  File _bak(int i) => File('${file.path}.bak$i');

  Future<Object?> load() async {
    await _settled;
    for (final f in [file, _bak(1), _bak(2), _bak(3)]) {
      final v = await _read(f);
      if (v != null) return v;
    }
    return null;
  }

  Future<Object?> _read(File f) async {
    try {
      return jsonDecode(await f.readAsString());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Saves run one at a time, in call order. A failed save reports to its
  /// caller and does not stop the ones after it.
  Future<void> save(Object value) {
    final text = jsonEncode(value);
    return _tail = _settled.then((_) => _write(text));
  }

  Future<void> get _settled => _tail.catchError((Object _) {});

  Future<void> _write(String text) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    // Only a readable primary is worth keeping as a backup.
    if (await _read(file) != null) {
      for (var i = 2; i >= 1; i--) {
        if (await _bak(i).exists()) await _bak(i).rename(_bak(i + 1).path);
      }
      await file.rename(_bak(1).path);
    }
    await swapIn(tmp, file.path);
  }
}

/// Collapses bursts of changes into one save.
class DebouncedSave {
  DebouncedSave(this.store, this.snapshot);

  final JsonStore store;
  final Object Function() snapshot;
  Timer? _timer;

  void touch() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 800), () => unawaited(flush()));
  }

  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return store.save(snapshot());
  }

  bool get pending => _timer != null;
  void cancel() => _timer?.cancel();
}
