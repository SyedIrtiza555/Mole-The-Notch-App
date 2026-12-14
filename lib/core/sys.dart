import 'dart:typed_data';

typedef Caller = Future<T?> Function<T>(String method, [Object? args]);

/// What a file tool made, or a sentence about why it could not.
class FileResult {
  const FileResult({this.error = '', this.paths = const [], this.text = ''});
  final String error, text;
  final List<String> paths;
  bool get ok => error.isEmpty;
}

/// File and system calls, from the island or from a tool window.
class Sys {
  const Sys(this._call);
  final Caller _call;

  Future<FileResult> run(String method, Map<String, Object?> args) async {
    final m = await _call<Map<dynamic, dynamic>>(method, args);
    if (m == null) return const FileResult(error: 'That did not work.');
    return FileResult(
      error: m['error'] as String? ?? '',
      text: m['text'] as String? ?? '',
      paths: [...(m['paths'] as List? ?? const []).whereType<String>()],
    );
  }

  Future<Uint8List?> thumbnail(String path, int size) async {
    final b = await _call<Uint8List>('thumbnail', {'path': path, 'size': size});
    return b == null || b.isEmpty ? null : b;
  }

  Future<String> pickFolder(String title) async =>
      await _call<String>('pickFolder', {'title': title}) ?? '';

  Future<List<String>> pickFiles(
    String title,
    String name,
    String pattern, {
    bool many = false,
  }) async => [
    ...(await _call<List<dynamic>>('pickFiles', {
              'title': title,
              'name': name,
              'pattern': pattern,
              'many': many,
            }) ??
            const [])
        .whereType<String>(),
  ];

  Future<String> saveAs(
    String title,
    String name,
    String pattern,
    String file,
  ) async =>
      await _call<String>('saveAs', {
        'title': title,
        'name': name,
        'pattern': pattern,
        'file': file,
      }) ??
      '';

  Future<List<String>> handlers(String path) async => [
    ...(await _call<List<dynamic>>('openHandlers', {'path': path}) ?? const [])
        .whereType<String>(),
  ];

  Future<(int, int)> imageSize(String path) async {
    final l = await _call<List<dynamic>>('imageSize', {'path': path});
    return l == null || l.length != 2 ? (0, 0) : (l[0] as int, l[1] as int);
  }

  /// The signed-in user's Documents folder.
  Future<String> documentsDir() async =>
      await _call<String>('documentsDir') ?? '';

  Future<String> networkName() async =>
      await _call<String>('networkName') ?? '';

  Future<String> localZone() async => await _call<String>('localZone') ?? '';

  /// Minutes east of UTC for each zone at [at]; null when a zone is unknown.
  Future<List<int?>> zoneOffsets(List<String> zones, DateTime at) async {
    final l = await _call<List<dynamic>>('zoneOffsets', {
      'zones': zones,
      'at': [at.millisecondsSinceEpoch],
    });
    return [
      for (var i = 0; i < zones.length; i++)
        l != null && i < l.length && l[i] is int && (l[i] as int).abs() < 2000
            ? l[i] as int
            : null,
    ];
  }

  /// One zone at many moments, for calendars.
  Future<List<int?>> zoneTable(String zone, List<DateTime> at) async {
    if (at.isEmpty) return const [];
    final l = await _call<List<dynamic>>('zoneOffsets', {
      'zones': [zone],
      'at': [for (final t in at) t.millisecondsSinceEpoch],
    });
    return [
      for (var i = 0; i < at.length; i++)
        l != null && i < l.length && l[i] is int && (l[i] as int).abs() < 2000
            ? l[i] as int
            : null,
    ];
  }

  Future<Uint8List> protect(Uint8List plain) async =>
      await _call<Uint8List>('protect', plain) ?? Uint8List(0);
  Future<Uint8List> unprotect(Uint8List sealed) async =>
      await _call<Uint8List>('unprotect', sealed) ?? Uint8List(0);
}
