import 'dart:async';
import 'dart:typed_data';

import '../core/bridge.dart';
import '../core/module.dart';

class MediaModule extends NotchModule {
  MediaModule(this._bridge);

  final Bridge _bridge;
  String title = '', artist = '';
  bool playing = false, canSeek = false;
  String album = '', app = '';

  /// -1 when the player has no such control; repeat is 0 off, 1 one, 2 all.
  int shuffle = -1, repeat = -1;
  Timer? _sleep;
  DateTime? sleepAt;
  Uint8List? art;
  Duration duration = Duration.zero;
  Duration _pos = Duration.zero;
  final _since = Stopwatch();

  /// Where the track is now, worked out from the last report.
  Duration get position {
    final p = playing ? _pos + _since.elapsed : _pos;
    return p < Duration.zero ? Duration.zero : (p > duration ? duration : p);
  }

  void seek(Duration to) {
    if (!canSeek) return;
    final t = to < Duration.zero ? Duration.zero : (to > duration ? duration : to);
    _pos = t;
    _since
      ..reset()
      ..start();
    unawaited(_bridge.call<void>('mediaSeek', t.inMilliseconds));
    notifyListeners();
  }

  @override
  String get id => 'media';

  bool get has => title.isNotEmpty;

  @override
  Future<void> enable() async {
    await super.enable();
    await _bridge.call<void>('watchMedia', true);
  }

  @override
  Future<void> disable() async {
    await super.disable();
    sleep(0);
    await _bridge.call<void>('watchMedia', false);
    onEvent('media', const {});
  }

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (name != 'media') return;
    // A late event after disable must not bring the state back.
    final d = enabled ? data : const <dynamic, dynamic>{};
    title = d['title'] as String? ?? '';
    artist = d['artist'] as String? ?? '';
    playing = d['playing'] == true;
    canSeek = d['canSeek'] == true;
    album = d['album'] as String? ?? '';
    app = d['app'] as String? ?? '';
    shuffle = d['shuffle'] as int? ?? -1;
    repeat = d['repeat'] as int? ?? -1;
    duration = Duration(milliseconds: (d['duration'] as num? ?? 0).toInt());
    _pos = Duration(milliseconds: (d['position'] as num? ?? 0).toInt());
    _since
      ..reset()
      ..start();
    // The cover is sent only when the track changes.
    if (d.containsKey('art')) {
      final a = d['art'];
      art = a is Uint8List && a.isNotEmpty ? a : null;
    } else if (title.isEmpty) {
      art = null;
    }
    notifyListeners();
  }

  void send(String command) => _bridge.action('media:$command');
  void command(String c) => unawaited(_bridge.call<void>('mediaCommand', c));
  void openPlayer() {
    if (app.isNotEmpty) unawaited(_bridge.call<void>('openPlayer', app));
  }

  /// Pauses after [minutes]; 0 turns it off.
  void sleep(int minutes) {
    _sleep?.cancel();
    sleepAt = null;
    if (minutes > 0) {
      sleepAt = DateTime.now().add(Duration(minutes: minutes));
      _sleep = Timer(Duration(minutes: minutes), () {
        sleepAt = null;
        if (playing) send('toggle');
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sleep?.cancel();
    super.dispose();
  }
}

class AudioSession {
  AudioSession(this.pid, this.name, this.volume, this.muted);
  final int pid;
  final String name;
  double volume;
  bool muted;
}

/// Master, microphone and per-app levels. Reads only on demand or on events.
class AudioState extends NotchModule {
  AudioState(this._bridge);

  final Bridge _bridge;
  double volume = 0;
  bool muted = false, micMuted = false;
  List<AudioSession> sessions = [];

  @override
  String get id => 'audio';

  Future<void> refresh() async {
    final s = await _bridge.call<Map<dynamic, dynamic>>('audioState');
    final l = await _bridge.call<List<dynamic>>('audioSessions');
    volume = (s?['volume'] as num? ?? 0).toDouble();
    muted = s?['muted'] == true;
    micMuted = s?['micMuted'] == true;
    sessions = [
      for (final e in (l ?? const []).whereType<Map<dynamic, dynamic>>())
        AudioSession(e['pid'] as int, e['name'] as String,
            (e['volume'] as num).toDouble(), e['muted'] == true),
    ];
    notifyListeners();
  }

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (name == 'volume') {
      volume = (data['volume'] as num).toDouble();
      muted = data['muted'] == true;
    } else if (name == 'mic') {
      micMuted = data['muted'] == true;
    } else {
      return;
    }
    notifyListeners();
  }

  void setVolume(double v) {
    volume = v;
    unawaited(_bridge.call<void>('setVolume', v));
    notifyListeners();
  }

  void toggleMute() => unawaited(_bridge.call<void>('setMute', !muted));
  void toggleMic() => unawaited(_bridge.call<void>('setMicMute', !micMuted));

  void setSession(AudioSession s, {double? volume, bool? muted}) {
    s.volume = volume ?? s.volume;
    s.muted = muted ?? s.muted;
    unawaited(_bridge.call<void>('setSession',
        {'pid': s.pid, 'volume': s.volume, 'muted': s.muted}));
    notifyListeners();
  }
}
