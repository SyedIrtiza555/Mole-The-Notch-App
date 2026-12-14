import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../core/sys.dart';

const imageExts = {
  'png', 'jpg', 'jpeg', 'bmp', 'gif', 'tif', 'tiff', 'webp', 'heic', 'ico', //
};

String baseName(String p) => p.substring(p.lastIndexOf(RegExp(r'[\\/]')) + 1);
String dirName(String p) {
  final i = p.lastIndexOf(RegExp(r'[\\/]'));
  return i < 0 ? '' : p.substring(0, i);
}

String extOf(String p) {
  final b = baseName(p), i = b.lastIndexOf('.');
  return i <= 0 ? '' : b.substring(i + 1).toLowerCase();
}

String stemOf(String p) {
  final b = baseName(p), i = b.lastIndexOf('.');
  return i <= 0 ? b : b.substring(0, i);
}

bool isImage(String p) => imageExts.contains(extOf(p));

/// Plain text a sticky can show and edit.
const textExts = {
  'txt', 'md', 'markdown', 'log', 'csv', 'tsv', 'json', 'yaml', 'yml', //
  'ini', 'cfg', 'conf', 'toml', 'xml', 'html', 'css', 'js', 'ts', 'dart',
  'py', 'ps1', 'bat', 'cmd', 'sh', 'c', 'cpp', 'h', 'java', 'cs', 'go', 'rs',
  'sql', 'ahk', 'todo', 'org', 'rst', 'tex', 'env',
};
bool isTextFile(String p) => textExts.contains(extOf(p));
bool isPdf(String p) => extOf(p) == 'pdf';

String sizeText(int bytes) {
  if (bytes < 1000) return '$bytes B';
  var v = bytes.toDouble();
  for (final u in ['kB', 'MB', 'GB', 'TB']) {
    v /= 1000;
    if (v < 999.5) return '${v.toStringAsFixed(v < 10 ? 1 : 0)} $u';
  }
  return '${v.round()} PB';
}

/// A name that is not taken, next to the original or in [dir].
String freeName(String path, String suffix, String ext, {String? dir}) {
  final d = dir ?? dirName(path);
  final stem = '$d\\${stemOf(path)}$suffix';
  for (var i = 1;; i++) {
    final p = '$stem${i == 1 ? '' : ' $i'}${ext.isEmpty ? '' : '.$ext'}';
    if (FileSystemEntity.typeSync(p) == FileSystemEntityType.notFound) return p;
  }
}

/// The file tools. Each writes new files and leaves the originals alone.
class FileTools {
  const FileTools(this.sys);
  final Sys sys;

  Future<FileResult> compress(String p) async {
    if (!isImage(p)) return zip([p]);
    return sys.run('convertImage', {
      'path': p,
      'out': freeName(p, ' small', 'jpg'),
      'quality': .6,
      'maxSide': 2560,
    });
  }

  Future<FileResult> convert(String p, String ext,
      {double quality = .8, bool allPages = true}) async {
    if (isPdf(p)) {
      if (ext == 'txt') return pdfText(p, allPages: allPages);
      final r = await sys.run('pdfPages', {
        'path': p,
        'stem': freeName(p, '', ''),
        'max': allPages ? 0 : 1,
        'width': (1200 + 1600 * quality).round(),
      });
      if (!r.ok || ext == 'png') return r;
      return _each(r.paths, (q) async {
        final c = await sys.run('convertImage', {
          'path': q,
          'out': freeName(q, '', ext),
          'quality': quality,
        });
        if (c.ok) await File(q).delete();
        return c;
      });
    }
    if (!isImage(p)) {
      return const FileResult(error: 'Only pictures and PDFs can be converted.');
    }
    if (ext == 'txt') return readText(p, save: true);
    return sys.run('convertImage', {
      'path': p,
      'out': freeName(p, extOf(p) == ext ? ' copy' : '', ext),
      'quality': quality,
    });
  }

  Future<FileResult> _each(
      List<String> l, Future<FileResult> Function(String p) f) async {
    final made = <String>[];
    for (final p in l) {
      final r = await f(p);
      if (!r.ok) return FileResult(error: r.error, paths: made);
      made.addAll(r.paths);
    }
    return FileResult(paths: made);
  }

  Future<FileResult> resize(String p, double scale) => sys.run('convertImage', {
        'path': p,
        'out': freeName(p, ' ${(scale * 100).round()}%', _keepExt(p)),
        'scale': scale,
        'quality': .9,
      });

  Future<FileResult> rotate(String p) => sys.run('convertImage', {
        'path': p,
        'out': freeName(p, ' turned', _keepExt(p)),
        'rotate': 1,
        'quality': .95,
      });

  static String _keepExt(String p) =>
      const {'jpg', 'jpeg', 'bmp', 'png'}.contains(extOf(p)) ? extOf(p) : 'png';

  Future<FileResult> readText(String p, {bool save = false}) async {
    final r = await sys.run('readText', {'path': p});
    if (!r.ok || !save) return r;
    final out = freeName(p, '', 'txt');
    await File(out).writeAsString(r.text);
    return FileResult(paths: [out], text: r.text);
  }

  /// Pages are drawn and read, so scans work too.
  Future<FileResult> pdfText(String p, {bool allPages = true}) async {
    final tmp = await Directory.systemTemp.createTemp('notch_pdf');
    try {
      final r = await sys.run('pdfPages', {
        'path': p,
        'stem': '${tmp.path}\\page',
        'max': allPages ? 40 : 1,
        'width': 2000,
      });
      if (!r.ok) return r;
      final all = <String>[];
      for (final q in r.paths) {
        final t = await sys.run('readText', {'path': q});
        if (t.ok) all.add(t.text);
      }
      if (all.isEmpty) {
        return const FileResult(error: 'No text was found in this PDF.');
      }
      final text = all.join('\n\n');
      final out = freeName(p, '', 'txt');
      await File(out).writeAsString(text);
      return FileResult(paths: [out], text: text);
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  /// Uses the archiver that ships with Windows.
  Future<FileResult> zip(List<String> paths) async {
    if (paths.isEmpty) return const FileResult(error: 'There is nothing to zip.');
    final out = freeName(
        paths.length == 1 ? paths.first : '${dirName(paths.first)}\\Files',
        '',
        'zip');
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    try {
      final r = await Process.run('$root\\System32\\tar.exe', [
        '-a', '-c', '-f', out, //
        for (final p in paths) ...['-C', dirName(p), baseName(p)],
      ]);
      if (r.exitCode == 0) return FileResult(paths: [out]);
    } on ProcessException {
      // reported below
    }
    final f = File(out);
    if (f.existsSync()) await f.delete();
    return const FileResult(error: 'The zip could not be made here.');
  }

  /// One PDF with a picture on each page.
  Future<FileResult> mergePdf(List<String> paths) async {
    final pics = paths.where(isImage).toList();
    if (pics.isEmpty) {
      return const FileResult(error: 'Add pictures to merge into a PDF.');
    }
    final tmp = await Directory.systemTemp.createTemp('notch_merge');
    try {
      final pages = <(Uint8List, int, int)>[];
      for (final (i, p) in pics.indexed) {
        final jpg = '${tmp.path}\\$i.jpg';
        final r = await sys.run('convertImage',
            {'path': p, 'out': jpg, 'quality': .88, 'maxSide': 3000});
        if (!r.ok) return r;
        final (w, h) = await sys.imageSize(jpg);
        if (w == 0) return const FileResult(error: 'A picture could not be read.');
        pages.add((await File(jpg).readAsBytes(), w, h));
      }
      final out = freeName('${dirName(pics.first)}\\Merged.pdf', '', 'pdf');
      await File(out).writeAsBytes(buildPdf(pages));
      return FileResult(paths: [out]);
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  Future<FileResult> splitPdf(String p) => sys.run('pdfPages', {
        'path': p,
        'stem': freeName(p, ' page', ''),
        'max': 0,
        'width': 2000,
      });

  /// A copy without place, camera and other hidden details.
  Future<FileResult> cleanCopy(String p) async {
    final bytes = await File(p).readAsBytes();
    final clean = switch (extOf(p)) {
      'jpg' || 'jpeg' => cleanJpeg(bytes),
      'png' => cleanPng(bytes),
      _ => null,
    };
    if (clean == null) {
      return const FileResult(
          error: 'Only JPG and PNG pictures carry a location.');
    }
    final out = freeName(p, ' clean', extOf(p));
    await File(out).writeAsBytes(clean);
    return FileResult(paths: [out]);
  }

  /// A zip locked with AES-256, which 7-Zip and WinZip can open.
  Future<FileResult> lockZip(List<String> paths, String password) async {
    if (password.length < 4) {
      return const FileResult(error: 'Use at least 4 characters.');
    }
    final files = <(String, String)>[];
    for (final p in paths) {
      if (FileSystemEntity.isDirectorySync(p)) {
        await for (final f in Directory(p).list(recursive: true)) {
          if (f is File) {
            files.add((
              f.path,
              '${baseName(p)}/${f.path.substring(p.length + 1).replaceAll('\\', '/')}'
            ));
          }
        }
      } else {
        files.add((p, baseName(p)));
      }
    }
    var total = 0;
    for (final (p, _) in files) {
      total += await File(p).length();
    }
    if (total > 512 << 20) {
      return const FileResult(error: 'Lock up to 512 MB at a time.');
    }
    final out = freeName(
        paths.length == 1 ? paths.first : '${dirName(paths.first)}\\Files',
        ' locked',
        'zip');
    final entries = [
      for (final (p, n) in files) (n, await File(p).readAsBytes()),
    ];
    await File(out).writeAsBytes(buildLockedZip(entries, password));
    return FileResult(paths: [out]);
  }

  Future<FileResult> rename(String p, String name) async {
    final n = name.trim();
    if (n.isEmpty || RegExp(r'[\\/:*?"<>|]').hasMatch(n) || n.endsWith('.')) {
      return const FileResult(error: 'That name cannot be used.');
    }
    final to = '${dirName(p)}\\$n';
    if (to.toLowerCase() != p.toLowerCase() &&
        FileSystemEntity.typeSync(to) != FileSystemEntityType.notFound) {
      return const FileResult(error: 'A file with that name is already there.');
    }
    return _move(p, to);
  }

  Future<FileResult> moveTo(String p, String dir) async {
    if (dir == dirName(p)) return FileResult(paths: [p]);
    return _move(p, freeName(p, '', extOf(p), dir: dir));
  }

  Future<FileResult> _move(String from, String to) async {
    try {
      final dir = FileSystemEntity.isDirectorySync(from);
      try {
        await (dir ? Directory(from).rename(to) : File(from).rename(to));
      } on FileSystemException {
        if (dir) rethrow; // another drive: files only
        await File(from).copy(to);
        await File(from).delete();
      }
      return FileResult(paths: [to]);
    } on FileSystemException {
      return const FileResult(error: 'Windows did not allow that.');
    }
  }
}

// ---------------------------------------------------------------- pictures

/// Drops APP1 to APP15 and comments, keeping the turn the camera recorded.
/// Null when the bytes are not a JPEG.
Uint8List? cleanJpeg(Uint8List b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
  final out = BytesBuilder(copy: false)..add([0xFF, 0xD8]);
  var i = 2;
  var turn = 1;
  final kept = BytesBuilder();
  while (i + 4 <= b.length) {
    if (b[i] != 0xFF) return null;
    final m = b[i + 1];
    if (m == 0xDA) break; // pixels follow
    if (m == 0xFF) {
      i++;
      continue;
    }
    if (m == 0x01 || (m >= 0xD0 && m <= 0xD7)) {
      kept.add([0xFF, m]);
      i += 2;
      continue;
    }
    final len = (b[i + 2] << 8) | b[i + 3];
    if (len < 2 || i + 2 + len > b.length) return null;
    if (m == 0xE1) turn = _exifTurn(b.sublist(i + 4, i + 2 + len)) ?? turn;
    // APP2 may hold the colour profile, APP14 the colour encoding.
    final icc = m == 0xE2 &&
        len > 14 &&
        ascii.decode(b.sublist(i + 4, i + 15), allowInvalid: true) ==
            'ICC_PROFILE';
    final app = m >= 0xE1 && m <= 0xEF && m != 0xEE && !icc;
    if (!app && m != 0xFE) kept.add(b.sublist(i, i + 2 + len));
    i += 2 + len;
  }
  if (turn > 1 && turn <= 8) {
    // A minimal Exif block holding only the turn.
    out.add([
      0xFF, 0xE1, 0, 34, 0x45, 0x78, 0x69, 0x66, 0, 0, //
      0x4D, 0x4D, 0, 42, 0, 0, 0, 8, 0, 1,
      0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, turn, 0, 0, 0, 0, 0, 0,
    ]);
  }
  out
    ..add(kept.takeBytes())
    ..add(b.sublist(i));
  return out.takeBytes();
}

int? _exifTurn(Uint8List e) {
  if (e.length < 14 || ascii.decode(e.sublist(0, 4), allowInvalid: true) != 'Exif') {
    return null;
  }
  final d = ByteData.sublistView(e, 6);
  final en = d.getUint16(0) == 0x4949 ? Endian.little : Endian.big;
  final at = d.getUint32(4, en);
  if (at + 2 > d.lengthInBytes) return null;
  final n = d.getUint16(at, en);
  for (var k = 0; k < n; k++) {
    final o = at + 2 + k * 12;
    if (o + 12 > d.lengthInBytes) return null;
    if (d.getUint16(o, en) == 0x0112) return d.getUint16(o + 8, en);
  }
  return null;
}

/// Keeps only the chunks needed to draw the picture.
Uint8List? cleanPng(Uint8List b) {
  const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (b.length < 8) return null;
  for (var i = 0; i < 8; i++) {
    if (b[i] != sig[i]) return null;
  }
  const drop = {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'};
  final out = BytesBuilder()..add(sig);
  final d = ByteData.sublistView(b);
  var i = 8;
  while (i + 12 <= b.length) {
    final len = d.getUint32(i);
    if (i + 12 + len > b.length) return null;
    final type = ascii.decode(b.sublist(i + 4, i + 8), allowInvalid: true);
    if (!drop.contains(type)) out.add(b.sublist(i, i + 12 + len));
    i += 12 + len;
  }
  return out.takeBytes();
}

/// A PDF of JPEG pictures, each page sized to its picture at 150 dots an inch.
Uint8List buildPdf(List<(Uint8List, int, int)> pages) {
  final out = BytesBuilder();
  final at = <int>[];
  void text(String s) => out.add(latin1.encode(s));
  void obj(String s) {
    at.add(out.length);
    text('${at.length} 0 obj\n$s\nendobj\n');
  }

  text('%PDF-1.4\n');
  obj('<</Type/Catalog/Pages 2 0 R>>');
  obj('<</Type/Pages/Count ${pages.length}/Kids['
      '${[for (var i = 0; i < pages.length; i++) '${3 + i * 3} 0 R'].join(' ')}]>>');
  for (final (i, (jpg, w, h)) in pages.indexed) {
    final pw = (w * 72 / 150).toStringAsFixed(2);
    final ph = (h * 72 / 150).toStringAsFixed(2);
    final n = 3 + i * 3;
    obj('<</Type/Page/Parent 2 0 R/MediaBox[0 0 $pw $ph]'
        '/Resources<</XObject<</I ${n + 2} 0 R>>>>/Contents ${n + 1} 0 R>>');
    final draw = 'q $pw 0 0 $ph 0 0 cm /I Do Q';
    obj('<</Length ${draw.length}>>stream\n$draw\nendstream');
    at.add(out.length);
    text('${at.length} 0 obj\n<</Type/XObject/Subtype/Image/Width $w/Height $h'
        '/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/DCTDecode'
        '/Length ${jpg.length}>>stream\n');
    out.add(jpg);
    text('\nendstream\nendobj\n');
  }
  final x = out.length;
  text('xref\n0 ${at.length + 1}\n0000000000 65535 f \n');
  for (final o in at) {
    text('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  text('trailer<</Size ${at.length + 1}/Root 1 0 R>>\nstartxref\n$x\n%%EOF');
  return out.takeBytes();
}

// ------------------------------------------------------------- locked zips

/// WinZip AE-2: each file is deflated, encrypted with AES-256 in counter mode
/// and signed, with keys stretched from the password.
Uint8List buildLockedZip(List<(String, Uint8List)> files, String password,
    {Random? random}) {
  final rnd = random ?? Random.secure();
  final out = BytesBuilder(), dir = BytesBuilder();
  final deflate = ZLibEncoder(raw: true);
  final pass = utf8.encode(password);
  var count = 0;
  for (final (name, plain) in files) {
    final n = utf8.encode(name);
    final packed = Uint8List.fromList(deflate.convert(plain));
    final salt =
        Uint8List.fromList([for (var i = 0; i < 16; i++) rnd.nextInt(256)]);
    final keys = pbkdf2Sha1(pass, salt, 1000, 66);
    final data = Aes256(keys.sublist(0, 32)).counter(packed);
    final mac = hmacSha1(keys.sublist(32, 64), data).sublist(0, 10);
    final size = 16 + 2 + data.length + 10;
    final extra = [
      0x01, 0x99, 7, 0, 2, 0, 0x41, 0x45, 3, 8, 0, // AE-2, AES-256, deflate
    ];
    Uint8List header(int sig, {int? offset}) {
      final h = BytesBuilder();
      void u16(int v) => h.add([v & 255, (v >> 8) & 255]);
      void u32(int v) =>
          h.add([v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255]);
      u32(sig);
      if (offset != null) u16(51);
      u16(51); // version needed
      u16(0x0801); // encrypted, UTF-8 names
      u16(99);
      u16(0);
      u16(0x21); // a fixed date, so nothing is revealed by it
      u32(0); // AE-2 stores no checksum
      u32(size);
      u32(plain.length);
      u16(n.length);
      u16(extra.length);
      if (offset != null) {
        u16(0);
        u16(0);
        u16(0);
        u32(0);
        u32(offset);
      }
      h
        ..add(n)
        ..add(extra);
      return h.takeBytes();
    }

    final at = out.length;
    out
      ..add(header(0x04034b50))
      ..add(salt)
      ..add(keys.sublist(64, 66))
      ..add(data)
      ..add(mac);
    dir.add(header(0x02014b50, offset: at));
    count++;
  }
  final start = out.length, d = dir.takeBytes();
  out.add(d);
  final e = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, count, Endian.little)
    ..setUint16(10, count, Endian.little)
    ..setUint32(12, d.length, Endian.little)
    ..setUint32(16, start, Endian.little);
  out.add(e.buffer.asUint8List());
  return out.takeBytes();
}

Uint8List sha1(List<int> message) {
  final len = message.length;
  final padded = Uint8List(((len + 8) ~/ 64 + 1) * 64)
    ..setRange(0, len, message);
  padded[len] = 0x80;
  final v = ByteData.sublistView(padded);
  v.setUint32(padded.length - 8, (len >> 29) & 0xFFFFFFFF);
  v.setUint32(padded.length - 4, (len << 3) & 0xFFFFFFFF);
  var a0 = 0x67452301, b0 = 0xEFCDAB89, c0 = 0x98BADCFE;
  var d0 = 0x10325476, e0 = 0xC3D2E1F0;
  final w = Uint32List(80);
  int rol(int x, int n) => ((x << n) | (x >>> (32 - n))) & 0xFFFFFFFF;
  for (var o = 0; o < padded.length; o += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = v.getUint32(o + i * 4);
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rol(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    var a = a0, b = b0, c = c0, d = d0, e = e0;
    for (var i = 0; i < 80; i++) {
      final int f, k;
      if (i < 20) {
        f = (b & c) | (~b & 0xFFFFFFFF & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      final t = (rol(a, 5) + f + e + k + w[i]) & 0xFFFFFFFF;
      e = d;
      d = c;
      c = rol(b, 30);
      b = a;
      a = t;
    }
    a0 = (a0 + a) & 0xFFFFFFFF;
    b0 = (b0 + b) & 0xFFFFFFFF;
    c0 = (c0 + c) & 0xFFFFFFFF;
    d0 = (d0 + d) & 0xFFFFFFFF;
    e0 = (e0 + e) & 0xFFFFFFFF;
  }
  final out = ByteData(20)
    ..setUint32(0, a0)
    ..setUint32(4, b0)
    ..setUint32(8, c0)
    ..setUint32(12, d0)
    ..setUint32(16, e0);
  return out.buffer.asUint8List();
}

Uint8List hmacSha1(List<int> key, List<int> data) {
  final k = Uint8List(64)
    ..setRange(0, min(64, key.length > 64 ? 20 : key.length),
        key.length > 64 ? sha1(key) : key);
  final inner = Uint8List(64 + data.length), outer = Uint8List(84);
  for (var i = 0; i < 64; i++) {
    inner[i] = k[i] ^ 0x36;
    outer[i] = k[i] ^ 0x5C;
  }
  inner.setRange(64, inner.length, data);
  outer.setRange(64, 84, sha1(inner));
  return sha1(outer);
}

Uint8List pbkdf2Sha1(List<int> pass, List<int> salt, int rounds, int length) {
  final out = BytesBuilder();
  for (var block = 1; out.length < length; block++) {
    var u = hmacSha1(pass, [
      ...salt, (block >> 24) & 255, (block >> 16) & 255, //
      (block >> 8) & 255, block & 255,
    ]);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = hmacSha1(pass, u);
      for (var k = 0; k < 20; k++) {
        t[k] ^= u[k];
      }
    }
    out.add(t);
  }
  return out.takeBytes().sublist(0, length);
}

/// AES-256, encryption only, which is all counter mode needs.
class Aes256 {
  Aes256(List<int> key) {
    assert(key.length == 32);
    _keys.setRange(0, 32, key);
    final t = Uint8List(4);
    var rcon = 1;
    for (var i = 32; i < 240; i += 4) {
      t.setRange(0, 4, _keys, i - 4);
      if (i % 32 == 0) {
        final f = t[0];
        t[0] = _sbox[t[1]] ^ rcon;
        t[1] = _sbox[t[2]];
        t[2] = _sbox[t[3]];
        t[3] = _sbox[f];
        rcon = _x2(rcon);
      } else if (i % 32 == 16) {
        for (var k = 0; k < 4; k++) {
          t[k] = _sbox[t[k]];
        }
      }
      for (var k = 0; k < 4; k++) {
        _keys[i + k] = _keys[i + k - 32] ^ t[k];
      }
    }
  }

  final _keys = Uint8List(240);

  static int _x2(int v) => ((v << 1) ^ ((v & 0x80) != 0 ? 0x1B : 0)) & 255;

  static final Uint8List _sbox = () {
    final s = Uint8List(256);
    var p = 1, q = 1;
    do {
      p = p ^ _x2(p); // times 3
      q ^= q << 1;
      q ^= q << 2;
      q ^= q << 4;
      q &= 255;
      if (q & 0x80 != 0) q ^= 0x09;
      int r(int n) => ((q << n) | (q >> (8 - n))) & 255;
      s[p] = q ^ r(1) ^ r(2) ^ r(3) ^ r(4) ^ 0x63;
    } while (p != 1);
    s[0] = 0x63;
    return s;
  }();

  Uint8List block(List<int> input) {
    var s = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      s[i] = input[i] ^ _keys[i];
    }
    for (var round = 1; round <= 14; round++) {
      final t = Uint8List(16);
      for (var c = 0; c < 4; c++) {
        for (var r = 0; r < 4; r++) {
          t[c * 4 + r] = _sbox[s[((c + r) & 3) * 4 + r]];
        }
      }
      if (round < 14) {
        for (var c = 0; c < 16; c += 4) {
          final a = t[c], b = t[c + 1], d = t[c + 2], e = t[c + 3];
          final all = a ^ b ^ d ^ e;
          t[c] = a ^ all ^ _x2(a ^ b);
          t[c + 1] = b ^ all ^ _x2(b ^ d);
          t[c + 2] = d ^ all ^ _x2(d ^ e);
          t[c + 3] = e ^ all ^ _x2(e ^ a);
        }
      }
      for (var i = 0; i < 16; i++) {
        t[i] ^= _keys[round * 16 + i];
      }
      s = t;
    }
    return s;
  }

  /// Counter mode as zip uses it: little-endian, starting at one.
  Uint8List counter(Uint8List data) {
    final out = Uint8List(data.length);
    final c = Uint8List(16);
    for (var o = 0; o < data.length; o += 16) {
      for (var i = 0; i < 8; i++) {
        if (++c[i] != 0) break;
      }
      final k = block(c);
      final n = min(16, data.length - o);
      for (var i = 0; i < n; i++) {
        out[o + i] = data[o + i] ^ k[i];
      }
    }
    return out;
  }
}
