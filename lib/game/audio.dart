// Synthesized sound set (soft, woody, storybook). Same recipe as the web
// version's WebAudio graph: filtered noise bursts and enveloped oscillators,
// rendered once to WAV buffers at start and played from a small pool.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

const int _sr = 22050;
const double _master = 0.7;

class _Buf {
  Float64List d;
  _Buf(double seconds) : d = Float64List((seconds * _sr).ceil() + 1);

  void _grow(int n) {
    if (n <= d.length) return;
    final nd = Float64List(n);
    nd.setAll(0, d);
    d = nd;
  }

  void noise(double dur,
      {double freq = 1200, double q = 0.8, double vol = 0.4, String type = 'bandpass', double sweep = 0, double delay = 0}) {
    final rnd = math.Random();
    final len = math.max(1, (_sr * dur).floor());
    final start = (delay * _sr).round();
    _grow(start + len + 1);
    final endF = sweep != 0 ? math.max(60.0, freq * sweep) : freq;
    double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    for (int i = 0; i < len; i++) {
      final k = i / len;
      final f = sweep != 0 ? freq * math.pow(endF / freq, k) : freq;
      final w0 = 2 * math.pi * math.min(f, _sr * 0.45) / _sr;
      final cw = math.cos(w0), sw = math.sin(w0);
      final alpha = sw / (2 * q);
      double b0, b1, b2;
      if (type == 'lowpass') {
        b0 = (1 - cw) / 2;
        b1 = 1 - cw;
        b2 = (1 - cw) / 2;
      } else {
        b0 = alpha;
        b1 = 0;
        b2 = -alpha;
      }
      final a0 = 1 + alpha, a1 = -2 * cw, a2 = 1 - alpha;
      final x = (rnd.nextDouble() * 2 - 1) * (1 - k);
      final y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = y;
      final g = vol * math.pow(0.001 / vol, k);
      d[start + i] += y * g;
    }
  }

  void tone(double freq, double dur, {String type = 'sine', double vol = 0.2, double delay = 0, double slide = 0}) {
    final start = (delay * _sr).round();
    final len = ((dur + 0.02) * _sr).round();
    _grow(start + len + 1);
    final endF = slide != 0 ? math.max(30.0, freq * slide) : freq;
    double phase = 0;
    for (int i = 0; i < len; i++) {
      final t = i / _sr;
      final k = math.min(1.0, t / dur);
      final f = slide != 0 ? freq * math.pow(endF / freq, k) : freq;
      phase += f / _sr;
      phase -= phase.floorToDouble();
      double s;
      switch (type) {
        case 'square':
          s = phase < 0.5 ? 1 : -1;
          break;
        case 'sawtooth':
          s = 2 * phase - 1;
          break;
        case 'triangle':
          s = 1 - 4 * (phase - 0.5).abs();
          break;
        default:
          s = math.sin(2 * math.pi * phase);
      }
      double g;
      if (t < 0.01) {
        g = 0.0001 * math.pow(vol / 0.0001, t / 0.01);
      } else if (t < dur) {
        g = vol * math.pow(0.0001 / vol, (t - 0.01) / (dur - 0.01));
      } else {
        g = 0.0001;
      }
      d[start + i] += s * g;
    }
  }

  Uint8List wav() {
    final n = d.length;
    final bytes = ByteData(44 + n * 2);
    void str(int o, String s) {
      for (int i = 0; i < s.length; i++) {
        bytes.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    bytes.setUint32(4, 36 + n * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, _sr, Endian.little);
    bytes.setUint32(28, _sr * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    str(36, 'data');
    bytes.setUint32(40, n * 2, Endian.little);
    for (int i = 0; i < n; i++) {
      final v = (d[i] * _master).clamp(-1.0, 1.0);
      bytes.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}

double _semi(double base, int s) => base * math.pow(2, s / 12).toDouble();

Uint8List _render(String name, int arg) {
  final b = _Buf(0.1);
  switch (name) {
    case 'clap':
      b.noise(0.16, freq: 1800 + arg * 400.0, q: 1.2, vol: 0.35, sweep: 0.4);
      b.tone(420 + arg * 80.0, 0.08, type: 'triangle', vol: 0.08);
      break;
    case 'hit':
      b.tone(160, 0.14, vol: 0.35, slide: 0.5);
      b.noise(0.08, freq: 3200, q: 2, vol: 0.18);
      break;
    case 'hurt':
      b.tone(300, 0.22, type: 'triangle', vol: 0.25, slide: 0.45);
      b.noise(0.12, freq: 700, vol: 0.2);
      break;
    case 'dodge':
      b.noise(0.22, freq: 900, q: 0.6, vol: 0.22, sweep: 2.5);
      break;
    case 'jump':
      b.tone(330, 0.16, type: 'triangle', vol: 0.12, slide: 1.8);
      break;
    case 'land':
      b.noise(0.1, freq: 300, q: 0.7, vol: 0.25, type: 'lowpass');
      break;
    case 'door':
      b.noise(1.1, freq: 180, q: 0.5, vol: 0.45, type: 'lowpass', sweep: 0.6);
      b.tone(70, 0.9, type: 'sawtooth', vol: 0.05, slide: 0.8);
      break;
    case 'chest':
      const s = [0, 4, 7, 12, 16];
      for (int i = 0; i < s.length; i++) {
        b.tone(_semi(660, s[i]), 0.3, vol: 0.1, delay: i * 0.06);
      }
      break;
    case 'pickup':
      const s = [0, 7];
      for (int i = 0; i < s.length; i++) {
        b.tone(_semi(880, s[i]), 0.15, vol: 0.1, delay: i * 0.05);
      }
      break;
    case 'charge':
      for (int i = 0; i < 5; i++) {
        b.tone(900 + i * 120.0, 0.03, type: 'square', vol: 0.04, delay: i * 0.07);
      }
      break;
    case 'skill':
      b.noise(0.4, freq: 600, q: 0.8, vol: 0.3, sweep: 3);
      b.tone(523, 0.3, type: 'triangle', vol: 0.1, slide: 1.5);
      break;
    case 'evolve':
      const s = [0, 4, 7, 11, 12, 16, 19, 24];
      for (int i = 0; i < s.length; i++) {
        b.tone(_semi(392, s[i]), 0.5, vol: 0.09, delay: i * 0.09);
      }
      break;
    case 'bell':
      const fs = [523.0, 659.0, 784.0, 440.0];
      final f = arg >= 0 && arg < fs.length ? fs[arg] : 523.0;
      b.tone(f, 1.2, vol: 0.18);
      b.tone(f * 2.01, 0.8, vol: 0.05);
      break;
    case 'click':
      b.tone(700, 0.05, type: 'square', vol: 0.05);
      break;
    case 'wrong':
      b.tone(220, 0.3, type: 'square', vol: 0.06, slide: 0.7);
      break;
    case 'solve':
      const s = [0, 4, 7, 12];
      for (int i = 0; i < s.length; i++) {
        b.tone(_semi(523, s[i]), 0.35, vol: 0.12, delay: i * 0.08);
      }
      break;
    case 'heal':
      const s = [0, 5, 9];
      for (int i = 0; i < s.length; i++) {
        b.tone(_semi(587, s[i]), 0.3, vol: 0.09, delay: i * 0.07);
      }
      break;
    case 'boss':
      b.tone(55, 0.8, type: 'sawtooth', vol: 0.12, slide: 0.7);
      b.noise(0.6, freq: 200, vol: 0.3, type: 'lowpass');
      break;
  }
  return b.wav();
}

class GameAudio {
  final Map<String, Uint8List> _cache = {};
  final List<AudioPlayer> _pool = [];
  int _next = 0;
  bool muted = false;
  final Map<String, int> _last = {};
  final Stopwatch _clock = Stopwatch()..start();
  bool _ok = true;

  GameAudio() {
    try {
      for (int i = 0; i < 8; i++) {
        final p = AudioPlayer();
        p.setReleaseMode(ReleaseMode.stop);
        _pool.add(p);
      }
    } catch (_) {
      _ok = false;
    }
  }

  Uint8List _get(String name, int arg) => _cache.putIfAbsent('$name:$arg', () => _render(name, arg));

  void play(String name, [int arg = 0]) {
    if (muted || !_ok || _pool.isEmpty) return;
    final now = _clock.elapsedMilliseconds;
    if (now - (_last[name] ?? -1000) < 40) return;
    _last[name] = now;
    try {
      final bytes = _get(name, arg);
      final p = _pool[_next];
      _next = (_next + 1) % _pool.length;
      p.stop().then((_) => p.play(BytesSource(bytes, mimeType: 'audio/wav'))).catchError((_) {});
    } catch (_) {
      // audio is optional
    }
  }

  void dispose() {
    for (final p in _pool) {
      p.dispose();
    }
  }
}
