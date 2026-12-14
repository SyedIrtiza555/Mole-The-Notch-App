import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// An answer from the internet that was not what was asked for.
class NetError implements Exception {
  const NetError(this.status, this.message);
  final int status; // 0 when there was no connection
  final String message;
  bool get offline => status == 0;
  @override
  String toString() => message;
}

class NetReply {
  NetReply(this.status, this.bytes);
  final int status;
  final List<int> bytes;
  late final String body = utf8.decode(bytes, allowMalformed: true);

  Object? get json {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }
}

/// Every request the app makes goes through here. Nothing is sent unless the
/// person turned that feature on.
class Net {
  Net({required this.allowed});

  /// Whether the person agreed to [feature] going online.
  final bool Function(String feature) allowed;

  static const _limit = 32 << 20;
  static const _wait = Duration(seconds: 15);

  Future<NetReply> send(
    String feature,
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    Object? body,
  }) async {
    if (!allowed(feature)) {
      throw const NetError(403, 'This is turned off.');
    }
    if (url.scheme != 'https' && !_local(url)) {
      throw const NetError(400, 'Only secure addresses can be used.');
    }
    final client = HttpClient()
      ..connectionTimeout = _wait
      ..userAgent = 'desktop-widget/1.0';
    try {
      final req = await client.openUrl(method, url).timeout(_wait);
      headers.forEach(req.headers.set);
      if (body != null) {
        final bytes = body is List<int>
            ? body
            : utf8.encode(body is String ? body : jsonEncode(body));
        if (req.headers.value(HttpHeaders.contentTypeHeader) == null ||
            !headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
          req.headers.contentType = ContentType.json;
        }
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final res = await req.close().timeout(_wait);
      final out = <int>[];
      await for (final part in res.timeout(_wait)) {
        out.addAll(part);
        if (out.length > _limit) {
          throw const NetError(413, 'The answer was too large.');
        }
      }
      return NetReply(res.statusCode, out);
    } on SocketException {
      throw const NetError(0, 'No connection.');
    } on HandshakeException {
      throw const NetError(0, 'The connection was not secure.');
    } on HttpException {
      throw const NetError(0, 'The connection was cut.');
    } on TimeoutException {
      throw const NetError(0, 'The answer took too long.');
    } finally {
      client.close(force: true);
    }
  }

  static bool _local(Uri u) =>
      u.scheme == 'http' && (u.host == '127.0.0.1' || u.host == 'localhost');
}
