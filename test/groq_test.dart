import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/net.dart';
import 'package:notch_app/modules/call_helper.dart';
import 'package:notch_app/modules/groq.dart';
import 'package:notch_app/modules/voice.dart';

/// Answers like Groq, and keeps what was sent.
class FakeNet extends Net {
  FakeNet(this.answer) : super(allowed: (_) => true);
  final Object Function(Uri url) answer;
  final sent = <(Uri, Map<String, String>, List<int>)>[];
  int status = 200;

  @override
  Future<NetReply> send(String feature, String method, Uri url,
      {Map<String, String> headers = const {}, Object? body}) async {
    expect(feature, Groq.feature);
    sent.add((url, headers,
        body is List<int> ? body : utf8.encode(jsonEncode(body))));
    return NetReply(status, utf8.encode(jsonEncode(answer(url))));
  }
}

Map<String, Object> chat(String text) => {
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text}
        }
      ]
    };

/// [ms] of a tone (speech) or of near silence, as 16 kHz samples.
Uint8List sound(int ms, {bool loud = true}) {
  final n = 16 * ms;
  final d = ByteData(n * 2);
  for (var i = 0; i < n; i++) {
    d.setInt16(i * 2, loud ? (6000 * sin(i / 8)).round() : (i % 3) - 1,
        Endian.little);
  }
  return d.buffer.asUint8List();
}

void main() {
  test('a wav header says 16 kHz mono 16-bit and the right length', () {
    final w = wav(Uint8List(3200));
    final d = ByteData.sublistView(w);
    expect(ascii.decode(w.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(w.sublist(8, 12)), 'WAVE');
    expect(d.getUint32(24, Endian.little), 16000);
    expect(d.getUint16(22, Endian.little), 1);
    expect(d.getUint16(34, Endian.little), 16);
    expect(d.getUint32(40, Endian.little), 3200);
    expect(w.length, 44 + 3200);
  });

  test('phrases end at a pause; silence alone sends nothing', () {
    final p = Phrases();
    expect(p.add(sound(3000, loud: false)), isEmpty);
    // Odd sizes, as the microphone hands them over.
    final got = <Uint8List>[];
    final talk = BytesBuilder()
      ..add(sound(1500))
      ..add(sound(900, loud: false))
      ..add(sound(200)) // a cough: too short to send
      ..add(sound(900, loud: false));
    final all = talk.takeBytes();
    for (var i = 0; i < all.length; i += 7777) {
      got.addAll(p.add(Uint8List.sublistView(all, i, min(i + 7777, all.length))));
    }
    expect(got, hasLength(1));
    expect(got.single.length, inInclusiveRange(32000 * 2, 32000 * 3));
  });

  test('a long phrase is cut, so the cue is not late', () {
    final out = Phrases().add(sound(20000));
    expect(out.length, 2);
    expect(out.first.length, 8 * 32000); // 8 s
  });

  test('hears through Whisper with the script as spelling hint', () async {
    final net = FakeNet((_) => {'text': ' Hello there. '});
    final words = await Groq(net, 'k').hear(wav(sound(500)), hint: 'Notch');
    expect(words, 'Hello there.');
    final (url, headers, body) = net.sent.single;
    expect(url.toString(), 'https://api.groq.com/openai/v1/audio/transcriptions');
    expect(headers['Authorization'], 'Bearer k');
    expect(headers['Content-Type'], startsWith('multipart/form-data; boundary='));
    final text = latin1.decode(body);
    expect(text, contains('name="model"\r\n\r\nwhisper-large-v3-turbo'));
    expect(text, contains('name="prompt"\r\n\r\nNotch'));
    expect(text, contains('filename="said.wav"'));
    expect(text, contains('RIFF'));
  });

  test('a refused key says so plainly', () async {
    final net = FakeNet((_) => {})..status = 401;
    expect(() => Groq(net, 'bad').think([]),
        throwsA(isA<NetError>().having((e) => e.message, 'message',
            'Groq did not accept the key.')));
  });

  group('call helper', () {
    final script = List.generate(400, (i) => 'w$i').join(' ');

    test('sends the script near the speaker and what was heard', () async {
      final net = FakeNet((_) => chat('Mention the price next.'));
      final h = CallHelper(Groq(net, 'k'));
      expect(await h.ask('so what does it cost', script: script, at: 100),
          'Mention the price next.');
      final req = jsonDecode(utf8.decode(net.sent.single.$3)) as Map;
      expect(req['model'], Groq.thinkModel);
      expect(req['reasoning_effort'], 'low');
      final user = (req['messages'] as List).last['content'] as String;
      expect(user, contains('w60 '));
      expect(user, isNot(contains('w59 ')));
      expect(user, contains('w349'));
      expect(user, isNot(contains('w350')));
      expect(user, contains('so what does it cost'));
    });

    test('tells a question, with or without its mark', () {
      for (final q in [
        'What does it cost',
        'so, any thoughts',
        'That works for you, right',
        'Okay. Can you walk me through the setup.',
        'is this ready?',
        'Tell me about the team',
      ]) {
        expect(CallHelper.isQuestion(q), isTrue, reason: q);
      }
      for (final n in [
        'We shipped the beta on Friday.',
        'I think that covers it',
        'Thoughtful work from the team',
        '',
      ]) {
        expect(CallHelper.isQuestion(n), isFalse, reason: n);
      }
    });

    test('a heard question skips the wait', () async {
      final net = FakeNet((_) => chat('It is 20 a month.'));
      final h = CallHelper(Groq(net, 'k'), clock: () => DateTime(2026));
      await h.ask('we start in May', script: script);
      expect(await h.ask('what does it cost', script: script),
          'It is 20 a month.');
      expect(net.sent, hasLength(2));
      final user = ((jsonDecode(utf8.decode(net.sent.last.$3)) as Map)['messages']
          as List).last['content'] as String;
      expect(user, contains('A question was just heard: what does it cost'));
    });

    test('keeps quiet between cues and on NONE, answers when asked', () async {
      var now = DateTime(2026);
      final net = FakeNet((_) => chat(CallHelper.none));
      final h = CallHelper(Groq(net, 'k'), clock: () => now);
      expect(await h.ask('one', script: script), '');
      expect(await h.ask('two', script: script), ''); // too soon: not sent
      expect(net.sent, hasLength(1));
      expect(await h.ask('what is next?', script: script, asked: true), '');
      expect(net.sent, hasLength(2)); // asked: sent at once
      now = now.add(CallHelper.gap);
      await h.ask('three', script: script);
      expect(net.sent, hasLength(3));
      expect(h.heard, ['one', 'two', 'three']);
    });
  });

  test('Groq hearing sends each phrase once, in order, and not its own voice',
      () async {
    final mic = _FakeMic();
    var deaf = false;
    final net = FakeNet((_) => {'text': 'phrase ${mic.sent}'});
    final heard = <String>[];
    final v = GroqVoice(mic, Groq(net, 'k'), deaf: () => deaf);
    expect(await v.listen((w, done) => heard.add('$w $done')), isTrue);
    mic.give(BytesBuilder()
      ..add(sound(1200))
      ..add(sound(900, loud: false)));
    await Future<void>.delayed(const Duration(milliseconds: 900));
    deaf = true;
    mic.give(BytesBuilder()
      ..add(sound(1200))
      ..add(sound(900, loud: false)));
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await v.stopListening();
    expect(heard, ['phrase 0 true']);
    expect(mic.on, isFalse);
  });
}

class _FakeMic implements Mic {
  bool on = false;
  int sent = 0;
  final _waiting = BytesBuilder();
  void give(BytesBuilder b) => _waiting.add(b.takeBytes());
  @override
  Future<bool> start() async => on = true;
  @override
  Future<Uint8List> take() async => _waiting.takeBytes();
  @override
  Future<void> stop() async => on = false;
}
