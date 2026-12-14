import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:speech_to_text/speech_to_text.dart';

import 'groq.dart';

/// Ears. The teleprompter talks to this, never to the package, so a test can
/// stand in for it.
abstract class Voice {
  /// Starts listening; [onHeard] gets the words of the phrase so far and
  /// whether the phrase is over. False when the PC cannot listen.
  Future<bool> listen(void Function(String words, bool done) onHeard);
  Future<void> stopListening();
}

/// Windows' own speech recognition: no download, nothing leaves the PC.
class SystemVoice implements Voice {
  final _stt = SpeechToText();
  bool _want = false, _ready = false;
  void Function(String, bool)? _onHeard;

  @override
  Future<bool> listen(void Function(String words, bool done) onHeard) async {
    _onHeard = onHeard;
    _ready = _ready ||
        await _stt.initialize(onStatus: (s) {
          // Windows ends a session after a pause; keep going while wanted.
          if (_want && (s == 'done' || s == 'notListening')) _begin();
        }, onError: (_) {
          if (_want) Timer(const Duration(seconds: 1), _begin);
        });
    if (!_ready) return false;
    _want = true;
    await _begin();
    return true;
  }

  Future<void> _begin() async {
    if (!_want || _stt.isListening) return;
    await _stt.listen(
      onResult: (r) => _onHeard?.call(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  @override
  Future<void> stopListening() async {
    _want = false;
    if (_ready) await _stt.stop();
  }
}


/// The window's microphone, as raw 16 kHz mono 16-bit samples.
abstract class Mic {
  Future<bool> start();
  Future<Uint8List> take();
  Future<void> stop();
}

/// The window's mouth: Windows' own voice.
abstract class Speaker {
  /// False when the PC has no voice.
  Future<bool> say(String text);
  Future<void> hush();

  /// Where the word being said starts in the text, or -1 once done.
  Future<int> at();
}

/// Cuts a stream of samples into phrases at pauses, so each one can be heard
/// on its own. Quiet stretches are dropped: they cost a request and make
/// Whisper imagine words.
class Phrases {
  static const rate = 16000, frame = rate ~/ 10; // 100 ms
  static const _minVoiced = 6, _pause = 6, _longest = 80; // frames

  final _now = BytesBuilder();
  final _carry = BytesBuilder(); // part of a frame left over
  int _frames = 0, _voiced = 0, _quiet = 0;
  double floor = 300; // the room's own noise

  /// Takes samples; returns the phrases they finish.
  List<Uint8List> add(Uint8List bytes) {
    _carry.add(bytes);
    final all = _carry.takeBytes();
    final out = <Uint8List>[];
    var i = 0;
    for (; i + frame * 2 <= all.length; i += frame * 2) {
      final f = Uint8List.sublistView(all, i, i + frame * 2);
      final r = _rms(f);
      final loud = r > max(250.0, floor * 3);
      // The floor drops at once and rises slowly, slowest while talking.
      floor = r < floor ? r : floor + (r - floor) * (loud ? .0005 : .05);
      if (_frames == 0 && !loud) continue; // nothing said yet
      _now.add(f);
      _frames++;
      if (loud) {
        _voiced++;
        _quiet = 0;
      } else {
        _quiet++;
      }
      if (_quiet >= _pause || _frames >= _longest) {
        final p = _now.takeBytes();
        if (_voiced >= _minVoiced) out.add(p);
        _frames = _voiced = _quiet = 0;
      }
    }
    _carry.add(Uint8List.sublistView(all, i));
    return out;
  }

  static double _rms(Uint8List f) {
    final d = ByteData.sublistView(f);
    var sum = 0.0;
    for (var i = 0; i + 1 < f.length; i += 2) {
      final v = d.getInt16(i, Endian.little);
      sum += v * v;
    }
    return sqrt(sum / (f.length / 2));
  }
}

/// Hears through the microphone and Groq's Whisper, for PCs without a speech
/// recognizer (Windows 11 dropped its own). Each phrase arrives finished.
class GroqVoice implements Voice {
  GroqVoice(this.mic, this.groq, {this.hint = '', this.deaf});
  final Mic mic;
  final Groq groq;

  /// The script's opening words, to spell its names right.
  final String hint;

  /// True while the PC itself is talking, so it does not hear itself.
  final bool Function()? deaf;

  /// Called with the reason when Groq cannot hear.
  void Function(String why)? onTrouble;

  Timer? _poll;
  final _phrases = Phrases();
  Future<void> _queue = Future.value();

  @override
  Future<bool> listen(void Function(String words, bool done) onHeard) async {
    if (!await mic.start()) return false;
    _poll = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      final got = await mic.take();
      if (deaf?.call() ?? false) return;
      for (final p in _phrases.add(got)) {
        // One request at a time keeps the order and the free limits.
        _queue = _queue.then((_) async {
          try {
            final words = await groq.hear(wav(p), hint: hint);
            if (words.isNotEmpty && _poll != null) onHeard(words, true);
          } on Exception catch (e) {
            onTrouble?.call('$e');
          }
        });
      }
    });
    return true;
  }

  @override
  Future<void> stopListening() async {
    _poll?.cancel();
    _poll = null;
    await mic.stop();
  }
}
