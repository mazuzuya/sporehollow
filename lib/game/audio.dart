// Game audio. SFX and BGM are plain mp3 files under assets/audio/ — replace
// the files (same names) to change the sound; no code change needed.
//
//   assets/audio/sfx/<name>.mp3   one-shot effects, played from a small pool
//   assets/audio/bgm/<name>.mp3   looping music, one track at a time
import 'package:audioplayers/audioplayers.dart';

/// Every sfx name the game can request (file: assets/audio/sfx/NAME.mp3).
const List<String> kSfxNames = [
  // ui
  'click', 'back', 'confirm', 'pause',
  // player
  'attack', 'hit', 'block', 'hurt', 'dodge', 'jump', 'land', 'footstep', 'skill', 'heal', 'evolve', 'player_die',
  // enemies & boss
  'charge', 'enemy_die', 'boss_roar', 'boss_slam', 'boss_phase', 'spray', 'wave',
  // world
  'pickup', 'chest', 'door', 'lever', 'bell', 'wrong', 'solve', 'checkpoint', 'pod_break', 'victory',
];

/// Every bgm name (file: assets/audio/bgm/NAME.mp3).
const List<String> kBgmNames = ['bgm_title', 'bgm_explore', 'bgm_battle', 'bgm_boss'];

// Per-sfx volume (default 1.0).
const Map<String, double> _volume = {
  'footstep': 0.5,
  'land': 0.7,
  'click': 0.8,
  'back': 0.8,
  'hit': 0.9,
};

// Bell pitch per index (ratios of C5 E5 G5 A4) via playback rate.
const List<double> _bellRates = [1.0, 1.26, 1.5, 0.84];

const double _bgmVolume = 0.5;

// No audio focus + mix with others: sfx must never pause or duck the bgm.
AudioContext _mixContext() => AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: false,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.none,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {AVAudioSessionOptions.mixWithOthers},
      ),
    );

class GameAudio {
  final List<AudioPlayer> _pool = [];
  AudioPlayer? _bgm;
  final List<double> _rates = [];
  int _next = 0;
  int _bgmCheckAt = 0;
  bool _muted = false;
  bool _ducked = false;
  String? _bgmName;
  final Map<String, int> _last = {};
  final Stopwatch _clock = Stopwatch()..start();
  bool _ok = true;

  GameAudio() {
    try {
      final ctx = _mixContext();
      AudioPlayer.global.setAudioContext(ctx).catchError((_) {});
      for (int i = 0; i < 8; i++) {
        final p = AudioPlayer();
        p.setAudioContext(ctx).catchError((_) {});
        // SoundPool: cheap short sfx, no MediaPlayer churn (which crashed the
        // Android media server when played every few frames).
        p.setPlayerMode(PlayerMode.lowLatency).catchError((_) {});
        p.setReleaseMode(ReleaseMode.stop);
        _pool.add(p);
        _rates.add(1.0);
      }
      _bgm = AudioPlayer()
        ..setAudioContext(ctx).catchError((_) {})
        ..setReleaseMode(ReleaseMode.loop);
    } catch (_) {
      _ok = false;
    }
  }

  bool get muted => _muted;
  set muted(bool v) {
    _muted = v;
    _applyBgmVolume();
    if (v) {
      _safe(() => _bgm?.pause());
    } else if (_bgmName != null) {
      _safe(() => _bgm?.resume());
    }
  }

  /// Quiet the music (e.g. while paused) without stopping it.
  set ducked(bool v) {
    if (_ducked == v) return;
    _ducked = v;
    _applyBgmVolume();
  }

  void _safe(void Function() f) {
    try {
      f();
    } catch (_) {
      // audio is optional
    }
  }

  void _applyBgmVolume() => _safe(() => _bgm?.setVolume(_muted ? 0 : _bgmVolume * (_ducked ? 0.4 : 1)));

  /// Play a one-shot effect. [arg] shifts pitch for 'attack' (combo step) and
  /// picks the note for 'bell'.
  void play(String name, [int arg = 0]) {
    if (_muted || !_ok || _pool.isEmpty) return;
    final now = _clock.elapsedMilliseconds;
    if (now - (_last[name] ?? -1000) < 40) return;
    _last[name] = now;
    try {
      final idx = _next;
      final p = _pool[idx];
      _next = (_next + 1) % _pool.length;
      final rate = switch (name) {
        'attack' => 1.0 + 0.12 * arg,
        'bell' => arg >= 0 && arg < _bellRates.length ? _bellRates[arg] : 1.0,
        _ => 1.0,
      };
      final Future<void> prep = rate == _rates[idx] ? Future.value() : p.setPlaybackRate(rate);
      _rates[idx] = rate;
      prep.then((_) => p.play(AssetSource('audio/sfx/$name.mp3'), volume: _volume[name] ?? 1.0)).catchError((_) {});
    } catch (_) {
      // audio is optional
    }
  }

  /// Switch the looping music. Null stops it. Same track = no restart.
  void playBgm(String? name) {
    if (!_ok || _bgm == null) return;
    if (name == _bgmName) {
      // Watchdog: if the platform killed the music (e.g. media server
      // restart), start it again, at most every 3 seconds.
      final now = _clock.elapsedMilliseconds;
      if (name != null && !_muted && now >= _bgmCheckAt) {
        _bgmCheckAt = now + 3000;
        final st = _bgm!.state;
        if (st == PlayerState.stopped || st == PlayerState.completed || st == PlayerState.disposed) {
          _bgmName = null;
          playBgm(name);
        }
      }
      return;
    }
    _bgmCheckAt = _clock.elapsedMilliseconds + 3000;
    _bgmName = name;
    final b = _bgm!;
    try {
      if (name == null) {
        b.stop().catchError((_) {});
        return;
      }
      _applyBgmVolume();
      b.stop().then((_) {
        if (_bgmName != name) return null; // changed again meanwhile
        return b.play(AssetSource('audio/bgm/$name.mp3'), volume: _muted ? 0 : _bgmVolume * (_ducked ? 0.4 : 1));
      }).then((_) {
        if (_muted && _bgmName == name) b.pause();
      }).catchError((_) {});
    } catch (_) {
      // audio is optional
    }
  }

  void dispose() {
    for (final p in _pool) {
      p.dispose();
    }
    _bgm?.dispose();
  }
}
