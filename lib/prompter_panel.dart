import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'teleprompter_window.dart' show promptSizes, promptSpeed;

/// The teleprompter in the open island: reading only. Writing, the voice and
/// the other options live in its window.
class PrompterPanel extends StatefulWidget {
  const PrompterPanel(this.app, {super.key});
  final App app;

  @override
  State<PrompterPanel> createState() => _PrompterPanelState();
}

class _PrompterPanelState extends State<PrompterPanel>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  Duration? _last; // null until the first frame after a start
  double _carry = 0;

  Map<String, Object?> get _s => widget.app.prompter;
  String get _text => _s['text'] as String? ?? '';
  int get _wpm => _s['wpm'] as int? ?? 140;

  @override
  void dispose() {
    _ticker.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _play(bool on) {
    setState(() {});
    if (on) {
      _last = null;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _tick(Duration t) {
    final dt = _last == null ? 0.0 : (t - _last!).inMicroseconds / 1e6;
    _last = t;
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    _carry += dt *
        promptSpeed(
            words: wordCount(_text), height: p.maxScrollExtent, perMinute: _wpm);
    if (_carry < .25) return;
    final to = p.pixels + _carry;
    _carry = 0;
    if (to >= p.maxScrollExtent) {
      p.jumpTo(p.maxScrollExtent);
      _play(false);
    } else {
      p.jumpTo(to);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = promptSizes[(_s['size'] as int? ?? 1).clamp(0, 3)];
    return Column(children: [
      Head('Teleprompter', actions: [
        IconBtn(_ticker.isActive ? I.pause : I.play,
            _ticker.isActive ? 'Pause scrolling' : 'Start scrolling',
            _text.trim().isEmpty ? null : () => _play(!_ticker.isActive),
            word: _ticker.isActive ? 'Pause' : 'Start'),
        IconBtn(I.edit, 'Edit in its window',
            () => widget.app.openPrompter('window'),
            word: 'Open in a window'),
      ]),
      Expanded(
        child: _text.trim().isEmpty
            ? Empty('No script yet.',
                first: Btn('Write one',
                    () => widget.app.openPrompter('window'), icon: I.edit))
            : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
                children: [
                  Text(_text,
                      textAlign: TextAlign.center,
                      style: T.body.copyWith(fontSize: size, height: 1.4)),
                ],
              ),
      ),
    ]);
  }
}
