import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'core/net.dart';
import 'core/trace.dart';
import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/agent_link.dart';
import 'modules/call_helper.dart';
import 'modules/groq.dart';
import 'modules/prompt_follow.dart';
import 'modules/voice.dart';

/// Pixels a second, so that a page of text passes at a reading speed.
const promptSizes = [22.0, 28.0, 36.0, 46.0];

double promptSpeed(
        {required int words, required double height, required int perMinute}) =>
    words == 0 || height <= 0 ? 0 : height / (words / perMinute * 60);

class TeleprompterApp extends StatelessWidget {
  const TeleprompterApp(this.link,
      {super.key, this.voice, this.speaker, this.helper});
  final WindowLink link;
  final Voice? voice;
  final Speaker? speaker;
  final CallHelper? helper;

  @override
  Widget build(BuildContext context) => ToolApp(link,
      title: 'Teleprompter',
      child: Teleprompter(link, voice: voice, speaker: speaker, helper: helper));
}

class Teleprompter extends StatefulWidget {
  const Teleprompter(this.link,
      {super.key, this.voice, this.speaker, this.helper});
  final WindowLink link;

  /// Ears: Groq's with a key, else the PC's own, when null.
  final Voice? voice;

  /// Mouth: the PC's own voice when null.
  final Speaker? speaker;

  /// The call helper: Notch's own with a Groq key, when null.
  final CallHelper? helper;

  @override
  State<Teleprompter> createState() => _TeleprompterState();
}

class _TeleprompterState extends State<Teleprompter>
    with SingleTickerProviderStateMixin {
  static const sizes = promptSizes;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _ready = false, _editing = false, _options = false, _over = false;
  bool _playing = false, _top = true;
  int _wpm = 140, _size = 1;
  bool _hide = true, _mirror = false, _pause = true;
  double _carry = 0;

  // Following the speaker, and an agent that answers.
  Voice? _voice;
  final _agent = TextEditingController();
  PromptFollow _follow = PromptFollow('');
  bool _listening = false;
  int _seen = 0; // words of the current phrase already followed
  String _note = '';

  // The call helper, through Groq. The key lives sealed to this Windows user.
  final _net = Net(allowed: (_) => true);
  final _keyField = TextEditingController();
  final _question = TextEditingController();
  String _key = '', _sealed = '', _cue = '';
  bool _speakCues = false, _asking = false;
  CallHelper? _helperNow;
  CallHelper? get _helper => widget.helper ??
      (_key.isEmpty
          ? null
          : _helperNow?.groq.key == _key
              ? _helperNow
              : _helperNow = CallHelper(Groq(_net, _key)));

  // Reading aloud, and saying the helper's cues.
  late final Speaker _speaker = widget.speaker ?? _WindowSpeaker(widget.link);
  bool _reading = false, _talking = false;
  int _readFrom = 0;
  Timer? _mouth;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.link.listen((m) {
      final s = m['state'];
      if (s is! Map || _ready) return;
      setState(() {
        _ready = true;
        _text.text = s['text'] as String? ?? '';
        _wpm = s['wpm'] as int? ?? 140;
        _size = (s['size'] as int? ?? 1).clamp(0, 3);
        _hide = s['hide'] != false;
        _mirror = s['mirror'] == true;
        _pause = s['pause'] != false;
        _agent.text = s['agent'] as String? ?? '';
        _speakCues = s['speak'] == true;
        _sealed = s['groq'] as String? ?? '';
        _editing = _text.text.trim().isEmpty;
      });
      Trace.emit({'k': 'ready', 'w': 'teleprompter'});
      widget.link.hideFromCapture(_hide);
      unawaited(_unseal());
    });
    widget.link.hello();
  }

  Future<void> _unseal() async {
    if (_sealed.isEmpty) return;
    try {
      final plain = await widget.link
          .call<Uint8List>('unprotect', base64Decode(_sealed));
      if (plain != null && plain.isNotEmpty && mounted) {
        setState(() => _key = _keyField.text = utf8.decode(plain));
      }
    } on Exception {
      // A key sealed by another Windows user stays unread.
    }
  }

  Future<void> _setKey(String k) async {
    _key = k.trim();
    _sealed = '';
    if (_key.isNotEmpty) {
      final sealed = await widget.link
          .call<Uint8List>('protect', Uint8List.fromList(utf8.encode(_key)));
      if (sealed != null) _sealed = base64Encode(sealed);
    }
    if (mounted) setState(() {});
    _save();
  }

  @override
  void dispose() {
    if (_listening) unawaited(_voice?.stopListening());
    _mouth?.cancel();
    if (_reading || _talking) unawaited(_speaker.hush());
    _keyField.dispose();
    _question.dispose();
    _agent.dispose();
    _ticker.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _save() => widget.link.send({
        'cmd': 'save',
        'text': _text.text,
        'wpm': _wpm,
        'size': _size,
        'hide': _hide,
        'mirror': _mirror,
        'pause': _pause,
        'agent': _agent.text.trim(),
        'speak': _speakCues,
        'groq': _sealed,
      });

  Future<void> _toggleListen() async {
    if (_listening) {
      await _voice?.stopListening();
      setState(() => _listening = false);
      return;
    }
    _follow = PromptFollow(_text.text);
    _seen = 0;
    if (_editing) setState(() => _editing = false);
    _run(false); // the voice moves the text now
    // Windows 11 has no speech recognizer of its own; Groq hears instead.
    final v = _voice = widget.voice ??
        (_key.isEmpty
            ? SystemVoice()
            : (GroqVoice(_WindowMic(widget.link), Groq(_net, _key),
                hint: _follow.words.take(60).join(' '),
                deaf: () => _reading || _talking)
              ..onTrouble = (why) {
                if (mounted) setState(() => _note = why);
              }));
    final ok = await v.listen(_heard);
    if (!mounted) return;
    setState(() {
      _listening = ok;
      _note = ok
          ? ''
          : _key.isEmpty
              ? 'This PC has no speech recognizer. Add a free Groq key in '
                  'Options to follow your voice.'
              : 'The microphone did not open. Check Settings, Privacy, '
                  'Microphone.';
    });
  }

  /// A phrase so far. Only its new words move the text; a finished phrase
  /// goes to the agent, if there is one.
  void _heard(String words, bool done) {
    final w = words.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    final fresh = w.skip(_seen).join(' ');
    _seen = done ? 0 : w.length;
    if (fresh.isNotEmpty) {
      _follow.hear(fresh);
      if (_scroll.hasClients) {
        unawaited(_scroll.animateTo(
            _follow.fraction * _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut));
      }
    }
    if (done && words.trim().isNotEmpty) unawaited(_ask(words));
  }

  /// A finished phrase, or a typed question when [asked], to whoever
  /// answers: Notch's helper with a Groq key, else an A2A agent.
  Future<void> _ask(String said, {bool asked = false}) async {
    final url = Uri.tryParse(_agent.text.trim());
    final helper = _helper;
    if (helper == null && (url == null || !url.hasAuthority)) return;
    try {
      // Typing the key or address here is the person's yes to going online.
      final reply = helper != null
          ? await helper.ask(said,
              script: _text.text, at: _follow.at, asked: asked)
          : await A2aAgent(_net, url!)
              .ask(said, script: _text.text, at: _follow.at);
      if (reply.isEmpty || !mounted) return;
      setState(() => _cue = reply);
      if (_speakCues && !_reading && await _speaker.say(reply)) {
        _talking = true;
        _listenToMouth();
      }
    } on NetError catch (e) {
      if (mounted) setState(() => _note = e.message);
    }
  }

  void _askNow() {
    final q = _question.text.trim();
    if (q.isEmpty) return;
    _question.clear();
    setState(() => _cue = '…');
    unawaited(_ask(q, asked: true));
  }

  /// Reads the script aloud from where the text is, and moves with the voice.
  Future<void> _readAloud() async {
    if (_reading) {
      await _speaker.hush();
      _mouth?.cancel();
      setState(() => _reading = _talking = false);
      return;
    }
    final text = _text.text;
    var from = 0;
    if (_scroll.hasClients && _scroll.position.maxScrollExtent > 0) {
      final f = _scroll.offset / _scroll.position.maxScrollExtent;
      final i = (f * text.length).floor().clamp(0, text.length);
      final gap = text.indexOf(RegExp(r'\s'), i);
      from = i == 0 || gap < 0 ? i : gap + 1;
    }
    if (!await _speaker.say(spoken(text.substring(from)))) {
      if (mounted) {
        setState(() => _note = 'This PC has no voice. Add one in Settings, '
            'Time and language, Speech.');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _editing = false;
      _reading = true;
      _readFrom = from;
    });
    _run(false); // the voice moves the text now
    _listenToMouth();
  }

  void _listenToMouth() {
    _mouth?.cancel();
    _mouth = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final at = await _speaker.at();
      if (!mounted) return;
      if (at < 0) {
        _mouth?.cancel();
        setState(() => _reading = _talking = false);
        return;
      }
      final len = _text.text.length;
      if (_reading && len > 0 && _scroll.hasClients) {
        unawaited(_scroll.animateTo(
            (_readFrom + at) / len * _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 240),
            curve: Curves.linear));
      }
    });
  }

  // Runs only while the text is moving.
  void _run(bool on) {
    setState(() => _playing = on);
    _update();
  }

  void _update() {
    final go = _playing && !_editing && !(_pause && _over);
    if (go && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    } else if (!go && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration t) {
    final dt = _last == Duration.zero ? 0.0 : (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final pad = p.viewportDimension;
    final body = p.maxScrollExtent + p.viewportDimension - pad;
    _carry += dt *
        promptSpeed(
            words: wordCount(_text.text), height: body, perMinute: _wpm);
    if (_carry < .25) return;
    final to = p.pixels + _carry;
    _carry = 0;
    if (to >= p.maxScrollExtent) {
      p.jumpTo(p.maxScrollExtent);
      _run(false);
    } else {
      p.jumpTo(to);
    }
  }

  void _back() {
    if (!_scroll.hasClients) return;
    final line = sizes[_size] * 1.4;
    _scroll.jumpTo(max(0, _scroll.offset - line));
  }

  void _speed(int d) {
    setState(() => _wpm = (_wpm + d).clamp(40, 320));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox();
    return CallbackShortcuts(
      bindings: {
        if (!_editing) ...{
          const SingleActivator(LogicalKeyboardKey.space): () => _run(!_playing),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _speed(10),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _speed(-10),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): _back,
        },
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: T.shell,
          child: Column(children: [
            _bar(),
            Expanded(
              child: MouseRegion(
                onEnter: (_) {
                  _over = true;
                  _update();
                },
                onExit: (_) {
                  _over = false;
                  _update();
                },
                child: _editing ? _editor() : _reader(),
              ),
            ),
            AnimatedBuilder(
              animation: _scroll,
              builder: (context, _) {
                final p = _scroll.hasClients && _scroll.position.hasContentDimensions
                    ? _scroll.position
                    : null;
                final v = p == null || p.maxScrollExtent <= 0
                    ? 0.0
                    : (p.pixels / p.maxScrollExtent).clamp(0.0, 1.0);
                return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                        widthFactor: v,
                        child: Container(height: 2, color: T.accent)));
              },
            ),
            if (_options) _settings(),
            if (_note.isNotEmpty || _cue.isNotEmpty || _asking) _strip(),
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: FittedBox(fit: BoxFit.scaleDown, child: _controls())),
          ]),
        ),
      ),
    );
  }

  Widget _bar() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        supportedDevices: dragDevices,
        onPanStart: (_) => widget.link.drag(),
        child: SizedBox(
          height: 32,
          child: Row(children: [
            const SizedBox(width: 14),
            Expanded(child: Text('Teleprompter', style: T.small)),
            IconBtn(I.notch, 'Show in the island',
                () => widget.link.send({'cmd': 'island'}),
                bare: true, box: 32, size: 14, color: T.dim),
            IconBtn(I.pin, 'Keep on top', () {
              setState(() => _top = !_top);
              widget.link.keepOnTop(_top);
            }, bare: true, box: 32, size: 14, color: _top ? T.accent : T.dim),
            IconBtn(I.x, 'Close', widget.link.close,
                bare: true, box: 32, size: 14, color: T.dim),
            const SizedBox(width: 4),
          ]),
        ),
      );

  Widget _editor() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: TextField(
          controller: _text,
          autofocus: true,
          expands: true,
          maxLines: null,
          onChanged: (_) => _save(),
          textAlignVertical: TextAlignVertical.top,
          cursorColor: T.accent,
          style: T.body.copyWith(fontSize: 17, height: 1.5),
          decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Write or paste what you will say',
              hintStyle: T.body.copyWith(color: T.dim)),
        ),
      );

  Widget _reader() => LayoutBuilder(builder: (context, box) {
        final fs = sizes[_size];
        final child = ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(
              40, box.maxHeight * .36, 40, box.maxHeight * .64),
          children: [
            Text(_text.text.trim(),
                textAlign: TextAlign.center,
                style: T.strong.copyWith(
                    fontSize: fs, height: 1.4, fontWeight: FontWeight.w500)),
          ],
        );
        // The middle is bright; lines fade as they come and go.
        final faded = ShaderMask(
          shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x33FFFFFF),
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x66FFFFFF)
              ],
              stops: [0, .34, .62, 1]).createShader(r),
          blendMode: BlendMode.modulate,
          child: child,
        );
        return _mirror
            ? Transform.flip(flipX: true, child: faded)
            : faded;
      });

  Widget _controls() => Glass(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconBtn(I.up, 'Back one line', _back, bare: true, tipBelow: false),
          IconBtn(_playing ? I.pause : I.play,
              _playing ? 'Pause scrolling' : 'Start scrolling', () {
            if (_editing) setState(() => _editing = false);
            _run(!_playing);
          }, fill: T.accent, color: T.ink, tipBelow: false),
          IconBtn(I.mic, _listening ? 'Stop following my voice' : 'Follow my voice',
              _toggleListen,
              bare: true, tipBelow: false, color: _listening ? T.accent : null),
          IconBtn(_reading ? I.stop : I.volume,
              _reading ? 'Stop reading aloud' : 'Read aloud', _readAloud,
              bare: true, tipBelow: false, color: _reading ? T.accent : null),
          if (_helper != null)
            IconBtn(I.star, 'Ask the helper',
                () => setState(() => _asking = !_asking),
                bare: true, tipBelow: false, color: _asking ? T.accent : null),
          const SizedBox(width: 12),
          Text('$_wpm words/min', style: T.digits(16)),
          const SizedBox(width: 8),
          IconBtn(I.min, 'Slower', () => _speed(-10),
              bare: true, tipBelow: false),
          IconBtn(I.plus, 'Faster', () => _speed(10),
              bare: true, tipBelow: false),
          IconBtn(I.text, 'Text size', () {
            setState(() => _size = (_size + 1) % sizes.length);
            _save();
          }, bare: true, tipBelow: false),
          IconBtn(_editing ? I.check : I.edit,
              _editing ? 'Done' : 'Edit the script', () {
            setState(() {
              _editing = !_editing;
              if (_editing) _playing = false;
            });
            _update();
          }, bare: true, tipBelow: false),
          IconBtn(I.tune, 'Options',
              () => setState(() => _options = !_options),
              bare: true, tipBelow: false, color: _options ? T.accent : null),
        ]),
      );

  Widget _settings() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Tile(
          pad: 8,
          child: Column(children: [
            for (final (label, v, set) in <(String, bool, ValueChanged<bool>)>[
              ('Hide from screen sharing', _hide, (b) {
                _hide = b;
                widget.link.hideFromCapture(b);
              }),
              ('Mirror text', _mirror, (b) => _mirror = b),
              ('Pause when I hover', _pause, (b) {
                _pause = b;
                _update();
              }),
            ])
              SizedBox(
                height: 38,
                child: Row(children: [
                  const SizedBox(width: 8),
                  Expanded(child: Text(label, style: T.body)),
                  Sw(label, v, (b) {
                    setState(() => set(b));
                    _save();
                  }),
                  const SizedBox(width: 8),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: TextField(
                controller: _agent,
                onChanged: (_) => _save(),
                style: T.body,
                cursorColor: T.accent,
                decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Agent address (A2A), to talk back to',
                    hintStyle: T.body.copyWith(color: T.dim)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: TextField(
                controller: _keyField,
                obscureText: true,
                onChanged: (k) => unawaited(_setKey(k)),
                style: T.body,
                cursorColor: T.accent,
                decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Groq key, for the call helper and hearing '
                        '(free at console.groq.com)',
                    hintStyle: T.body.copyWith(color: T.dim)),
              ),
            ),
            SizedBox(
              height: 38,
              child: Row(children: [
                const SizedBox(width: 8),
                Expanded(
                    child: Text("Say the helper's cues aloud", style: T.body)),
                Sw("Say the helper's cues aloud", _speakCues, (b) {
                  setState(() => _speakCues = b);
                  _save();
                }),
                const SizedBox(width: 8),
              ]),
            ),
          ]),
        ),
      );

  // The helper's cue, a problem to fix, or a question to ask.
  Widget _strip() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Tile(
          pad: 8,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_note.isNotEmpty || _cue.isNotEmpty)
              Row(children: [
                const SizedBox(width: 6),
                Ic(_note.isNotEmpty ? I.warn : I.star,
                    color: _note.isNotEmpty ? T.dim : T.accent),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(_note.isNotEmpty ? _note : _cue,
                        style: _note.isNotEmpty ? T.small : T.strong,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis)),
                IconBtn(I.x, 'Dismiss', () => setState(() => _note = _cue = ''),
                    bare: true, box: 28, size: 13, tipBelow: false),
              ]),
            if (_asking)
              TextField(
                controller: _question,
                autofocus: true,
                onSubmitted: (_) => _askNow(),
                style: T.body,
                cursorColor: T.accent,
                decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Ask the helper, then press Enter',
                    hintStyle: T.body.copyWith(color: T.dim)),
              ),
          ]),
        ),
      );
}

/// The script as it should sound: Markdown marks become silence, keeping
/// every other character where it was so the voice's place maps back.
String spoken(String text) => text.replaceAllMapped(
    RegExp(r'[#*_`>|~]|-{2,}'), (m) => ' ' * m[0]!.length);

class _WindowMic implements Mic {
  _WindowMic(this.link);
  final WindowLink link;
  @override
  Future<bool> start() async => await link.call<bool>('micStart') ?? false;
  @override
  Future<Uint8List> take() async =>
      await link.call<Uint8List>('micTake') ?? Uint8List(0);
  @override
  Future<void> stop() => link.call<void>('micStop');
}

class _WindowSpeaker implements Speaker {
  _WindowSpeaker(this.link);
  final WindowLink link;
  @override
  Future<bool> say(String text) async =>
      await link.call<bool>('say', text) ?? false;
  @override
  Future<void> hush() => link.call<void>('hush');
  @override
  Future<int> at() async => await link.call<int>('sayingAt') ?? -1;
}

/// A small player that stays on top.
class MiniPlayerApp extends StatelessWidget {
  const MiniPlayerApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Mini player', child: _Mini(link));
}

class _Mini extends StatefulWidget {
  const _Mini(this.link);
  final WindowLink link;

  @override
  State<_Mini> createState() => _MiniState();
}

class _MiniState extends State<_Mini> {
  Map<dynamic, dynamic> _s = const {};

  @override
  void initState() {
    super.initState();
    widget.link.listen((m) {
      if (m['state'] is Map) setState(() => _s = m['state'] as Map);
    });
    widget.link.hello();
  }

  @override
  Widget build(BuildContext context) {
    void send(String c) => widget.link.send({'cmd': c});
    final playing = _s['playing'] == true;
    final art = _s['art'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: dragDevices,
      onPanStart: (_) => widget.link.drag(),
      child: Container(
        color: T.shell,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox.square(
              dimension: 72,
              child: art is String && art.isNotEmpty
                  ? Image.memory(decodeArt(art),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      cacheWidth: 160,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: T.raised))
                  : ColoredBox(
                      color: T.raised,
                      child: Center(child: Ic(I.wave, color: T.dim))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_s['title'] as String? ?? 'Nothing playing',
                      style: T.strong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(_s['artist'] as String? ?? '',
                      style: T.small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Row(children: [
                    IconBtn(I.prev, 'Previous track', () => send('prev'),
                        bare: true, box: 34, size: 17),
                    IconBtn(playing ? I.pause : I.play,
                        playing ? 'Pause' : 'Play', () => send('toggle'),
                        box: 36, size: 18, fill: T.accent, color: T.ink),
                    IconBtn(I.next, 'Next track', () => send('next'),
                        bare: true, box: 34, size: 17),
                    const Spacer(),
                    IconBtn(I.x, 'Close', widget.link.close,
                        bare: true, box: 30, size: 14, color: T.dim),
                  ]),
                ]),
          ),
        ]),
      ),
    );
  }
}
