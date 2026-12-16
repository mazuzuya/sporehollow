// Image loading and frame drawing. Every picture comes from
// assets/json/assets.json (paths remapped to assets/images/); slicing data
// comes from assets/json/sheets.json.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'data/families.dart';

/// Packed frame: [cx, cy, cw, ch, ax, ay].
typedef Frame = List<double>;

class Anim {
  final double fps;
  final bool loop;
  final List<Frame> frames;
  Anim(this.fps, this.loop, this.frames);
}

class PlayerAnim {
  final String key;
  final Anim anim;
  final double height;
  PlayerAnim(this.key, this.anim, this.height);
}

typedef ArtSurface = ({
  String ground,
  ui.Rect bounds,
  double opacity,
  bool oval,
});
typedef ArtProp = ({
  String sheet,
  String frame,
  double x,
  double y,
  double height,
});

class AreaArt {
  final ui.Size size;
  final String ground;
  final List<ArtSurface> surfaces;
  final List<ArtProp> props;

  AreaArt(Map<String, dynamic> data)
    : size = _readSize(data['size'] as List),
      ground = data['ground'] as String,
      surfaces = (data['surfaces'] as List).map((entry) {
        final [
          String ground,
          num x,
          num y,
          num w,
          num h,
          num alpha,
          String shape,
        ] = entry as List;
        return (
          ground: ground,
          bounds: ui.Rect.fromLTWH(
            x.toDouble(),
            y.toDouble(),
            w.toDouble(),
            h.toDouble(),
          ),
          opacity: alpha.toDouble(),
          oval: shape == 'oval',
        );
      }).toList(),
      props = (data['props'] as List).map((entry) {
        final [String source, num x, num y, num height] = entry as List;
        final parts = source.split('/');
        return (
          sheet: parts.length > 1 ? parts.first : 'REGIONAL_PROPS',
          frame: parts.last,
          x: x.toDouble(),
          y: y.toDouble(),
          height: height.toDouble(),
        );
      }).toList();

  static ui.Size _readSize(List data) => ui.Size(
    (data[0] as num).toDouble(),
    (data[1] as num).toDouble(),
  );
}

class Sprites {
  final Map<String, ui.Image> images = {};
  final Map<String, AreaArt> areas = {};
  final Map<String, Map<String, Frame>> _frames = {};
  final Map<String, Map<String, Anim>> _anims = {};
  final Map<String, double> _formRef = {};
  final Map<String, String> _paths = {};
  final Map<String, String> _framePaths = {};
  final Map<String, Set<String>> _sideAtlasMoves = {};
  final Map<String, Future<void>> _loading = {};
  final Set<String> _playerSheets = {};
  Set<String> _wanted = {};
  bool _disposed = false;

  Future<void> load() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('assets/json/assets.json'))
            as Map<String, dynamic>;
    final sheets =
        jsonDecode(await rootBundle.loadString('assets/json/sheets.json'))
            as Map<String, dynamic>;
    sheets.forEach(
      (key, value) => _readFrames(key, value as Map<String, dynamic>),
    );
    manifest.forEach((key, value) {
      final m = value as Map<String, dynamic>;
      if (m['kind'] != 'image') return;
      final src = m['src'] as String;
      _paths[key] = 'assets/images/${src.split('/').last}';
    });
    final art =
        jsonDecode(await rootBundle.loadString('assets/json/art.json'))
            as Map<String, dynamic>;
    art.forEach((key, value) {
      final item = value as Map<String, dynamic>;
      _paths[key] = 'assets/images/${item['image']}';
      if (item['frames'] case final String file) {
        _framePaths[key] = 'assets/json/frames/$file';
      }
      if (item['sideAtlasMoves'] case final List moves) {
        _sideAtlasMoves[key] = moves.cast<String>().toSet();
      }
    });
    final areaArt =
        jsonDecode(await rootBundle.loadString('assets/json/area_art.json'))
            as Map<String, dynamic>;
    areaArt.forEach(
      (key, value) => areas[key] = AreaArt(value as Map<String, dynamic>),
    );
    final animationKey = RegExp(r'_E[0-6]_(?!BASE$)');
    _playerSheets.addAll(_paths.keys.where(animationKey.hasMatch));
    final bootKeys = _paths.keys
        .where((key) => !_playerSheets.contains(key))
        .toList();
    for (var i = 0; i < bootKeys.length; i += 6) {
      await Future.wait(bootKeys.skip(i).take(6).map(_loadImage));
    }
  }

  void _readFrames(String key, Map<String, dynamic> data) {
    Frame toFrame(dynamic value) =>
        (value as List).map((n) => (n as num).toDouble()).toList();
    _frames[key] = (data['frames'] as Map<String, dynamic>? ?? {}).map(
      (name, value) => MapEntry(name, toFrame(value)),
    );
    final anims = data['anims'] as Map<String, dynamic>?;
    if (anims != null) {
      _anims[key] = anims.map((name, value) {
        final a = value as Map<String, dynamic>;
        return MapEntry(
          name,
          Anim(
            (a['fps'] as num).toDouble(),
            a['loop'] == true,
            (a['frames'] as List).map(toFrame).toList(),
          ),
        );
      });
    }
    if (data['height'] case final num height) _formRef[key] = height.toDouble();
  }

  Future<void> _loadImage(String key) async {
    if (_disposed) return;
    try {
      final frames = _framePaths[key];
      if (frames != null && !_frames.containsKey(key)) {
        _readFrames(
          key,
          jsonDecode(await rootBundle.loadString(frames))
              as Map<String, dynamic>,
        );
      }
      final data = await rootBundle.load(_paths[key]!);
      final codec = await ui.instantiateImageCodec(
        Uint8List.view(data.buffer, data.offsetInBytes, data.lengthInBytes),
        targetWidth: key.endsWith('_BASE') ? 320 : null,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        if (_disposed ||
            (_playerSheets.contains(key) && !_wanted.contains(key))) {
          frame.image.dispose();
        } else {
          images[key] = frame.image;
        }
      } finally {
        codec.dispose();
      }
    } catch (e) {
      // ignore: avoid_print
      print('[spore] image failed to load: $key ($e)');
    }
  }

  /// Keep the active and preview forms decoded so all other atlases stay on disk.
  Future<void> showForms({String? active, String? preview}) async {
    final wanted = <String>{};
    if (active != null) {
      wanted.addAll(_playerSheets.where((key) => key.startsWith('${active}_')));
    }
    if (preview != null) wanted.add('${preview}_ATLAS');
    _wanted = wanted;
    for (final key in _playerSheets.difference(wanted)) {
      images.remove(key)?.dispose();
    }
    await Future.wait(
      wanted
          .where((key) => _paths.containsKey(key) && !has(key))
          .map(
            (key) => _loading.putIfAbsent(
              key,
              () => _loadImage(key).whenComplete(() {
                _loading.remove(key);
              }),
            ),
          ),
    );
  }

  void dispose() {
    _disposed = true;
    for (final image in images.values) {
      image.dispose();
    }
    images.clear();
  }

  bool has(String key) => images.containsKey(key);
  ui.Image? ground(String name) => images['GROUND_${name.toUpperCase()}'];
  Frame? frame(String key, String name) => _frames[key]?[name];
  Anim? anim(String key, String name) => _anims[key]?[name];
  Anim? firstAnim(String key) {
    final a = _anims[key];
    if (a == null || a.isEmpty) return null;
    return a.values.first;
  }

  final ui.Paint _paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;

  ui.Paint _alphaPaint(double alpha) {
    _paint.color = ui.Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
    return _paint;
  }

  /// Draw a packed frame so its anchor lands on (x,y).
  void drawAnchored(
    ui.Canvas c,
    String key,
    Frame? f,
    double x,
    double y,
    double scale, {
    bool flip = false,
    double alpha = 1,
  }) {
    final img = images[key];
    if (img == null || f == null) return;
    final cx = f[0], cy = f[1], cw = f[2], ch = f[3], ax = f[4], ay = f[5];
    final dw = cw * scale;
    final dh = ch * scale;
    final offX = (ax - cx) * scale;
    final offY = (ay - cy) * scale;
    final src = ui.Rect.fromLTWH(cx, cy, cw, ch);
    final paint = _alphaPaint(alpha);
    if (flip) {
      c.save();
      c.translate(x, y);
      c.scale(-1, 1);
      c.drawImageRect(img, src, ui.Rect.fromLTWH(-offX, -offY, dw, dh), paint);
      c.restore();
    } else {
      c.drawImageRect(
        img,
        src,
        ui.Rect.fromLTWH(x - offX, y - offY, dw, dh),
        paint,
      );
    }
  }

  /// Draw an atlas cell scaled so its content is `heightPx` tall, base at (x,y).
  void drawProp(
    ui.Canvas c,
    String key,
    String name,
    double x,
    double y,
    double heightPx, {
    bool flip = false,
    double alpha = 1,
  }) {
    final f = frame(key, name);
    if (f == null) return;
    drawAnchored(c, key, f, x, y, heightPx / f[3], flip: flip, alpha: alpha);
  }

  /// Fit an atlas cell centred inside a box (icons on buttons/cards).
  void drawIcon(
    ui.Canvas c,
    String key,
    String name,
    ui.Rect box, {
    double alpha = 1,
    ui.ColorFilter? filter,
  }) {
    final img = images[key];
    final f = frame(key, name);
    if (img == null || f == null) return;
    final s = box.width / (f[2] > f[3] ? f[2] : f[3]);
    final dw = f[2] * s, dh = f[3] * s;
    final paint = ui.Paint()
      ..filterQuality = ui.FilterQuality.medium
      ..color = ui.Color.fromRGBO(0, 0, 0, alpha)
      ..colorFilter = filter;
    c.drawImageRect(
      img,
      ui.Rect.fromLTWH(f[0], f[1], f[2], f[3]),
      ui.Rect.fromLTWH(
        box.left + (box.width - dw) / 2,
        box.top + (box.height - dh) / 2,
        dw,
        dh,
      ),
      paint,
    );
  }

  /// Per-form reference height in sheet pixels: median content height of
  /// its idle or walk, so every move of one form draws at the same size.
  double formRefHeight(String fam, int rank) {
    final id = '${fam}_E$rank';
    final cached = _formRef[id];
    if (cached != null) return cached;
    double ref = 0;
    for (final m in const ['IDLE', 'WALK']) {
      final a = firstAnim('${id}_$m');
      if (a != null && a.frames.isNotEmpty) {
        final hs = a.frames.map((f) => f[3]).toList()..sort();
        ref = hs[hs.length ~/ 2];
        break;
      }
    }
    _formRef[id] = ref;
    return ref;
  }

  double referenceHeight(String key, double fallback) =>
      _formRef[key] ?? fallback;

  PlayerAnim? playerAnim(
    String fam,
    int rank,
    String move, {
    String direction = 'side',
    bool useOriginal = true,
  }) {
    final id = '${fam}_E$rank';
    final key = '${id}_ATLAS';
    final a = has(key) ? anim(key, '${direction}_${move.toLowerCase()}') : null;
    final preferAtlas = a != null && (_sideAtlasMoves[key]?.contains(move) ?? false);
    final original = '${id}_$move';
    if (useOriginal && !preferAtlas && direction == 'side' && has(original)) {
      final originalAnimation = firstAnim(original);
      if (originalAnimation != null && originalAnimation.frames.isNotEmpty) {
        final ref = formRefHeight(fam, rank);
        return PlayerAnim(original, originalAnimation, ref > 0 ? ref : originalAnimation.frames.first[3]);
      }
    }
    if (a == null || a.frames.isEmpty) return null;
    return PlayerAnim(key, a, referenceHeight(key, a.frames.first[3]));
  }

  int sheetCount() {
    int n = 0;
    for (final f in kFamilies) {
      for (int r = 0; r < f.forms.length; r++) {
        for (final m in kMoves) {
          if (_paths.containsKey('${f.key}_E${r}_ATLAS') ||
              _frames.containsKey('${f.key}_E${r}_$m')) {
            n++;
          }
        }
      }
    }
    return n;
  }
}
