import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'net.dart';

/// SHA-256, for proof keys.
Uint8List sha256(List<int> message) {
  const k = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, //
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  const mask = 0xFFFFFFFF;
  final len = message.length;
  final pad = Uint8List(((len + 8) ~/ 64 + 1) * 64)..setRange(0, len, message);
  pad[len] = 0x80;
  final v = ByteData.sublistView(pad)
    ..setUint32(pad.length - 4, (len << 3) & mask);
  int rr(int x, int n) => ((x >>> n) | (x << (32 - n))) & mask;
  final w = List.filled(64, 0);
  for (var o = 0; o < pad.length; o += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = v.getUint32(o + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rr(w[i - 15], 7) ^ rr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rr(w[i - 2], 17) ^ rr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & mask;
    }
    var [a, b, c, d, e, f, g, x] = h;
    for (var i = 0; i < 64; i++) {
      final s1 = rr(e, 6) ^ rr(e, 11) ^ rr(e, 25);
      final t1 = (x + s1 + ((e & f) ^ (~e & mask & g)) + k[i] + w[i]) & mask;
      final s0 = rr(a, 2) ^ rr(a, 13) ^ rr(a, 22);
      final t2 = (s0 + ((a & b) ^ (a & c) ^ (b & c))) & mask;
      x = g;
      g = f;
      f = e;
      e = (d + t1) & mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & mask;
    }
    for (final (i, n) in [a, b, c, d, e, f, g, x].indexed) {
      h[i] = (h[i] + n) & mask;
    }
  }
  final out = ByteData(32);
  for (final (i, n) in h.indexed) {
    out.setUint32(i * 4, n);
  }
  return out.buffer.asUint8List();
}

String base64Url(List<int> b) => base64UrlEncode(b).replaceAll('=', '');

/// A proof key: the secret half stays here until the code comes back.
class Pkce {
  Pkce([Random? r])
    : verifier = base64Url(
        List.generate(48, (_) => (r ?? Random.secure()).nextInt(256)),
      );
  final String verifier;
  String get challenge => base64Url(sha256(ascii.encode(verifier)));
}

/// Waits on this PC for the browser to come back with a code.
class Loopback {
  Loopback._(this._server, this.redirect);
  final HttpServer _server;
  final String redirect;
  final _done = Completer<String>();

  /// Stops waiting.
  void close() {
    if (!_done.isCompleted) {
      _done.completeError(const NetError(400, 'Sign-in was cancelled.'));
    }
  }

  /// Ports are fixed so they can be registered with a provider.
  static const ports = [54780, 54781, 54782, 54783];

  static Future<Loopback> start({List<int> ports = Loopback.ports}) async {
    for (final p in ports) {
      try {
        final s = await HttpServer.bind(InternetAddress.loopbackIPv4, p);
        return Loopback._(s, 'http://127.0.0.1:${s.port}/callback');
      } on SocketException {
        continue; // in use
      }
    }
    throw const NetError(0, 'Sign-in could not start on this PC.');
  }

  /// The code, or an error. [state] must match when it is given.
  Future<String> code({
    String? state,
    Duration wait = const Duration(minutes: 5),
  }) async {
    final done = _done;
    final sub = _server.listen((req) async {
      final q = req.uri.queryParameters;
      final hit =
          req.uri.path == '/callback' &&
          (q.containsKey('code') || q.containsKey('error'));
      req.response
        ..statusCode = hit ? 200 : 404
        ..headers.contentType = ContentType.html
        ..write(
          hit
              ? '<!doctype html><meta charset="utf-8"><title>Notch</title>'
                    '<body style="background:#050506;color:#f5f3ef;font:18px system-ui;'
                    'display:grid;place-items:center;height:100vh;margin:0">'
                    'You can close this tab and go back to Notch.'
              : '',
        );
      await req.response.close();
      if (!hit || done.isCompleted) return;
      if (state != null && q['state'] != state) {
        done.completeError(const NetError(400, 'The sign-in did not match.'));
      } else if (q['code'] case final c?) {
        done.complete(c);
      } else {
        done.completeError(
          NetError(400, q['error_description'] ?? 'Sign-in was cancelled.'),
        );
      }
    });
    try {
      return await done.future.timeout(
        wait,
        onTimeout: () => throw const NetError(0, 'Sign-in timed out.'),
      );
    } finally {
      await sub.cancel();
      await _server.close(force: true);
    }
  }
}
