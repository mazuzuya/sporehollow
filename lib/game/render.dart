// Canvas renderer: ground, ledges, telegraphs, depth-sorted sprites by foot
// position, effects and floating numbers. Reads state, never writes it.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'data/families.dart';
import 'game.dart';
import 'sprites.dart';
import 'state.dart';
import 'world.dart';

const Map<String, String> _moveForAct = {'attack': 'ATTACK', 'dodge': 'DODGE', 'skill': 'SKILL', 'heal': 'IDLE'};
const double _playerScale = 1.3;
const Map<String, double> _heights = {
  'npc': 1.55, 'kuncup': 1.45, 'lantern': 1.35, 'bench': 0.95, 'chest': 0.8, 'totem': 1.7, 'hook': 0.95, 'ring': 0.8,
  'lever': 1.0, 'bell': 1.15, 'stone': 1.05, 'core': 0.75, 'pod': 0.95, 'sprayer': 1.05, 'serbuk': 0.45,
};

Color _rgba(int r, int g, int b, double a) => Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));

class _Item {
  final double y;
  final Obj? o;
  final Obj? door;
  final Obj? gate;
  final Enemy? e;
  final Boss? boss;
  final ArtProp? art;
  final bool player;
  _Item(this.y, {this.o, this.door, this.gate, this.e, this.boss, this.art, this.player = false});
}

class GamePainter extends CustomPainter {
  final Game game;
  GamePainter(this.game) : super(repaint: game);

  GameState get state => game.state;
  Sprites get sprites => game.sprites;

  late Canvas ctx;
  double W = 0, H = 0;

  double _tileSize() => math.max(44, math.min(110, math.min(W, H) / 6.2));

  @override
  void paint(Canvas canvas, Size size) {
    ctx = canvas;
    W = size.width;
    H = size.height;
    final st = state;
    if (st.world == null || st.screen == 'title' || st.screen == 'select') {
      ctx.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF26321A));
      return;
    }
    final w = st.w;
    final p = st.player;
    final T = _tileSize();
    final viewW = W / T;
    final viewH = H / T;
    double cx = p.x;
    double cy = p.y - 0.6 - (p.layer != 0 ? 0.55 : 0);
    final bossA = w.boss;
    if (bossA != null && bossA.active) cy = cy * 0.6 + (bossA.y - 1.6) * 0.4;
    cx = viewW >= w.w + 1 ? w.w / 2 : math.max(viewW / 2 - 0.5, math.min(w.w + 0.5 - viewW / 2, cx));
    cy = viewH >= w.h + 2 ? w.h / 2 : math.max(viewH / 2 - 1.2, math.min(w.h + 0.9 - viewH / 2, cy));
    final shake = st.fxShake > 0 ? st.fxShake * 6 : 0.0;
    double sx(double x) => (x - cx) * T + W / 2 + (shake != 0 ? math.sin(st.time * 90) * shake : 0);
    double sy(double y) => (y - cy) * T + H / 2 + (shake != 0 ? math.cos(st.time * 77) * shake : 0);
    const lh = 0.55;

    // Outside the area: deep forest.
    ctx.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF26321A));
    // Ground.
    final areaArt = sprites.areas[st.area];
    final gimg = sprites.ground(areaArt?.ground ?? w.ground) ?? sprites.ground('moss');
    final gx = sx(0);
    final gy = sy(0);
    final groundRect = Rect.fromLTWH(gx, gy, w.w * T, (w.h + 1) * T);
    Paint? groundPaint;
    if (gimg != null) {
      final s = (T * 5) / gimg.width;
      groundPaint = Paint()
        ..shader = ImageShader(gimg, TileMode.repeated, TileMode.repeated, _mat(s, gx, gy))
        ..filterQuality = FilterQuality.medium;
    } else {
      groundPaint = Paint()..color = const Color(0xFF6F7A35);
    }
    ctx.drawRect(groundRect, groundPaint);
    for (final surface in areaArt?.surfaces ?? const <ArtSurface>[]) {
      final texture = sprites.ground(surface.ground);
      if (texture == null) continue;
      final bounds = surface.bounds;
      final rect = Rect.fromLTWH(sx(bounds.left), sy(bounds.top), bounds.width * T, bounds.height * T);
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: surface.opacity)
        ..shader = ImageShader(texture, TileMode.repeated, TileMode.repeated,
            _mat((5 * T) / texture.width, gx, gy))
        ..filterQuality = FilterQuality.medium;
      if (surface.oval) {
        ctx.drawOval(rect, paint);
      } else {
        ctx.drawRect(rect, paint);
      }
    }
    // Soft vignette on the area edges.
    final vc = Offset(sx(w.w / 2), sy(w.h / 2));
    final r0 = math.min(w.w, w.h) * T * 0.35;
    final r1 = math.max(w.w, w.h) * T * 0.75;
    ctx.drawRect(
        groundRect,
        Paint()
          ..shader = ui.Gradient.radial(vc, r1, [_rgba(30, 40, 15, 0), _rgba(30, 40, 15, 0), _rgba(30, 40, 15, 0.45)],
              [0, r0 / r1, 1]));

    // Exit gaps glow on side/bottom doors.
    for (final d in w.doors) {
      if (d.side == 'top') continue;
      _glow(sx(d.x), sy(d.y), T * 1.6, _rgba(255, 236, 170, 0.35));
    }

    // Flat ground objects: plates, jump marks, sockets.
    for (final o in w.objects) {
      final lift = o.onLedge != null ? lh * T : 0.0;
      if (o.t == 'plate') sprites.drawProp(ctx, 'OBJECTS_A', 'plate', sx(o.x), sy(o.y) + T * 0.2, T * 0.55);
      if (o.t == 'jump') {
        final a = 0.65 + math.sin(st.time * 4) * 0.25;
        sprites.drawProp(ctx, 'OBJECTS_B', 'jump_mark', sx(o.x), sy(o.y) + T * 0.25 - lift, T * 0.7, alpha: a);
      }
      if (o.t == 'socket') {
        _glow(sx(o.x), sy(o.y), T * 0.9, _rgba(170, 240, 255, 0.5));
        sprites.drawProp(ctx, 'OBJECTS_B', 'jump_mark', sx(o.x), sy(o.y) + T * 0.25, T * 0.6, alpha: 0.8);
      }
    }

    // Boss telegraphs on the ground.
    if (bossA != null && bossA.active) _drawHazards(bossA, sx, sy, T);
    // Kumbang charge telegraph lines.
    for (final e in w.enemies) {
      if (e.st == 'windup') {
        ctx.drawLine(
            Offset(sx(e.x), sy(e.y)),
            Offset(sx(e.x + e.ax * 3.8), sy(e.y + e.ay * 3.8)),
            Paint()
              ..color = _rgba(230, 80, 50, 0.22 + 0.14 * math.sin(st.time * 20))
              ..strokeWidth = T * 0.3
              ..strokeCap = StrokeCap.round);
      }
    }

    // Ledges: top face + stone front face.
    for (final l in w.ledges) {
      final x = sx(l.x);
      final y = sy(l.y) - lh * T;
      ctx.drawRect(Rect.fromLTWH(x + T * 0.15, sy(l.y + l.h) - T * 0.05, l.w * T, T * 0.3),
          Paint()..color = _rgba(20, 25, 10, 0.35));
      final simg = sprites.images['GROUND_STONE'];
      final front = Rect.fromLTWH(x, sy(l.y + l.h) - lh * T, l.w * T, lh * T);
      if (simg != null) {
        final s = (T * 3) / simg.width;
        ctx.drawRect(
            front,
            Paint()
              ..shader = ImageShader(simg, TileMode.repeated, TileMode.repeated, _mat(s, x, y))
              ..filterQuality = FilterQuality.medium);
      } else {
        ctx.drawRect(front, groundPaint);
      }
      ctx.drawRect(front, Paint()..color = _rgba(40, 30, 15, 0.35));
      final topRect = Rect.fromLTWH(x, y, l.w * T, l.h * T);
      ctx.drawRect(topRect, groundPaint);
      ctx.drawRect(topRect, Paint()..color = _rgba(255, 250, 210, 0.14));
      ctx.drawRect(
          Rect.fromLTWH(x + 3, y + 3, l.w * T - 6, l.h * T - 6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = _rgba(70, 90, 30, 0.35));
    }

    // Depth-sorted drawables.
    final list = <_Item>[];
    for (final art in areaArt?.props ?? const <ArtProp>[]) {
      list.add(_Item(art.y, art: art));
    }
    for (final o in w.objects) {
      if (o.t == 'plate' || o.t == 'jump' || o.t == 'socket' || o.hidden) continue;
      list.add(_Item(o.y + (o.onLedge != null ? 0.01 : 0), o: o));
    }
    for (final d in w.doors) {
      if (d.side == 'top') list.add(_Item(d.y + 0.2, door: d));
    }
    for (final d in w.doors) {
      if (d.side != 'top' && !isDoorUsable(st, d)) list.add(_Item(d.y, gate: d));
    }
    for (final e in w.enemies) {
      list.add(_Item(e.y, e: e));
    }
    if (bossA != null && (bossA.active || bossA.st == 'dead')) list.add(_Item(bossA.y, boss: bossA));
    final pl = p.layer == 1 ? w.ledges.where((l) => l.id == p.ledge).firstOrNull : null;
    list.add(_Item(pl != null ? pl.y + pl.h + 0.02 : p.y, player: true));
    // Stable sort like Array.prototype.sort.
    final indexed = list.asMap().entries.toList()
      ..sort((a, b) {
        final c = a.value.y.compareTo(b.value.y);
        return c != 0 ? c : a.key.compareTo(b.key);
      });

    for (final ent in indexed) {
      final it = ent.value;
      if (it.player) {
        _drawPlayer(sx, sy, T, pl != null ? lh * T : 0);
      } else if (it.o != null) {
        _drawObject(it.o!, sx, sy, T, lh);
      } else if (it.art case final ArtProp art) {
        final animation = sprites.anim(art.sheet, art.frame);
        if (animation == null) {
          sprites.drawProp(ctx, art.sheet, art.frame, sx(art.x), sy(art.y), T * art.height);
        } else {
          final index = (st.time * animation.fps).floor() % animation.frames.length;
          sprites.drawAnchored(ctx, art.sheet, animation.frames[index], sx(art.x), sy(art.y),
              T * art.height / animation.frames.first[3]);
        }
      } else if (it.door != null) {
        _drawDoor(it.door!, sx, sy, T);
      } else if (it.gate != null) {
        sprites.drawProp(ctx, 'WORLD_PROPS', 'root_wall', sx(it.gate!.x), sy(it.gate!.y) + T * 0.4, T * 1.3);
      } else if (it.e != null) {
        _drawEnemy(it.e!, sx, sy, T);
      } else if (it.boss != null) {
        _drawBoss(it.boss!, sx, sy, T);
      }
    }

    // Shots.
    for (final s in w.shots) {
      _glow(sx(s.x), sy(s.y) - T * 0.4, T * 0.6, _rgba(255, 140, 40, 0.9), additive: true);
      _glow(sx(s.x), sy(s.y) - T * 0.4, T * 0.25, _rgba(255, 240, 180, 1), additive: true);
    }
    // Effects.
    for (final f in w.fx) {
      _drawFx(f, sx, sy, T);
    }

    // Off-screen pointer to a glowing root lever during the boss fight.
    for (final o in w.objects) {
      if (o.glow == 0) continue;
      final ox = sx(o.x);
      final oy = sy(o.y) - T * 0.5;
      if (ox > 20 && ox < W - 20 && oy > 20 && oy < H - 20) continue;
      final ax = math.max(34.0, math.min(W - 34, ox));
      final ay = math.max(H * 0.22, math.min(H * 0.7, oy));
      final ang = math.atan2(oy - ay, ox - ax);
      ctx.save();
      ctx.translate(ax, ay);
      _glow(0, 0, T * 0.7, _rgba(140, 255, 150, 0.5 + 0.3 * math.sin(st.time * 8)));
      sprites.drawProp(ctx, 'OBJECTS_A', 'lever_on', 0, T * 0.3, T * 0.6);
      ctx.rotate(ang);
      final path = Path()
        ..moveTo(T * 0.62, 0)
        ..lineTo(T * 0.36, -T * 0.16)
        ..lineTo(T * 0.36, T * 0.16)
        ..close();
      ctx.drawPath(path, Paint()..color = _rgba(240, 255, 220, 0.95));
      ctx.restore();
    }

    // Interaction highlight.
    final tg = st.target;
    if (tg != null && st.screen == null) {
      final ty = sy(tg.y) - (tg.onLedge != null ? lh * T : 0);
      ctx.drawOval(
          Rect.fromCenter(center: Offset(sx(tg.x), ty + T * 0.1), width: T * 1.3, height: T * 0.56),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = _rgba(255, 240, 170, 0.5 + 0.3 * math.sin(st.time * 5)));
    }

    // Floating numbers.
    final fontSize = (T * 0.38).roundToDouble();
    for (final f in w.floaters) {
      final a = math.max(0.0, 1 - f.t / 0.9);
      final base = GoogleFonts.fraunces(fontWeight: FontWeight.w700, fontSize: fontSize);
      final stroke = TextPainter(
        text: TextSpan(
            text: f.text,
            style: base.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4
                  ..strokeJoin = StrokeJoin.round
                  ..color = _rgba(50, 30, 15, 0.85 * a))),
        textDirection: TextDirection.ltr,
      )..layout();
      final fill = TextPainter(
        text: TextSpan(text: f.text, style: base.copyWith(color: Color(f.color).withValues(alpha: a))),
        textDirection: TextDirection.ltr,
      )..layout();
      // Canvas text is drawn on the alphabetic baseline at (x,y).
      final baseline = fill.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final o = Offset(sx(f.x) - fill.width / 2, sy(f.y) - baseline);
      stroke.paint(ctx, o);
      fill.paint(ctx, o);
    }

    // Transition fade / hurt tint.
    if (st.fade > 0) {
      ctx.drawRect(Offset.zero & size, Paint()..color = _rgba(20, 24, 12, math.min(1, st.fade)));
    }
    if (p.hurtT > 0) {
      ctx.drawRect(Offset.zero & size, Paint()..color = _rgba(200, 40, 30, p.hurtT * 0.4));
    }
  }

  Float64List _mat(double s, double tx, double ty) =>
      Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1]);

  void _glow(double x, double y, double r, Color color, {bool additive = false}) {
    if (r <= 0) return;
    final paint = Paint()
      ..shader = ui.Gradient.radial(Offset(x, y), r, [color, color.withValues(alpha: 0)]);
    if (additive) paint.blendMode = BlendMode.plus;
    ctx.drawRect(Rect.fromLTWH(x - r, y - r, r * 2, r * 2), paint);
  }

  void _shadow(double x, double y, double rx, [double a = 0.32]) {
    if (rx <= 0) return;
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(1, 0.38);
    ctx.drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, rx, [_rgba(30, 25, 10, a), _rgba(30, 25, 10, 0)]));
    ctx.restore();
  }

  void _drawObject(Obj o, double Function(double) sx, double Function(double) sy, double T, double lh) {
    final st = state;
    final x = sx(o.x);
    final y = sy(o.y) - (o.onLedge != null ? lh * T : 0);
    final bob = math.sin(st.time * 2.4 + o.x) * T * 0.06;
    final p = st.player;
    switch (o.t) {
      case 'prop':
        final h = T * (o.s ?? 1);
        double alpha = 1;
        if (o.front && (p.x - o.x).abs() < 1.4 && p.y > o.y - 2.2) alpha = 0.45;
        if (!o.border) _shadow(x, y, h * 0.4, 0.25);
        final frame = o.f!;
        final sheet = sprites.frame('REGIONAL_PROPS', frame) != null ? 'REGIONAL_PROPS' : 'WORLD_PROPS';
        sprites.drawProp(ctx, sheet, frame, x, y, h, flip: o.flip, alpha: alpha);
        break;
      case 'npc':
        _shadow(x, y, T * 0.5);
        final npc = o.who!;
        final idle = sprites.anim('NPC_IDLE', npc);
        final height = T * _heights['npc']!;
        if (idle != null && sprites.has('NPC_IDLE')) {
          final i = (st.time * idle.fps).floor() % idle.frames.length;
          sprites.drawAnchored(ctx, 'NPC_IDLE', idle.frames[i], x, y, height / idle.frames.first[3]);
        } else {
          sprites.drawProp(ctx, 'NPCS', npc, x, y, height);
        }
        break;
      case 'chest':
        _shadow(x, y, T * 0.5);
        sprites.drawProp(ctx, 'OBJECTS_A', o.open ? 'chest_open' : 'chest_closed', x, y,
            T * _heights['chest']! * (o.open ? 1.15 : 1));
        break;
      case 'kuncup':
        _glow(x, y - T * 0.8, T * 1.1, _rgba(255, 170, 230, 0.25));
        _shadow(x, y, T * 0.5);
        sprites.drawProp(ctx, 'OBJECTS_A', 'kuncup', x, y, T * _heights['kuncup']! * (1 + math.sin(st.time * 1.6) * 0.02));
        break;
      case 'lantern':
        _glow(x, y - T * 1.0, T * 1.4,
            st.pr.checkpoint.area == st.area ? _rgba(255, 220, 120, 0.45) : _rgba(255, 220, 120, 0.2));
        _shadow(x, y, T * 0.35);
        sprites.drawProp(ctx, 'OBJECTS_A', 'lantern', x, y, T * _heights['lantern']!);
        break;
      case 'bench':
        _shadow(x, y, T * 0.7);
        sprites.drawProp(ctx, 'OBJECTS_A', 'bench', x, y, T * _heights['bench']!);
        break;
      case 'totem':
        if (!o.done) _glow(x, y - T, T, _rgba(255, 240, 160, 0.3));
        _shadow(x, y, T * 0.35);
        sprites.drawProp(ctx, 'OBJECTS_B', 'totem', x, y, T * _heights['totem']!);
        break;
      case 'hook':
        _shadow(x, y, T * 0.4);
        sprites.drawProp(ctx, 'OBJECTS_B', o.on ? 'hook_on' : 'hook_off', x, y, T * _heights['hook']!);
        break;
      case 'ring':
        _shadow(x, y, T * 0.45);
        const names = ['ring_leaf', 'ring_drop', 'ring_ember'];
        if (o.ok) _glow(x, y - T * 0.4, T * 0.8, _rgba(150, 255, 140, 0.55));
        sprites.drawProp(ctx, 'OBJECTS_B', names[o.v], x, y - o.spin * T * 0.15, T * _heights['ring']!);
        break;
      case 'mural':
        _shadow(x, y, T * 1.1, 0.25);
        sprites.drawProp(ctx, 'OBJECTS_A', 'plate', x, y, T * 0.95);
        final n = o.icons.length;
        for (int i = 0; i < n; i++) {
          final ix = x + (i - (n - 1) / 2) * T * 0.62;
          sprites.drawProp(ctx, 'OBJECTS_B', o.icons[i], ix, y - T * 0.32, T * 0.5);
        }
        break;
      case 'lever':
        if (o.glow != 0) _glow(x, y - T * 0.5, T * (1.1 + math.sin(st.time * 8) * 0.15), _rgba(140, 255, 150, 0.6));
        _shadow(x, y, T * 0.4);
        sprites.drawProp(ctx, 'OBJECTS_A', o.pulled ? 'lever_on' : 'lever_off', x, y, T * _heights['lever']!);
        break;
      case 'bell':
        if (o.ringT > 0) _glow(x, y - T * 0.7, T * 1.2, _rgba(255, 230, 140, 0.5));
        _shadow(x, y, T * 0.45);
        final sway = o.ringT > 0 ? math.sin(o.ringT * 30) * 0.12 : 0.0;
        ctx.save();
        ctx.translate(x, y);
        ctx.rotate(sway);
        sprites.drawProp(ctx, 'OBJECTS_B', 'bell_${o.id}', 0, 0, T * _heights['bell']!);
        ctx.restore();
        break;
      case 'stone':
        _shadow(x, y, T * 0.6, 0.4);
        sprites.drawProp(ctx, 'OBJECTS_A', 'push_stone', x, y + T * 0.1, T * _heights['stone']!);
        break;
      case 'core':
        _glow(x, y - T * 0.9 + bob, T * 1.3, _rgba(170, 255, 140, 0.55));
        _shadow(x, y, T * 0.35);
        sprites.drawProp(ctx, 'OBJECTS_B', 'inti_lumut', x, y - T * 0.5 + bob, T * _heights['core']!);
        break;
      case 'pod':
        if (o.broken) break;
        _shadow(x, y, T * 0.45);
        sprites.drawProp(ctx, 'OBJECTS_A', 'spore_pod', x, y, T * _heights['pod']! * (1 + o.shake * 0.1));
        break;
      case 'sprayer':
        final warn = o.timer < 0.9 && o.timer > 0;
        if (warn) {
          ctx.drawOval(Rect.fromCenter(center: Offset(x, y), width: T * 3, height: T * 1.3),
              Paint()..color = _rgba(200, 120, 230, 0.25 + 0.2 * math.sin(st.time * 18)));
        }
        if (o.burst > 0) _glow(x, y - T * 0.3, T * 1.6, _rgba(220, 170, 255, o.burst));
        _shadow(x, y, T * 0.45);
        sprites.drawProp(ctx, 'OBJECTS_A', 'spore_pod', x, y, T * _heights['sprayer']! * (warn ? 1.08 : 1), flip: true);
        break;
      case 'marker':
        if (o.done) break;
        _glow(x, y - T * 0.2, T * 0.7, _rgba(255, 220, 120, 0.5));
        sprites.drawProp(ctx, 'OBJECTS_B', 'serbuk', x, y + bob * 0.5, T * _heights['serbuk']!);
        break;
      case 'serbuk':
        if (o.taken) break;
        _glow(x, y - T * 0.2, T * 0.7, _rgba(255, 220, 120, 0.5));
        sprites.drawProp(ctx, 'OBJECTS_B', 'serbuk', x, y + bob * 0.5, T * 0.55);
        break;
      case 'blocker':
        if (o.open) break;
        final n = math.max(1, (o.w / 1.2).round());
        for (int i = 0; i < n; i++) {
          final bx = x + (i - ((o.w / 1.2).round() - 1) / 2) * T * 1.1;
          sprites.drawProp(ctx, 'WORLD_PROPS', 'root_wall', bx, y + T * 0.35, T * 1.25, flip: i % 2 == 1);
        }
        break;
      default:
    }
  }

  void _drawDoor(Obj d, double Function(double) sx, double Function(double) sy, double T) {
    final open = isDoorUsable(state, d);
    final h = T * (d.big ? 3.1 : 2.5);
    final x = sx(d.x);
    final y = sy(d.y) + T * 0.4;
    if (open) _glow(x, y - h * 0.4, h * 0.6, _rgba(255, 220, 140, 0.35));
    sprites.drawProp(ctx, 'OBJECTS_A', open ? 'door_open' : 'door_closed', x, y, h);
    if (d.id == 'D04' && !open) {
      final rings = state.w.objects.where((o) => o.t == 'ring').toList();
      const names = ['ring_leaf', 'ring_drop', 'ring_ember'];
      for (int i = 0; i < rings.length; i++) {
        final r = rings[i];
        if (!r.ok) continue;
        sprites.drawProp(ctx, 'OBJECTS_B', names[r.v], x, y - h * (0.78 - i * 0.2), h * 0.15);
      }
    }
  }

  void _drawPlayer(double Function(double) sx, double Function(double) sy, double T, double lift) {
    final st = state;
    final p = st.player;
    final fam = familyById(st.pr.family);
    final rank = st.pr.form;
    final formH = fam.forms[rank].h * _playerScale;
    final x = sx(p.x);
    final ground = sy(p.y) - lift;
    final y = ground - p.z * T;
    _shadow(x, ground, T * (0.35 + formH * 0.18) * (1 - p.z * 0.25), 0.38);
    double alpha = 1;
    if (p.dead) alpha = math.max(0, 1 - p.deadT);
    final blink = p.iframes > 0 && p.hurtT <= 0 && p.act != 'dodge' && (st.time * 20).floor() % 2 == 0;
    if (blink) alpha = 0.5;

    String move = _moveForAct[p.act] ?? (p.moving ? 'WALK' : 'IDLE');
    if (p.act == 'jump') move = p.vz > 0 ? 'JUMP' : 'FALL';
    if (p.hurtT > 0) move = 'HURT';
    if (p.evolveT > 0 && p.act == 'idle' && p.hurtT == 0) move = 'EVOLVE';
    final direction = p.dy.abs() <= p.dx.abs() * 1.12 ? 'side' : (p.dy < 0 ? 'back' : 'front');
    final pa = sprites.playerAnim(fam.key, rank, move, direction: direction);
    final flip = direction == 'side' && p.face < 0;
    if (pa != null) {
      final a = pa.anim;
      final scale = (formH * T) / pa.height;
      final n = a.frames.length;
      int i;
      if (move == 'HURT') {
        i = ((1 - p.hurtT / 0.3) * n).floor();
      } else if (move == 'EVOLVE') {
        i = ((1 - p.evolveT / 0.75) * n).floor();
      } else if (p.act == 'attack') {
        i = ((p.actT / 0.3) * n).floor();
      } else if (p.act == 'dodge') {
        i = ((p.actT / 0.26) * n).floor();
      } else if (p.act == 'skill') {
        i = ((p.actT / (p.actDur == 0 ? 0.5 : p.actDur)) * n).floor();
      } else if (p.act == 'jump') {
        final k = math.min(1.0, p.actT / p.jumpDur);
        i = p.vz > 0 ? (k * 2 * n).floor() : ((k - 0.5) * 2 * n).floor();
      } else {
        i = (p.animT * a.fps).floor();
      }
      final oneShot = const ['attack', 'dodge', 'skill', 'jump'].contains(p.act);
      i = a.loop && !oneShot ? i % n : i.clamp(0, n - 1);
      sprites.drawAnchored(ctx, pa.key, a.frames[i], x, y, scale, flip: flip, alpha: alpha);
    } else {
      _drawPortrait(fam, rank, formH, x, y, T, flip, move, alpha);
    }
    if (p.hurtT > 0) {
      _glow(x, y - formH * T * 0.5, formH * T * 0.6, _rgba(255, 80, 60, p.hurtT), additive: true);
    }
    if (p.act == 'heal') _glow(x, y - formH * T * 0.5, formH * T * 0.7, _rgba(130, 210, 255, 0.35));
  }

  void _drawPortrait(Family fam, int rank, double formH, double x, double y, double T, bool flip, String move, double alpha) {
    final img = sprites.images['${fam.key}_E${rank}_BASE'];
    if (img == null) return;
    final p = state.player;
    final h = formH * T;
    final s = h / img.height;
    double sxs = 1, sys = 1, rot = 0, dx = 0;
    final t = p.animT;
    if (move == 'IDLE') sys = 1 + math.sin(t * 3) * 0.025;
    if (move == 'WALK') {
      sys = 1 + math.sin(t * 11).abs() * 0.06;
      rot = math.sin(t * 11) * 0.07;
    }
    if (move == 'ATTACK') {
      final k = p.actT / 0.3;
      sxs = 1 + math.sin(k * math.pi) * 0.15;
      sys = 1 - math.sin(k * math.pi) * 0.12;
      dx = math.sin(k * math.pi) * T * 0.25;
    }
    if (move == 'DODGE') {
      rot = 0.35;
      sys = 0.85;
    }
    if (move == 'JUMP') {
      sys = 1.12;
      sxs = 0.9;
    }
    if (move == 'FALL') {
      sys = 0.95;
      sxs = 1.05;
    }
    if (move == 'SKILL') {
      sys = 1 + math.sin((p.actT / 0.5) * math.pi) * 0.18;
      _glow(x, y - h * 0.5, h * 0.8, _rgba(255, 240, 180, 0.45));
    }
    ctx.save();
    ctx.translate(x + (flip ? -dx : dx), y);
    ctx.scale(flip ? -sxs : sxs, sys);
    ctx.rotate(rot);
    ctx.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH((-img.width * s) / 2, -img.height * s, img.width * s, img.height * s),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, alpha));
    ctx.restore();
  }

  void _drawEnemy(Enemy e, double Function(double) sx, double Function(double) sy, double T) {
    final x = sx(e.x);
    final y = sy(e.y);
    var key = 'ENEMY_${e.kind.toUpperCase()}';
    final h = switch (e.kind) {'kumbang' => 0.95, 'kutu' => 0.75, 'golem' => 1.8, _ => 1.15};
    final name = switch (e.st) {
      'bashwind' || 'bash' => 'bash',
      'walk' when e.flash > 0 => 'hurt',
      'walk' when e.kind == 'siput' => 'crawl',
      _ => e.st,
    };
    final extra = '${key}_EXTRA';
    final fallback = sprites.firstAnim(key);
    if (sprites.anim(extra, name) != null) key = extra;
    final a = sprites.anim(key, name) ?? fallback;
    if (a == null) return;
    int i = (e.animT * a.fps).floor();
    if (e.st == 'bashwind') i = ((1 - e.t / 0.6) * 2).floor();
    if (e.st == 'bash') i = 2 + ((1 - e.t / 0.3) * 3).floor();
    if (name == 'spawn') i = ((1 - e.t / 0.6) * a.frames.length).floor();
    if (name == 'dead') i = ((1 - e.t / 0.5) * a.frames.length).floor();
    if (name == 'hurt') i = ((1 - e.flash / 0.15) * a.frames.length).floor();
    final n = a.frames.length;
    i = a.loop ? i % n : i.clamp(0, n - 1);
    final f = a.frames[i];
    final scale = (h * T) / sprites.referenceHeight(key, 420);
    _shadow(x, y, T * 0.55, 0.35);
    double alpha = 1;
    if (e.st == 'spawn') alpha = 1 - e.t / 0.6;
    if (e.st == 'dead') alpha = math.max(0, e.t / 0.5);
    sprites.drawAnchored(ctx, key, f, x, y, scale, flip: e.face < 0, alpha: alpha);
    if (e.flash > 0) _glow(x, y - T * 0.45, T * 0.7, _rgba(255, 255, 220, e.flash * 4), additive: true);
    if (e.bind > 0) {
      ctx.drawOval(
          Rect.fromCenter(center: Offset(x, y - T * 0.1), width: T * 1.2, height: T * 0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = _rgba(150, 220, 90, 0.85));
    }
    if (e.hp < e.maxHp && e.hp > 0) {
      final bw = T * 0.9;
      ctx.drawRect(Rect.fromLTWH(x - bw / 2, y - h * T - T * 0.25, bw, 5), Paint()..color = _rgba(40, 25, 10, 0.7));
      ctx.drawRect(Rect.fromLTWH(x - bw / 2, y - h * T - T * 0.25, (bw * e.hp) / e.maxHp, 5),
          Paint()..color = const Color(0xFFE46A4A));
    }
  }

  void _drawBoss(Boss b, double Function(double) sx, double Function(double) sy, double T) {
    final x = sx(b.x);
    final y = sy(b.y);
    var key = 'BOSS_${b.def.id.toUpperCase()}';
    final name = b.st == 'idle' && b.flash > 0 ? 'hurt' : b.st;
    final fallback = sprites.anim(key, 'idle');
    final extra = '${key}_EXTRA';
    if (sprites.anim(extra, name) != null) key = extra;
    final a = sprites.anim(key, name) ?? fallback;
    if (a == null) return;
    int i = (b.animT * a.fps).floor();
    if (b.st == 'sweep') i = ((1 - b.t / 0.9) * a.frames.length).floor();
    if (name == 'dead') i = ((1 - b.t / 1.6) * a.frames.length).floor();
    final n = a.frames.length;
    i = a.loop ? i % n : i.clamp(0, n - 1);
    _shadow(x, y, T * 1.6, 0.4);
    final alpha = b.st == 'dead' ? math.max(0.0, b.t / 1.6) : 1.0;
    sprites.drawAnchored(ctx, key, a.frames[i], x, y, (3.8 * T) / sprites.referenceHeight(key, 480), alpha: alpha);
    if (b.open) {
      _glow(x, y - T * 1.6, T * (1.1 + math.sin(state.time * 8) * 0.15), _rgba(160, 255, 130, 0.55), additive: true);
    }
    if (b.flash > 0) _glow(x, y - T * 1.6, T * 1.4, _rgba(255, 255, 220, b.flash * 3), additive: true);
  }

  void _drawHazards(Boss b, double Function(double) sx, double Function(double) sy, double T) {
    for (final h in b.hazards) {
      final k = h.struck ? math.max(0.0, h.fade / 0.3) : 1.0;
      final pulse = h.struck ? 0.6 * k : 0.22 + 0.18 * math.sin(h.t * 25);
      final fill = Paint()..color = h.struck ? _rgba(255, 220, 150, pulse) : _rgba(210, 60, 40, pulse);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _rgba(240, 90, 60, 0.85);
      final path = Path();
      if (h.kind == 'circle') {
        path.addOval(Rect.fromCenter(center: Offset(sx(h.x!), sy(h.y!)), width: h.r * T * 2, height: h.r * T * 1.6));
      } else if (h.kind == 'line') {
        path.addRect(Rect.fromLTWH(sx(h.x0), sy(h.y! - h.hw), (h.x1 - h.x0) * T, h.hw * 2 * T));
      } else if (h.kind == 'sweep') {
        final c = Offset(sx(b.x), sy(b.y));
        path.moveTo(c.dx, c.dy);
        path.arcTo(Rect.fromCenter(center: c, width: h.r * T * 2, height: h.r * T * 0.83 * 2), -0.1, math.pi + 0.2, false);
        path.close();
      }
      ctx.drawPath(path, fill);
      if (!h.struck) ctx.drawPath(path, stroke);
    }
  }

  void _drawFx(Fx f, double Function(double) sx, double Function(double) sy, double T) {
    final t = f.t - f.delay;
    if (t < 0) return;
    if (f.name == 'ring') {
      final k = t / 0.5;
      final grow = 0.3 + 0.7 * k;
      ctx.drawOval(
          Rect.fromCenter(center: Offset(sx(f.x), sy(f.y)), width: f.r * T * grow * 2, height: f.r * T * 0.8 * grow * 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = T * 0.25 * (1 - k) + 2
            ..color = Color(f.color).withValues(alpha: (1 - k).clamp(0.0, 1.0)));
      return;
    }
    final key = sprites.anim('FX_COMBAT', f.name) != null ? 'FX_COMBAT' : 'FX_PUZZLE';
    final a = sprites.anim(key, f.name);
    if (a == null) return;
    final i = (t * a.fps).floor();
    if (i >= a.frames.length) return;
    final fr = a.frames[i];
    final cw = fr[2], ch = fr[3];
    final s = (f.scale * 1.3 * T) / sprites.referenceHeight(key, 420);
    final img = sprites.images[key];
    if (img == null) return;
    final x = sx(f.x);
    final y = sy(f.y) - f.lift * T;
    final dst = f.name == 'dust'
        ? Rect.fromLTWH(x - (cw * s) / 2, y - ch * s, cw * s, ch * s)
        : Rect.fromLTWH(x - (cw * s) / 2, y - (ch * s) / 2, cw * s, ch * s);
    ctx.drawImageRect(img, Rect.fromLTWH(fr[0], fr[1], cw, ch), dst, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => true;
}
