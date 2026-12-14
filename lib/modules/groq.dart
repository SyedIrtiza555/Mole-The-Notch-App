import 'dart:convert';
import 'dart:typed_data';

import '../core/net.dart';

/// Groq's free inference: Whisper to hear, a small model to think. Typing a
/// key in the teleprompter is the person's yes to sending what the microphone
/// hears and the script near it to Groq.
class Groq {
  Groq(this.net, this.key);

  static const feature = 'groq';
  static const hearModel = 'whisper-large-v3-turbo';
  static const thinkModel = 'openai/gpt-oss-20b';
  static final _base = Uri.parse('https://api.groq.com/openai/v1/');

  final Net net;
  final String key;

  Map<String, String> get _auth => {'Authorization': 'Bearer $key'};

  /// The words in [wav], or '' for none.
  Future<String> hear(Uint8List wav, {String hint = ''}) async {
    const b = 'notch-groq-part';
    final body = BytesBuilder()
      ..add(utf8.encode(_field(b, 'model', hearModel)))
      ..add(utf8.encode(_field(b, 'response_format', 'json')))
      ..add(utf8.encode(_field(b, 'temperature', '0')));
    // Whisper reads up to 224 tokens of hint: the script's own spelling.
    if (hint.isNotEmpty) body.add(utf8.encode(_field(b, 'prompt', hint)));
    body
      ..add(utf8.encode('--$b\r\nContent-Disposition: form-data; '
          'name="file"; filename="said.wav"\r\nContent-Type: audio/wav\r\n\r\n'))
      ..add(wav)
      ..add(utf8.encode('\r\n--$b--\r\n'));
    final r = await net.send(
        feature, 'POST', _base.resolve('audio/transcriptions'),
        headers: {..._auth, 'Content-Type': 'multipart/form-data; boundary=$b'},
        body: body.takeBytes());
    _check(r);
    final j = r.json;
    return j is Map && j['text'] is String ? (j['text'] as String).trim() : '';
  }

  /// The model's answer to [messages] (OpenAI shape).
  Future<String> think(List<Map<String, String>> messages,
      {int maxTokens = 400}) async {
    final r = await net.send(
        feature, 'POST', _base.resolve('chat/completions'),
        headers: _auth,
        body: {
          'model': thinkModel,
          'messages': messages,
          'reasoning_effort': 'low',
          'include_reasoning': false,
          'max_completion_tokens': maxTokens,
          'temperature': .3,
        });
    _check(r);
    final c = (r.json as Map?)?['choices'];
    final m = c is List && c.isNotEmpty ? (c.first as Map)['message'] : null;
    return m is Map && m['content'] is String
        ? (m['content'] as String).trim()
        : '';
  }

  static String _field(String b, String name, String value) =>
      '--$b\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n';

  static void _check(NetReply r) {
    if (r.status >= 200 && r.status < 300) return;
    throw NetError(
        r.status,
        switch (r.status) {
          401 => 'Groq did not accept the key.',
          429 => 'Groq is busy for this key; wait a minute.',
          _ => 'Groq answered ${r.status}.',
        });
  }
}

/// A WAV file around 16-bit mono [pcm] at [rate].
Uint8List wav(Uint8List pcm, {int rate = 16000}) {
  final h = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + pcm.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder()
        ..add(h.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}
