// Flutter interface: HUD, touch controls (floating joystick + action pad),
// keyboard input and the overlay screens. Visual building blocks live in
// ui_kit.dart.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'data/areas.dart';
import 'data/families.dart';
import 'game.dart';
import 'render.dart';
import 'sprites.dart';
import 'state.dart';
import 'ui_kit.dart';

// ---------- sprite-backed widgets ----------
class SpriteIcon extends StatelessWidget {
  final Sprites sprites;
  final String sheet;
  final String name;
  final double size;
  final double opacity;
  final bool gray;
  const SpriteIcon(
    this.sprites,
    this.name, {
    super.key,
    this.sheet = 'UI_ICONS',
    required this.size,
    this.opacity = 1,
    this.gray = false,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _IconPainter(sprites, sheet, name, opacity, gray ? kGrayscale : null)),
  );
}

class _IconPainter extends CustomPainter {
  final Sprites sprites;
  final String sheet, name;
  final double opacity;
  final ColorFilter? filter;
  _IconPainter(this.sprites, this.sheet, this.name, this.opacity, this.filter);
  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    sprites.drawIcon(
      canvas,
      sheet,
      name,
      Rect.fromLTWH((size.width - s) / 2, (size.height - s) / 2, s, s),
      alpha: opacity,
      filter: filter,
    );
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) =>
      old.name != name || old.opacity != opacity || old.sheet != sheet || old.filter != filter;
}

Widget portrait(Sprites sprites, Family fam, int rank, {double? width, double? height}) {
  final img = sprites.images['${fam.key}_E${rank}_BASE'];
  if (img == null) return SizedBox(width: width, height: height);
  return SizedBox(
    width: width,
    height: height,
    child: RawImage(image: img, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
  );
}

class _FormPreview extends CustomPainter {
  final Sprites sprites;
  final PlayerAnim animation;
  final double elapsed;

  _FormPreview(this.sprites, this.animation, this.elapsed);

  @override
  void paint(Canvas canvas, Size size) {
    final anim = animation.anim;
    final step = (elapsed * anim.fps).floor();
    final index = anim.loop ? step % anim.frames.length : step.clamp(0, anim.frames.length - 1);
    final scale = math.min(size.height * 0.72, size.width * 0.56) / animation.height;
    sprites.drawAnchored(canvas, animation.key, anim.frames[index], size.width / 2, size.height * 0.87, scale);
  }

  @override
  bool shouldRepaint(covariant _FormPreview oldDelegate) =>
      oldDelegate.elapsed != elapsed ||
      oldDelegate.animation.key != animation.key ||
      oldDelegate.animation.anim != animation.anim;
}

// ---------- root widget ----------
class GameView extends StatefulWidget {
  const GameView({super.key});
  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> with SingleTickerProviderStateMixin {
  final Game game = Game();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final FocusNode _focus = FocusNode();
  final Set<LogicalKeyboardKey> _held = {};
  // joystick
  int? _stickId;
  Offset? _origin;
  Offset _knob = Offset.zero;
  Offset? _basePos;

  static final Map<LogicalKeyboardKey, String> _keymap = {
    LogicalKeyboardKey.keyJ: 'attack',
    LogicalKeyboardKey.keyK: 'dodge',
    LogicalKeyboardKey.space: 'jump',
    LogicalKeyboardKey.keyL: 'skill',
    LogicalKeyboardKey.keyE: 'interact',
    LogicalKeyboardKey.keyH: 'heal',
    LogicalKeyboardKey.enter: 'interact',
  };

  @override
  void initState() {
    super.initState();
    game.clearInput = _clearInput;
    game.boot();
    _ticker = createTicker((elapsed) {
      final dt = _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      if (game.state.loaded) game.update(math.min(dt, 0.05));
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focus.dispose();
    game.dispose();
    super.dispose();
  }

  void _clearInput() {
    _held.clear();
    _keyAxis();
    game.state.input.queued.clear();
    if (_stickId != null) _stickUp();
  }

  void _keyAxis() {
    bool h(LogicalKeyboardKey a, LogicalKeyboardKey b) => _held.contains(a) || _held.contains(b);
    final x =
        (h(LogicalKeyboardKey.keyD, LogicalKeyboardKey.arrowRight) ? 1 : 0) -
        (h(LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowLeft) ? 1 : 0);
    final y =
        (h(LogicalKeyboardKey.keyS, LogicalKeyboardKey.arrowDown) ? 1 : 0) -
        (h(LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowUp) ? 1 : 0);
    game.state.input.kx = x.toDouble();
    game.state.input.ky = y.toDouble();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyRepeatEvent) return KeyEventResult.handled;
    final k = e.logicalKey;
    if (e is KeyDownEvent) {
      if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP) {
        game.togglePause();
        return KeyEventResult.handled;
      }
      _held.add(k);
      _keyAxis();
      final a = _keymap[k];
      if (a != null) {
        game.queueAction(a);
        return KeyEventResult.handled;
      }
    } else if (e is KeyUpEvent) {
      _held.remove(k);
      _keyAxis();
    }
    return KeyEventResult.ignored;
  }

  // ---------- joystick ----------
  double _cq(Size s) => math.min(s.width, s.height) / 100;
  double _baseSize(Size s) => clampd(100, 30 * _cq(s), 156);

  void _setStick(Offset d, double baseSize) {
    final r = baseSize * 0.42;
    final len = d.distance;
    final k = len > r ? r / len : 1.0;
    _knob = d * k;
    final m = math.min(1.0, len / r);
    game.state.input.sx = len > 4 ? (d.dx / len) * m : 0;
    game.state.input.sy = len > 4 ? (d.dy / len) * m : 0;
  }

  void _stickDown(PointerDownEvent e, Size frame) {
    if (_stickId != null) return;
    _stickId = e.pointer;
    _origin = e.position;
    _basePos = e.localPosition;
    _setStick(Offset.zero, _baseSize(frame));
    _focus.requestFocus();
    setState(() {});
  }

  void _stickMove(PointerMoveEvent e, Size frame) {
    if (e.pointer != _stickId) return;
    _setStick(e.position - _origin!, _baseSize(frame));
  }

  void _stickUp() {
    _stickId = null;
    _basePos = null;
    _knob = Offset.zero;
    game.state.input.sx = 0;
    game.state.input.sy = 0;
    if (mounted) setState(() {});
  }

  // ---------- build ----------
  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: ColoredBox(
        color: UI.forest,
        child: LayoutBuilder(
          builder: (context, c) {
            final frame = Size(c.maxWidth, c.maxHeight);
            final safe = MediaQuery.of(context).padding;
            return AnimatedBuilder(
              animation: game,
              builder: (context, _) {
                final st = game.state;
                if (!st.loaded) return _loading(frame);
                final uiOn = !(st.screen == 'title' || st.screen == 'select');
                return Stack(
                  children: [
                    Positioned.fill(child: CustomPaint(painter: GamePainter(game))),
                    if (uiOn) _stickZone(frame, safe),
                    if (uiOn)
                      Positioned.fill(
                        child: Padding(
                          padding: safe,
                          child: _Hud(game: game, frame: frame),
                        ),
                      ),
                    if (st.screen != null || game.confirmDeleteSlot != null)
                      Positioned.fill(
                        child: _Overlay(game: game, frame: frame, safe: safe),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _loading(Size frame) {
    final cq = _cq(frame);
    final logo = math.min(256.0, math.min(frame.width, frame.height) * 0.62);
    return ColoredBox(
      color: UI.forest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(logo * 0.12),
              child: Image.asset('assets/images/logo.png', width: logo, height: logo, filterQuality: FilterQuality.medium),
            ),
            SizedBox(height: clampd(14, 4.5 * cq, 26)),
            SizedBox(
              width: clampd(28, 8 * cq, 44),
              height: clampd(28, 8 * cq, 44),
              child: const CircularProgressIndicator(strokeWidth: 4.5, color: UI.spore, strokeCap: StrokeCap.round),
            ),
            SizedBox(height: clampd(10, 3 * cq, 18)),
            GameText('Menumbuhkan hutan…', size: clampd(15, 4.5 * cq, 24), color: UI.cream),
          ],
        ),
      ),
    );
  }

  Widget _stickZone(Size frame, EdgeInsets safe) {
    final cq = _cq(frame);
    final bs = _baseSize(frame);
    final zoneW = frame.width * 0.52;
    final zoneH = frame.height * 0.62;
    final inset = clampd(16, 6 * cq, 38);
    final active = _basePos != null;
    final center = active ? _basePos! : Offset(safe.left + inset + bs / 2, zoneH - (safe.bottom + inset) - bs / 2);
    return Positioned(
      left: 0,
      bottom: 0,
      width: zoneW,
      height: zoneH,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _stickDown(e, frame),
        onPointerMove: (e) => _stickMove(e, frame),
        onPointerUp: (e) {
          if (e.pointer == _stickId) _stickUp();
        },
        onPointerCancel: (e) {
          if (e.pointer == _stickId) _stickUp();
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: center.dx - bs / 2,
              top: center.dy - bs / 2,
              width: bs,
              height: bs,
              child: IgnorePointer(
                child: Opacity(
                  opacity: active ? 1 : 0.72,
                  child: CustomPaint(painter: JoystickPainter(_knob, active)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- HUD ----------
class _Hud extends StatelessWidget {
  final Game game;
  final Size frame;
  const _Hud({required this.game, required this.frame});

  @override
  Widget build(BuildContext context) {
    final st = game.state;
    if (st.world == null) return const SizedBox.shrink();
    final cq = math.min(frame.width, frame.height) / 100;
    final edge = clampd(8, 2.4 * cq, 16);
    final label = st.screen == null && st.targetLabel.isNotEmpty ? st.targetLabel : '';
    final b = st.w.boss;
    final showBoss = b != null && b.active && b.hp > 0;
    final enc = st.w.encounter;
    final bannerOn = st.banner != null && st.banner!.t > 0;
    final waveOn = enc != null && enc.active && enc.pause > 0;
    final bannerText = bannerOn
        ? st.banner!.text
        : waveOn
        ? 'Gelombang ${enc.wave + 2} · ${enc.pause.ceil()}'
        : '';
    final bannerFade = bannerOn ? (st.banner!.t / 0.4).clamp(0.0, 1.0) : 1.0;
    final toastOn = st.toast != null && st.toast!.t > 0;
    final toastText = toastOn ? st.toast!.text : '';
    final toastFade = toastOn ? (st.toast!.t / 0.3).clamp(0.0, 1.0) : 0.0;
    final roundSize = clampd(40, 10.5 * cq, 54);
    final roundGap = clampd(6, 2 * cq, 12);
    final padSize = clampd(200, 50 * cq, 300);
    final padEdge = clampd(6, 2 * cq, 14);

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight * 1.4;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // top row
            Positioned(
              top: edge,
              left: edge,
              right: edge,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PlayerCard(game: game, cq: cq),
                  const Spacer(),
                  Tooltip(
                    message: 'Mode Uji',
                    child: RoundButton(
                      size: roundSize,
                      style: ChunkyStyle.gold,
                      onTap: () => game.uiAction('opentrial'),
                      child: Icon(
                        Icons.monetization_on_rounded,
                        size: roundSize * 0.66,
                        color: Colors.white,
                        shadows: const [Shadow(color: Color(0xFF5C3A0C), offset: Offset(0, 1.6))],
                      ),
                    ),
                  ),
                  SizedBox(width: roundGap),
                  RoundButton(
                    size: roundSize,
                    onTap: game.openJournal,
                    child: SpriteIcon(game.sprites, 'map', size: roundSize * 0.66),
                  ),
                  SizedBox(width: roundGap),
                  RoundButton(
                    size: roundSize,
                    onTap: game.openPause,
                    child: SpriteIcon(game.sprites, 'pause', size: roundSize * 0.6),
                  ),
                ],
              ),
            ),
            // boss bar
            if (showBoss)
              Positioned(
                top: edge + (wide ? 2 : clampd(78, 22 * cq, 110)),
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: wide ? math.min(c.maxWidth * 0.34, 420) : math.min(c.maxWidth * 0.8, 420),
                      child: _BossBar(boss: b, time: st.time, cq: cq),
                    ),
                  ),
                ),
              ),
            // banner
            if (bannerText.isNotEmpty)
              Positioned(
                top: c.maxHeight * 0.2,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: bannerFade,
                    child: Center(
                      child: Entrance(
                        key: ValueKey('banner$bannerText'),
                        fromScale: 0.4,
                        durationMs: 520,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: c.maxWidth * 0.88),
                          child: _BannerCard(text: bannerText, cq: cq),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // toast
            if (toastText.isNotEmpty)
              Positioned(
                bottom: wide ? edge + 6 : padSize + 12,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: toastFade,
                    child: Center(
                      child: Entrance(
                        key: ValueKey('toast$toastText'),
                        fromScale: 0.85,
                        fromOffset: const Offset(0, 26),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: wide ? c.maxWidth * 0.42 : c.maxWidth * 0.9),
                          child: _ToastPill(text: toastText, cq: cq),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            // action pad
            Positioned(
              right: padEdge,
              bottom: padEdge,
              width: padSize,
              height: padSize,
              child: _Pad(game: game, size: padSize, cq: cq, label: label, frameWidth: frame.width),
            ),
          ],
        );
      },
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final Game game;
  final double cq;
  const _PlayerCard({required this.game, required this.cq});

  @override
  Widget build(BuildContext context) {
    final st = game.state;
    final p = st.player;
    final sp = game.sprites;
    final fam = familyById(st.pr.family);
    final form = st.pr.form;
    final t = st.time;
    final m = clampd(52, 15 * cq, 74);
    final barW = clampd(110, 30 * cq, 190);
    final barH = clampd(15, 4.2 * cq, 22);
    final pip = clampd(13, 3.8 * cq, 19);
    final low = p.hp / st.maxHp < 0.3;
    final pulse = 0.5 + 0.5 * math.sin(t * 8);
    Widget face = portrait(sp, fam, form);
    if (p.hurtT > 0) {
      face = ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x99FF3A22), BlendMode.srcATop), child: face);
    }

    final plate = Container(
      padding: EdgeInsets.fromLTRB(m * 0.52, 5, 14, 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xEB4A3019), Color(0xEB24170A)],
        ),
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(12), right: Radius.circular(22)),
        border: Border.all(color: UI.gold.withValues(alpha: 0.9), width: 2),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: barW,
            child: GameText(
              fam.forms[form].name,
              size: barH * 0.8,
              align: TextAlign.start,
              shadow: false,
              strokeWidth: 0.18,
              maxLines: 1,
            ),
          ),
          const SizedBox(height: 3),
          GaugeBar(
            value: p.hp,
            max: st.maxHp.toDouble(),
            time: t,
            width: barW,
            height: barH,
            top: low ? Color.lerp(const Color(0xFFFF8C6B), const Color(0xFFFFD0C0), pulse)! : const Color(0xFFFF8C6B),
            bottom: const Color(0xFFD23B28),
            label: '${p.hp.ceil()} / ${st.maxHp}',
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < 3; i++)
                Padding(
                  padding: EdgeInsets.only(right: pip * 0.32),
                  child: CustomPaint(
                    size: Size(pip, pip),
                    painter: PipPainter(
                      filled: i < p.charges,
                      progress: i == p.charges ? p.chargeT / 4 : 0,
                      color: UI.spore,
                      glow: 0.7 + 0.3 * math.sin(t * 4 + i),
                    ),
                  ),
                ),
              SizedBox(width: pip * 0.5),
              SpriteIcon(sp, 'dew', size: pip * 1.3, opacity: p.dew > 0 ? 1 : 0.4),
              const SizedBox(width: 2),
              GameText('×${p.dew}', size: pip * 0.95, shadow: false, strokeWidth: 0.18),
            ],
          ),
        ],
      ),
    );

    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(left: m * 0.55, top: m * 0.06),
            child: plate,
          ),
          Positioned(
            left: 0,
            top: 0,
            child: Transform.scale(
              scale: p.evolveT > 0 ? 1 + 0.15 * math.sin(p.evolveT / 0.75 * math.pi) : 1,
              child: Medallion(
                size: m,
                color: fam.color,
                ring: low ? Color.lerp(UI.gold, UI.cap, pulse)! : UI.gold,
                badge: 'E$form',
                child: face,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Health gauge with a lagging "damage trail" and a hit flash.
class GaugeBar extends StatefulWidget {
  final double value, max, time, width, height;
  final Color top, bottom;
  final String? label;
  const GaugeBar({
    super.key,
    required this.value,
    required this.max,
    required this.time,
    required this.width,
    required this.height,
    required this.top,
    required this.bottom,
    this.label,
  });
  @override
  State<GaugeBar> createState() => _GaugeBarState();
}

class _GaugeBarState extends State<GaugeBar> {
  double? _trail;
  double _prev = -1;
  double _hold = 0;
  double _flash = 0;
  double _heal = 0;
  double _last = 0;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final dt = (w.time - _last).clamp(0.0, 0.1);
    _last = w.time;
    final v = w.value.clamp(0.0, w.max);
    _trail ??= v;
    if (_prev >= 0 && v < _prev - 0.01) {
      _hold = 0.45;
      _flash = 0.22;
    } else if (_prev >= 0 && v > _prev + 0.01) {
      _heal = 0.5;
    }
    _prev = v;
    if (v >= _trail!) {
      _trail = v;
    } else if (_hold > 0) {
      _hold -= dt;
    } else {
      _trail = math.max(v, _trail! - w.max * 0.8 * dt);
    }
    _flash = math.max(0, _flash - dt);
    _heal = math.max(0, _heal - dt);

    final inner = w.width - 4;
    final f = w.max <= 0 ? 0.0 : v / w.max;
    final tf = w.max <= 0 ? 0.0 : _trail! / w.max;
    final r = BorderRadius.circular(999);
    return SizedBox(
      width: w.width,
      height: w.height,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF1A0F06),
                borderRadius: r,
                border: Border.all(color: const Color(0xFF0E0703), width: 2),
              ),
            ),
          ),
          Positioned(
            left: 2,
            top: 2,
            bottom: 2,
            width: inner * tf,
            child: DecoratedBox(
              decoration: BoxDecoration(color: const Color(0xFFFFE6A0), borderRadius: r),
            ),
          ),
          Positioned(
            left: 2,
            top: 2,
            bottom: 2,
            width: inner * f,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [w.top, w.bottom],
                ),
                boxShadow: _heal > 0
                    ? [BoxShadow(color: UI.spore.withValues(alpha: _heal), blurRadius: 8, spreadRadius: 1)]
                    : null,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: FractionallySizedBox(
                  heightFactor: 0.45,
                  widthFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: DecoratedBox(
                      decoration: BoxDecoration(borderRadius: r, color: Colors.white.withValues(alpha: 0.35)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_flash > 0)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  color: Colors.white.withValues(alpha: _flash * 2.5),
                ),
              ),
            ),
          if (w.label != null)
            Positioned.fill(
              child: Center(
                child: GameText(
                  w.label!,
                  size: w.height * 0.7,
                  height: 1,
                  shadow: false,
                  strokeWidth: 0.22,
                  stroke: const Color(0xFF1E0E05),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BossBar extends StatelessWidget {
  final Boss boss;
  final double time;
  final double cq;
  const _BossBar({required this.boss, required this.time, required this.cq});

  @override
  Widget build(BuildContext context) {
    final fs = clampd(14, 4 * cq, 21);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_florist_rounded, color: const Color(0xFFD9A6FF), size: fs * 1.1),
            SizedBox(width: fs * 0.3),
            Flexible(
              child: GameText(
                boss.phase > 1 ? 'Penjaga Ranting · Fase ${boss.phase}' : 'Penjaga Ranting',
                size: fs,
                color: const Color(0xFFF6E8FF),
                stroke: const Color(0xFF2A0F3A),
                maxLines: 1,
              ),
            ),
            SizedBox(width: fs * 0.3),
            Icon(Icons.local_florist_rounded, color: const Color(0xFFD9A6FF), size: fs * 1.1),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, c) => Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: UI.gold, width: 2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF9B4BE0).withValues(alpha: 0.35 + 0.15 * math.sin(time * 3)),
                  blurRadius: 10,
                ),
              ],
            ),
            child: GaugeBar(
              value: boss.hp,
              max: boss.maxHp,
              time: time,
              width: c.maxWidth - 8,
              height: clampd(11, 3 * cq, 16),
              top: const Color(0xFFE2B8FF),
              bottom: const Color(0xFF7A2FB8),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  final String text;
  final double cq;
  const _BannerCard({required this.text, required this.cq});

  @override
  Widget build(BuildContext context) {
    final fs = clampd(20, 6.5 * cq, 40);
    Widget flourish() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: fs * 2.4,
          height: 2.5,
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0x00F5CF6B), UI.gold])),
        ),
        Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: fs * 0.32,
            height: fs * 0.32,
            margin: EdgeInsets.symmetric(horizontal: fs * 0.2),
            decoration: BoxDecoration(
              color: UI.gold,
              border: Border.all(color: UI.woodDark, width: 1.5),
            ),
          ),
        ),
        Container(
          width: fs * 2.4,
          height: 2.5,
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [UI.gold, Color(0x00F5CF6B)])),
        ),
      ],
    );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: fs * 1.2, vertical: fs * 0.5),
      decoration: const BoxDecoration(
        gradient: RadialGradient(colors: [Color(0x99140C04), Color(0x00140C04)], radius: 0.75),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          flourish(),
          SizedBox(height: fs * 0.15),
          GameText(text, size: fs, color: UI.cream, strokeWidth: 0.22, height: 1.15),
          SizedBox(height: fs * 0.2),
          flourish(),
        ],
      ),
    );
  }
}

class _ToastPill extends StatelessWidget {
  final String text;
  final double cq;
  const _ToastPill({required this.text, required this.cq});
  @override
  Widget build(BuildContext context) {
    final fs = clampd(13, 3.7 * cq, 17);
    return Container(
      padding: EdgeInsets.fromLTRB(fs * 0.6, fs * 0.45, fs * 1.0, fs * 0.45),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF0402A15), Color(0xF0221509)],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: UI.gold, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, color: UI.gold, size: fs * 1.3),
          SizedBox(width: fs * 0.45),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: body(fs, color: UI.cream, weight: FontWeight.w800, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- action pad ----------
const ChunkyStyle _attackStyle = ChunkyStyle(
  Color(0xFFFF9C80),
  Color(0xFFD23A22),
  Color(0xFF8A2010),
  Color(0xFF4A0E05),
  Colors.white,
);

class _Pad extends StatelessWidget {
  final Game game;
  final double size, cq, frameWidth;
  final String label;
  const _Pad({required this.game, required this.size, required this.cq, required this.label, required this.frameWidth});

  @override
  Widget build(BuildContext context) {
    final st = game.state;
    final p = st.player;
    final sp = game.sprites;
    final fam = familyById(st.pr.family);
    final t = st.time;

    Widget btn(
      String action,
      String icon,
      double wPct,
      double rightPct,
      double bottomPct, {
      ChunkyStyle style = ChunkyStyle.cream,
      bool amanita = false,
      double cooldown = 0,
      double ring = 0,
      int? badge,
      bool dim = false,
      bool glow = false,
      String? cdText,
      double iconScale = 0.56,
      Color ringColor = UI.gold,
    }) {
      final w = size * wPct;
      return Positioned(
        right: size * rightPct,
        bottom: size * bottomPct,
        width: w,
        height: w,
        child: _PadButton(
          sprites: sp,
          icon: icon,
          size: w,
          style: style,
          amanita: amanita,
          cooldown: cooldown,
          ring: ring,
          badge: badge,
          dim: dim,
          glow: glow,
          cdText: cdText,
          iconScale: iconScale,
          ringColor: ringColor,
          time: t,
          cq: cq,
          onPress: () => game.queueAction(action),
        ),
      );
    }

    final comboOn = p.comboT > 0;
    final comboFilled = p.combo == 0 ? 3 : p.combo;
    final pipSize = size * 0.05;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (label.isNotEmpty)
          Positioned(
            right: 0,
            bottom: size * 0.8,
            child: Entrance(
              key: ValueKey('act$label'),
              fromScale: 0.7,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: math.min(frameWidth * 0.7, 340)),
                child: Transform.scale(
                  scale: 1 + 0.03 * math.sin(t * 5),
                  child: ChunkyButton(
                    instant: true,
                    onTap: () => game.queueAction('interact'),
                    style: st.targetOk ? ChunkyStyle.gold : ChunkyStyle.cream,
                    fontSize: clampd(13, 3.8 * cq, 17),
                    padding: EdgeInsets.fromLTRB(clampd(13, 3.8 * cq, 17) * 0.4, 4, clampd(13, 3.8 * cq, 17) * 1.0, 4),
                    leading: Transform.translate(
                      offset: Offset(0, -2 * math.sin(t * 6).abs()),
                      child: SpriteIcon(sp, 'interact', size: clampd(13, 3.8 * cq, 17) * 1.8),
                    ),
                    label: label,
                  ),
                ),
              ),
            ),
          ),
        if (comboOn)
          Positioned(
            right: size * 0.03,
            bottom: size * 0.45,
            width: size * 0.4,
            child: IgnorePointer(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < 3; i++)
                    Container(
                      width: pipSize,
                      height: pipSize,
                      margin: EdgeInsets.symmetric(horizontal: pipSize * 0.25),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < comboFilled ? UI.gold : const Color(0x88000000),
                        border: Border.all(color: UI.woodDark, width: 1.5),
                        boxShadow: i < comboFilled
                            ? const [BoxShadow(color: Color(0xAAF5CF6B), blurRadius: 6, spreadRadius: 1)]
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
        btn('attack', 'attack', 0.40, 0.03, 0.03, style: _attackStyle, amanita: true, iconScale: 0.58),
        btn(
          'dodge',
          'dodge',
          0.23,
          0.48,
          0.05,
          cooldown: (p.dodgeCd / 1.2).clamp(0.0, 1.0),
          dim: p.dodgeCd > 0,
          cdText: p.dodgeCd > 0 ? p.dodgeCd.toStringAsFixed(1) : null,
        ),
        btn(
          'skill',
          'skill',
          0.23,
          0.44,
          0.36,
          style: ChunkyStyle.tint(fam.color),
          badge: p.charges,
          ring: p.charges < 3 ? (p.chargeT / 4).clamp(0.0, 1.0) : 0,
          ringColor: UI.spore,
          cooldown: p.charges == 0 ? (1 - p.chargeT / 4).clamp(0.0, 1.0) : 0,
          dim: p.charges == 0,
          glow: p.charges == 3,
        ),
        btn('jump', 'jump', 0.23, 0.14, 0.50),
        btn('heal', 'dew', 0.23, 0.76, 0.31, style: ChunkyStyle.sky, badge: p.dew, dim: p.dew <= 0),
      ],
    );
  }
}

class _PadButton extends StatefulWidget {
  final Sprites sprites;
  final String icon;
  final double size, cooldown, ring, iconScale, time, cq;
  final ChunkyStyle style;
  final bool amanita, dim, glow;
  final int? badge;
  final String? cdText;
  final Color ringColor;
  final VoidCallback onPress;
  const _PadButton({
    required this.sprites,
    required this.icon,
    required this.size,
    required this.style,
    required this.amanita,
    required this.cooldown,
    required this.ring,
    required this.badge,
    required this.dim,
    required this.glow,
    required this.cdText,
    required this.iconScale,
    required this.ringColor,
    required this.time,
    required this.cq,
    required this.onPress,
  });
  @override
  State<_PadButton> createState() => _PadButtonState();
}

class _PadButtonState extends State<_PadButton> {
  bool _pressed = false;
  void _set(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = w.size;
    final depth = PadButtonPainter.depthFor(s);
    final r = (s - depth) / 2;
    final faceCy = r + (_pressed ? depth * 0.8 : 0);
    final iconSize = s * w.iconScale;
    final badgeFs = clampd(11, 3 * w.cq, 15);

    Widget face = Stack(
      clipBehavior: Clip.none,
      children: [
        if (w.glow)
          Positioned(
            left: 0,
            top: 0,
            width: s,
            height: s - depth,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: UI.spore.withValues(alpha: 0.35 + 0.3 * math.sin(w.time * 5)),
                    blurRadius: s * 0.22,
                    spreadRadius: s * 0.03,
                  ),
                ],
              ),
            ),
          ),
        Positioned.fill(
          child: CustomPaint(
            painter: PadButtonPainter(
              style: w.style,
              pressed: _pressed,
              cooldown: w.cooldown,
              ring: w.ring,
              amanita: w.amanita,
              ringColor: w.ringColor,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: faceCy - iconSize / 2,
          height: iconSize,
          child: Center(
            child: Transform.scale(
              scale: _pressed ? 0.88 : 1,
              child: SpriteIcon(w.sprites, w.icon, size: iconSize),
            ),
          ),
        ),
      ],
    );
    if (w.dim) face = ColorFiltered(colorFilter: kDimmed, child: face);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        _set(true);
        HapticFeedback.lightImpact();
        w.onPress();
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: face),
          if (w.cdText != null)
            Positioned(
              left: 0,
              right: 0,
              top: faceCy - s * 0.15,
              child: IgnorePointer(
                child: Center(child: GameText(w.cdText!, size: s * 0.26, shadow: false)),
              ),
            ),
          if (w.badge != null)
            Positioned(
              right: -s * 0.06,
              bottom: -s * 0.02,
              child: IgnorePointer(
                child: Container(
                  constraints: BoxConstraints(minWidth: badgeFs * 1.6),
                  height: badgeFs * 1.6,
                  padding: EdgeInsets.symmetric(horizontal: badgeFs * 0.3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF5A3A1E), Color(0xFF2E1C0C)],
                    ),
                    border: Border.all(color: UI.gold, width: 2),
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 2), blurRadius: 2)],
                  ),
                  alignment: Alignment.center,
                  child: GameText('${w.badge}', size: badgeFs, height: 1, shadow: false, strokeWidth: 0.15),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- overlay screens ----------
const Map<String, String> _npcSprite = {'Nenek Tudung': 'nenek_tudung', 'Dewy': 'dewy', 'Tika': 'tika'};

class _Overlay extends StatelessWidget {
  final Game game;
  final Size frame;
  final EdgeInsets safe;
  const _Overlay({required this.game, required this.frame, required this.safe});

  double get cq => math.min(frame.width, frame.height) / 100;
  bool get wide => frame.width > frame.height * 1.25;
  Sprites get sp => game.sprites;
  GameState get st => game.state;
  double get fsBody => clampd(13, 3.6 * cq, 17);
  double get fsBtn => clampd(14, 4 * cq, 19);

  void act(String a, [dynamic arg]) => game.uiAction(a, arg);

  @override
  Widget build(BuildContext context) {
    final screen = st.screen;
    Widget content;
    String cls = '';
    String key = screen ?? '';
    if (game.confirmDeleteSlot != null) {
      content = _confirmDelete(game.confirmDeleteSlot!);
      key = 'del${game.confirmDeleteSlot}';
    } else {
      switch (screen) {
        case 'title':
          content = _title();
          cls = 'title';
          break;
        case 'select':
          content = _select(st.screenArg as int? ?? st.slot ?? 0, game.selectChoice);
          cls = 'select';
          break;
        case 'pause':
          content = _pause();
          break;
        case 'kuncup':
          content = _kuncup();
          break;
        case 'journal':
          content = _journal();
          break;
        case 'trial':
          content = _trial();
          break;
        case 'dialog':
          final d = st.dialogQueue.isNotEmpty ? st.dialogQueue.first : null;
          content = d == null ? const SizedBox.shrink() : _dialog(d.name, d.text);
          cls = 'dialog';
          break;
        case 'evolve':
          final rank = st.screenArg as int? ?? st.pr.rank;
          content = _evolve(rank);
          cls = 'celebrate';
          key = 'evolve$rank';
          break;
        case 'dead':
          content = _dead();
          cls = 'dead';
          break;
        case 'victory':
          content = _victory();
          cls = 'celebrate';
          break;
        default:
          content = const SizedBox.shrink();
      }
    }
    final t = st.time;
    final bg = sp.images['TITLE_BG'];
    final showBg = (cls == 'title' || cls == 'select') && bg != null && game.confirmDeleteSlot == null;

    final layers = <Widget>[];
    if (showBg) {
      layers.addAll([
        Positioned.fill(
          child: Transform.scale(
            scale: 1.07 + 0.03 * math.sin(t * 0.22),
            child: RawImage(image: bg, fit: BoxFit.cover),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x40000000), Color(0x00000000), Color(0xA60E1606)],
                stops: [0, 0.4, 1],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: SporeField(t, count: 34))),
        ),
      ]);
    } else if (cls == 'dialog') {
      layers.add(
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00140E06), Color(0x99140E06)],
                stops: [0.4, 1],
              ),
            ),
          ),
        ),
      );
    } else {
      layers.addAll([
        Positioned.fill(
          child: ClipRect(
            child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4), child: const SizedBox.expand()),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.0,
                colors: cls == 'dead'
                    ? const [Color(0x803A1020), Color(0xE0120408)]
                    : const [Color(0x66140E06), Color(0xD90C0804)],
              ),
            ),
          ),
        ),
        if (cls == 'celebrate')
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: RayBurst(t, color: UI.gold, rays: 16, opacity: 0.45)),
            ),
          ),
        if (cls == 'celebrate' || cls == 'dead')
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: SporeField(
                  t,
                  count: cls == 'dead' ? 18 : 40,
                  color: cls == 'dead' ? const Color(0xFFB9A6C9) : UI.gold,
                  speed: cls == 'dead' ? 0.5 : 1.4,
                ),
              ),
            ),
          ),
      ]);
    }

    final animate = cls != 'title';
    final stack = Stack(
      children: [
        ...layers,
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.fromLTRB(safe.left + 12, safe.top + 12, safe.right + 12, safe.bottom + 12),
            child: Align(
              alignment: cls == 'dialog' ? Alignment.bottomCenter : Alignment.center,
              child: animate
                  ? Entrance(
                      key: ValueKey('scr$key'),
                      fromScale: cls == 'dialog' ? 0.94 : 0.72,
                      fromOffset: cls == 'dialog' ? const Offset(0, 50) : Offset.zero,
                      durationMs: 460,
                      child: content,
                    )
                  : content,
            ),
          ),
        ),
      ],
    );
    if (cls != 'dialog') return stack;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: _dialogTap, child: stack);
  }

  bool get _dialogDone {
    final d = st.dialogQueue.isNotEmpty ? st.dialogQueue.first : null;
    if (d == null) return true;
    return (st.time - game.screenOpenedAt) * 50 >= d.text.length;
  }

  void _dialogTap() {
    if (!_dialogDone) {
      game.screenOpenedAt = st.time - 999;
    } else {
      act('next');
    }
  }

  // ---- building blocks ----
  Widget _panel(
    List<Widget> children, {
    String? title,
    Color ribbon = UI.cap,
    VoidCallback? onClose,
    double maxW = 400,
    CrossAxisAlignment align = CrossAxisAlignment.center,
    double gap = 12,
  }) {
    return GamePanel(
      title: title,
      ribbon: ribbon,
      onClose: onClose,
      maxWidth: maxW,
      unit: cq,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: align,
        children: [
          for (int i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ],
      ),
    );
  }

  Widget _p(
    String t, {
    Color color = UI.inkSoft,
    FontWeight weight = FontWeight.w700,
    TextAlign align = TextAlign.center,
  }) => Text(
    t,
    textAlign: align,
    style: body(fsBody, color: color, weight: weight),
  );

  Widget _btn(
    String label,
    String action, {
    dynamic arg,
    ChunkyStyle style = ChunkyStyle.cream,
    IconData? icon,
    bool expand = false,
    double? fs,
  }) => ChunkyButton(
    onTap: () => act(action, arg),
    style: style,
    label: label,
    icon: icon,
    expand: expand,
    fontSize: fs ?? fsBtn,
  );

  Widget _autoGrid(double minW, double gap, List<Widget> children) => LayoutBuilder(
    builder: (context, c) {
      final cols = math.max(1, ((c.maxWidth + gap) / (minW + gap)).floor());
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    },
  );

  /// Two columns on wide screens, stacked otherwise.
  Widget _split(Widget left, Widget right, {int leftFlex = 9, int rightFlex = 10}) {
    if (!wide) {
      return Column(mainAxisSize: MainAxisSize.min, children: [left, const SizedBox(height: 12), right]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: leftFlex, child: left),
        const SizedBox(width: 16),
        Expanded(flex: rightFlex, child: right),
      ],
    );
  }

  // ---- title ----
  Widget _title() {
    final t = st.time;
    final slots = <Widget>[];
    for (int i = 0; i < 3; i++) {
      final s = game.save.slots[i];
      Widget card;
      if (s == null) {
        card = _slotCard(
          onTap: () => act('newgame', i),
          leading: SizedBox(
            width: 54,
            height: 54,
            child: CustomPaint(
              painter: DashedCircle(UI.moss),
              child: const Center(child: Icon(Icons.add_rounded, color: UI.moss, size: 32)),
            ),
          ),
          name: 'Main Baru',
          sub: 'Slot ${i + 1} · Tanam bibit baru',
          isNew: true,
        );
      } else {
        final fam = familyById(s.family);
        card = Row(
          children: [
            Expanded(
              child: _slotCard(
                onTap: () => act('continue', i),
                leading: Medallion(size: 54, color: fam.color, badge: 'E${s.rank}', child: portrait(sp, fam, s.form)),
                name: fam.forms[s.form].name,
                sub: '${fam.name} · ${kAreaNames[s.checkpoint.area] ?? kAreaNames['A01']}',
              ),
            ),
            const SizedBox(width: 8),
            RoundButton(
              size: 38,
              onTap: () => act('askdelete', i),
              style: ChunkyStyle.danger,
              icon: Icons.delete_outline_rounded,
            ),
          ],
        );
      }
      slots.add(
        Entrance(
          key: ValueKey('slot$i${s == null}'),
          delayMs: 220 + i * 110,
          fromScale: 0.85,
          fromOffset: const Offset(50, 0),
          child: card,
        ),
      );
    }

    final logoSize = wide
        ? math.min(math.min(frame.width * 0.46 / 6.2, frame.height * 0.15), 66.0)
        : math.min(math.min(frame.width * 0.86 / 6.2, frame.height * 0.08), 60.0);
    final logo = Entrance(
      key: const ValueKey('logo'),
      fromScale: 0.3,
      durationMs: 700,
      curve: Curves.elasticOut,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.translate(
            offset: Offset(0, math.sin(t * 1.6) * 4),
            child: Transform.rotate(
              angle: math.sin(t * 0.9) * 0.015,
              child: _Logo(size: logoSize),
            ),
          ),
          SizedBox(height: logoSize * 0.2),
          Ribbon('Petualangan Teka-Teki Jamur', fontSize: clampd(11, logoSize * 0.27, 16), color: UI.moss),
        ],
      ),
    );
    final trial = Entrance(
      key: const ValueKey('trialbtn'),
      delayMs: 150,
      fromScale: 0.6,
      child: ChunkyButton(
        onTap: () => act('opentrial'),
        style: ChunkyStyle.gold,
        icon: Icons.monetization_on_rounded,
        label: 'Mode Uji',
        fontSize: clampd(15, 4.4 * cq, 20),
      ),
    );
    final slotList = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < slots.length; i++) ...[if (i > 0) const SizedBox(height: 10), slots[i]],
      ],
    );

    if (wide) {
      return Row(
        children: [
          Expanded(
            flex: 11,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                logo,
                SizedBox(height: clampd(12, 4 * cq, 24)),
                trial,
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            flex: 10,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(padding: const EdgeInsets.symmetric(vertical: 6), child: slotList),
              ),
            ),
          ),
        ],
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            logo,
            SizedBox(height: clampd(12, 4 * cq, 24)),
            trial,
            const SizedBox(height: 14),
            slotList,
          ],
        ),
      ),
    );
  }

  Widget _slotCard({
    required VoidCallback onTap,
    required Widget leading,
    required String name,
    required String sub,
    bool isNew = false,
  }) {
    return ChunkyButton(
      onTap: onTap,
      style: ChunkyStyle.cream,
      radius: 20,
      expand: true,
      minHeight: 64,
      fontSize: 16,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name, style: display(clampd(16, 4.6 * cq, 21))),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: body(clampd(11.5, 3.2 * cq, 14), color: UI.inkSoft, height: 1.2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isNew
                    ? const [Color(0xFFFFEBA3), Color(0xFFE8A63A)]
                    : const [Color(0xFFC8E77A), Color(0xFF6C8C27)],
              ),
              border: Border.all(color: isNew ? const Color(0xFF5C3A0C) : const Color(0xFF243209), width: 2),
            ),
            child: Icon(isNew ? Icons.eco_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _confirmDelete(int i) => _panel(
    [
      Icon(Icons.warning_amber_rounded, size: clampd(36, 11 * cq, 52), color: UI.cap),
      _p('Progres di slot ini akan hilang selamanya.'),
      Row(
        children: [
          Expanded(child: _btn('Batal', 'title', expand: true)),
          const SizedBox(width: 10),
          Expanded(
            child: _btn('Hapus', 'delete', arg: i, style: ChunkyStyle.danger, icon: Icons.delete_rounded, expand: true),
          ),
        ],
      ),
    ],
    title: 'Hapus Slot ${i + 1}?',
    ribbon: UI.capDeep,
    maxW: 380,
  );

  // ---- seed select ----
  Widget _seedCard(Family f, bool on, VoidCallback onTap, {required String label, double? fs}) {
    final t = st.time;
    final tint = Color.lerp(UI.parch, f.color, on ? 0.5 : 0.22)!;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Transform.translate(
        offset: Offset(0, on ? -3 + math.sin(t * 4) * 2 : 0),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? UI.gold : const Color(0xFFB89466), width: on ? 3 : 2),
            gradient: RadialGradient(center: const Alignment(0, -0.3), colors: [const Color(0xFFFFFAF0), tint]),
            boxShadow: [
              if (on) BoxShadow(color: f.color.withValues(alpha: 0.75), blurRadius: 14, spreadRadius: 2),
              const BoxShadow(color: Color(0x4D000000), offset: Offset(0, 3), blurRadius: 3),
            ],
          ),
          child: Column(
            children: [
              Expanded(child: FractionallySizedBox(widthFactor: 0.9, child: portrait(sp, f, 0))),
              const SizedBox(height: 2),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                decoration: BoxDecoration(
                  color: Color.lerp(f.color, Colors.black, on ? 0.15 : 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(fs ?? clampd(10, 2.8 * cq, 13), color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _select(int slot, String? chosen) {
    final fam = chosen != null ? familyById(chosen) : null;
    final t = st.time;
    final grid = LayoutBuilder(
      builder: (context, c) {
        const gap = 8.0;
        final w = (c.maxWidth - gap * 4) / 5;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final f in kFamilies)
              SizedBox(
                width: w,
                height: w / 0.82,
                child: _seedCard(
                  f,
                  chosen == f.id,
                  () => act('pickseed', f.id),
                  label: f.name.replaceFirst('Jamur ', ''),
                ),
              ),
          ],
        );
      },
    );

    Widget detail;
    if (fam != null) {
      final sincePreview = game.skillPreviewAt == null ? double.infinity : st.time - game.skillPreviewAt!;
      final previewing = sincePreview < 0.72;
      final previewH = wide ? frame.height * 0.22 : frame.height * 0.22;
      detail = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Inset(
            padding: EdgeInsets.zero,
            child: SizedBox(
              height: previewH,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: RayBurst(t, color: fam.color, opacity: 0.55)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: previewH * 0.06,
                      child: Center(
                        child: Container(
                          width: previewH * 0.7,
                          height: previewH * 0.12,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const RadialGradient(colors: [Color(0x66000000), Color(0x00000000)]),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: _formPreview(
                        fam,
                        0,
                        previewing ? 'SKILL' : 'IDLE',
                        previewing ? sincePreview : st.time - game.screenOpenedAt,
                        previewH,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Text(fam.forms[0].name, style: display(clampd(19, 5.6 * cq, 27)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: fam.color,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Color.lerp(fam.color, Colors.black, 0.5)!, width: 2),
                ),
                child: Text(fam.name, style: display(clampd(11, 3.2 * cq, 14), color: Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            fam.style,
            style: body(fsBody * 0.95, color: Color.lerp(fam.color, Colors.black, 0.35)!, weight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(fam.forms[0].skill, style: body(fsBody * 0.95, color: UI.inkSoft, height: 1.3)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int r = 0; r < fam.forms.length; r++) ...[
                if (r > 0) Icon(Icons.chevron_right_rounded, size: 12, color: UI.inkSoft.withValues(alpha: 0.6)),
                Expanded(child: portrait(sp, fam, r, height: clampd(24, 7 * cq, 40))),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: _btn(
                  'Pratinjau',
                  'previewskill',
                  icon: Icons.play_circle_fill_rounded,
                  expand: true,
                  fs: fsBtn * 0.9,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 6,
                child: _btn(
                  'Pilih ${fam.forms[0].name}',
                  'confirmseed',
                  arg: slot,
                  style: ChunkyStyle.moss,
                  icon: Icons.check_rounded,
                  expand: true,
                  fs: fsBtn * 0.95,
                ),
              ),
            ],
          ),
        ],
      );
    } else {
      detail = Inset(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.translate(
              offset: Offset(0, -4 * math.sin(t * 4).abs()),
              child: Icon(Icons.touch_app_rounded, size: clampd(34, 10 * cq, 52), color: UI.inkSoft),
            ),
            const SizedBox(height: 6),
            Text('Pilih bibit jamurmu', textAlign: TextAlign.center, style: display(clampd(16, 4.6 * cq, 22))),
            const SizedBox(height: 4),
            _p('Tiap keluarga punya 7 wujud dan skill unik untuk memecahkan teka-teki hutan.'),
          ],
        ),
      );
    }

    final body2 = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 11,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [const Kicker('10 keluarga jamur'), const SizedBox(height: 8), grid],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(flex: 10, child: detail),
            ],
          )
        : Column(mainAxisSize: MainAxisSize.min, children: [grid, const SizedBox(height: 12), detail]);

    return GamePanel(
      title: 'Pilih Bibit',
      ribbon: UI.moss,
      onClose: () => act('title'),
      maxWidth: wide ? 880 : 560,
      unit: cq,
      child: body2,
    );
  }

  Widget _formPreview(Family fam, int rank, String move, double elapsed, double height) {
    final animation = sp.playerAnim(fam.key, rank, move, useOriginal: false);
    if (animation == null) return portrait(sp, fam, rank, height: height);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _FormPreview(sp, animation, elapsed)),
    );
  }

  // ---- pause ----
  Widget _pause() {
    final santai = st.settings.santai;
    final mute = st.settings.mute;
    return _panel(
      [
        _btn(
          'Lanjut',
          'resume',
          style: ChunkyStyle.moss,
          icon: Icons.play_arrow_rounded,
          expand: true,
          fs: fsBtn * 1.1,
        ),
        _btn('Kembali ke Checkpoint', 'checkpoint', icon: Icons.flag_rounded, expand: true),
        Row(
          children: [
            Expanded(
              child: _btn(
                santai ? 'Santai' : 'Standar',
                'santai',
                style: santai ? ChunkyStyle.moss : ChunkyStyle.cream,
                icon: santai ? Icons.spa_rounded : Icons.bolt_rounded,
                expand: true,
                fs: fsBtn * 0.9,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _btn(
                mute ? 'Suara Mati' : 'Suara Nyala',
                'mute',
                style: mute ? ChunkyStyle.cream : ChunkyStyle.sky,
                icon: mute ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                expand: true,
                fs: fsBtn * 0.9,
              ),
            ),
          ],
        ),
        _btn(
          st.trial ? 'Keluar Mode Uji' : 'Keluar ke Judul',
          'totitle',
          style: ChunkyStyle.dark,
          icon: Icons.home_rounded,
          expand: true,
        ),
      ],
      title: 'Jeda',
      onClose: () => act('resume'),
      maxW: 380,
    );
  }

  // ---- trial ----
  Widget _trial() {
    final showAreas = st.screenArg == 'areas';
    final fam = familyById(st.pr.family);
    Widget tab(String label, IconData icon, bool on, String arg) => ChunkyButton(
      onTap: () => act('trialtab', arg),
      style: on ? ChunkyStyle.gold : ChunkyStyle.cream,
      icon: icon,
      label: label,
      expand: true,
      fontSize: fsBtn * 0.9,
    );
    return _panel(
      [
        Row(
          children: [
            Expanded(child: tab('Karakter', Icons.face_rounded, !showAreas, 'characters')),
            const SizedBox(width: 8),
            Expanded(child: tab('Area', Icons.map_rounded, showAreas, 'areas')),
            const SizedBox(width: 8),
            _btn('Keluar', 'leavetrial', style: ChunkyStyle.danger, icon: Icons.logout_rounded, fs: fsBtn * 0.9),
          ],
        ),
        if (showAreas) ...[
          _p('Pilih area untuk langsung masuk.'),
          _autoGrid(150, 8, [
            for (final area in kAreaNames.entries)
              Builder(
                builder: (context) {
                  final on = st.area == area.key;
                  final preview = !kAreas.containsKey(area.key);
                  return ChunkyButton(
                    onTap: () => act('trialarea', area.key),
                    style: on ? ChunkyStyle.moss : ChunkyStyle.cream,
                    radius: 16,
                    expand: true,
                    minHeight: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    fontSize: 14,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          area.key,
                          style: body(11, color: on ? Colors.white70 : UI.inkSoft, weight: FontWeight.w900),
                        ),
                        Text(
                          area.value,
                          textAlign: TextAlign.center,
                          style: display(clampd(12.5, 3.4 * cq, 15), color: on ? Colors.white : UI.ink),
                        ),
                        if (preview)
                          Text(
                            'Pratinjau',
                            style: body(10.5, color: on ? Colors.white70 : UI.cap, weight: FontWeight.w900),
                          ),
                      ],
                    ),
                  );
                },
              ),
          ]),
        ] else ...[
          _autoGrid(96, 8, [
            for (final family in kFamilies)
              SizedBox(
                height: 78,
                child: _seedCard(
                  family,
                  fam.id == family.id,
                  () => act('trialfamily', family.id),
                  label: family.name.replaceFirst('Jamur ', ''),
                  fs: 11.5,
                ),
              ),
          ]),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var rank = 0; rank < fam.forms.length; rank++)
                RoundButton(
                  size: 38,
                  onTap: () => act('setform', rank),
                  style: st.pr.form == rank ? ChunkyStyle.gold : ChunkyStyle.cream,
                  child: st.pr.form == rank
                      ? GameText(
                          'E$rank',
                          size: 14,
                          color: Colors.white,
                          stroke: const Color(0xFF5C3A0C),
                          shadow: false,
                        )
                      : Text('E$rank', style: display(14)),
                ),
            ],
          ),
          Text(fam.forms[st.pr.form].name, textAlign: TextAlign.center, style: display(clampd(16, 4.6 * cq, 21))),
          Center(
            child: _btn('Lanjut Bermain', 'resume', style: ChunkyStyle.moss, icon: Icons.play_arrow_rounded),
          ),
        ],
      ],
      title: 'Mode Uji',
      ribbon: UI.goldDeep,
      onClose: () => act('resume'),
      maxW: 640,
      align: CrossAxisAlignment.stretch,
    );
  }

  // ---- kuncup ----
  Widget _kuncup() {
    final fam = familyById(st.pr.family);
    final cards = <Widget>[];
    for (int r = 0; r < fam.forms.length; r++) {
      final unlocked = r <= st.pr.rank;
      final on = r == st.pr.form;
      cards.add(
        ChunkyButton(
          onTap: unlocked ? () => act('setform', r) : null,
          style: on ? ChunkyStyle.gold : ChunkyStyle.cream,
          radius: 16,
          expand: true,
          minHeight: 0,
          fontSize: 14,
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 58,
                    child: unlocked
                        ? portrait(sp, fam, r, width: double.infinity, height: 58)
                        : Opacity(
                            opacity: 0.55,
                            child: ColorFiltered(colorFilter: kSilhouette, child: portrait(sp, fam, r, height: 58)),
                          ),
                  ),
                  const SizedBox(height: 2),
                  Text('E$r', style: display(12, color: on ? const Color(0xFF7A4A0C) : UI.inkSoft)),
                  Text(
                    unlocked ? fam.forms[r].name : '???',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: body(11.5, weight: FontWeight.w900, height: 1.1),
                  ),
                ],
              ),
              if (!unlocked) Positioned(right: 0, top: 0, child: SpriteIcon(sp, 'lock', size: 22)),
              if (on)
                const Positioned(left: 0, top: 0, child: Icon(Icons.check_circle_rounded, color: UI.moss, size: 20)),
            ],
          ),
        ),
      );
    }
    final cur = fam.forms[st.pr.form];
    return _panel(
      [
        _autoGrid(70, 8, cards),
        Inset(
          child: Row(
            children: [
              Medallion(size: 50, color: fam.color, child: portrait(sp, fam, st.pr.form)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(cur.name, style: display(clampd(15, 4.4 * cq, 20))),
                    const SizedBox(height: 2),
                    Text(cur.skill, style: body(fsBody * 0.95, color: UI.inkSoft, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      title: 'Kuncup Perubahan',
      ribbon: UI.moss,
      onClose: () => act('resume'),
      maxW: 680,
      align: CrossAxisAlignment.stretch,
    );
  }

  // ---- journal ----
  Widget _journal() {
    final pr = st.pr;
    final t = st.time;
    const ids = ['A01', 'A02', 'A03', 'A04', 'A05', 'A06', 'A07', 'A08', 'A09', 'A10', 'A12', 'A18'];
    final nodes = <Widget>[];
    for (final id in ids) {
      final visited = pr.visited[id] == true;
      final known = kAreas.containsKey(id);
      final soon = !visited && !known;
      final here = st.area == id;
      final textColor = here ? Colors.white : UI.ink;
      Widget n = Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          gradient: here
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA9C95A), Color(0xFF5D7A22)],
                )
              : visited
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFCF2), Color(0xFFEFDCB2)],
                )
              : null,
          color: visited || here ? null : const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: visited || here
              ? Border.all(color: here ? UI.gold : const Color(0xFFB89466), width: here ? 2.5 : 2)
              : null,
          boxShadow: here
              ? [
                  BoxShadow(
                    color: UI.mossLight.withValues(alpha: 0.4 + 0.25 * math.sin(t * 4)),
                    blurRadius: 12,
                    spreadRadius: 2,
                  ),
                ]
              : visited
              ? const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 3), blurRadius: 2)]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    id,
                    style: body(11, color: here ? Colors.white70 : UI.inkSoft, weight: FontWeight.w900),
                  ),
                ),
                if (pr.checkpoint.area == id) SpriteIcon(sp, 'checkpoint', sheet: 'REGIONAL_ICONS', size: 17),
                if (here)
                  Transform.translate(
                    offset: Offset(0, -3 * math.sin(t * 5).abs()),
                    child: SpriteIcon(sp, 'location', sheet: 'REGIONAL_ICONS', size: 19),
                  ),
                if (soon) Icon(Icons.lock_rounded, size: 14, color: UI.inkSoft.withValues(alpha: 0.8)),
              ],
            ),
            const SizedBox(height: 2),
            Text(kAreaNames[id]!, style: display(13.5, color: textColor, height: 1.1)),
          ],
        ),
      );
      if (!visited && !here) n = CustomPaint(foregroundPainter: DashedRRect(const Color(0xFF9C7A4C)), child: n);
      if (soon) n = Opacity(opacity: 0.55, child: n);
      nodes.add(n);
    }
    final chipFs = clampd(12, 3.4 * cq, 15);
    return _panel(
      [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            StatChip(
              icon: SpriteIcon(sp, 'serbuk', sheet: 'OBJECTS_B', size: chipFs * 1.5),
              text: '${pr.serbuk}',
              size: chipFs,
            ),
            StatChip(
              icon: SpriteIcon(sp, 'chest_closed', sheet: 'OBJECTS_A', size: chipFs * 1.5),
              text: '${pr.chests.length}/40',
              size: chipFs,
            ),
            StatChip(
              icon: SpriteIcon(sp, 'cap_daun', sheet: 'OBJECTS_B', size: chipFs * 1.5),
              text: '${pr.caps.length}/3',
              size: chipFs,
            ),
            StatChip(
              icon: Icon(Icons.auto_awesome_rounded, color: UI.gold, size: chipFs * 1.3),
              text: 'E${pr.rank}',
              size: chipFs,
            ),
          ],
        ),
        _autoGrid(110, 8, nodes),
        Inset(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.flag_rounded, color: UI.cap, size: clampd(20, 5.5 * cq, 28)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Kicker('Tujuan saat ini', color: UI.cap, size: 11),
                    const SizedBox(height: 2),
                    Text(st.goal, style: body(fsBody, weight: FontWeight.w800)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      title: 'Peta & Jurnal',
      ribbon: const Color(0xFF3F8CA0),
      onClose: () => act('resume'),
      maxW: 620,
      align: CrossAxisAlignment.stretch,
    );
  }

  // ---- dialog ----
  Widget _dialog(String name, String text) {
    final t = st.time;
    final elapsed = t - game.screenOpenedAt;
    final shown = (elapsed * 50).floor().clamp(0, text.length);
    final done = shown >= text.length;
    final npc = _npcSprite[name];
    final ps = clampd(64, 19 * cq, 108);
    final tagFs = clampd(13, 3.8 * cq, 18);
    final fs = clampd(14, 4 * cq, 19);
    final panel = GamePanel(
      unit: cq,
      maxWidth: 640,
      scroll: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (npc != null) SizedBox(width: ps * 0.5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: tagFs * 0.6),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: text.substring(0, shown)),
                      TextSpan(
                        text: text.substring(shown),
                        style: const TextStyle(color: Colors.transparent),
                      ),
                    ],
                  ),
                  style: body(fs, weight: FontWeight.w700, height: 1.4),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: done
                      ? Transform.translate(
                          offset: Offset(0, 3 * math.sin(t * 6)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Ketuk',
                                style: body(12, color: UI.inkSoft, weight: FontWeight.w900),
                              ),
                              const Icon(Icons.arrow_drop_down_circle_rounded, color: UI.moss, size: 22),
                            ],
                          ),
                        )
                      : Text('Ketuk untuk lewati', style: body(12, color: UI.inkSoft.withValues(alpha: 0.7))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: clampd(0, 4 * frame.height / 100, 40)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: EdgeInsets.only(left: npc != null ? ps * 0.45 : 0, top: tagFs * 1.2),
              child: panel,
            ),
            if (npc != null)
              Positioned(
                left: 0,
                bottom: 4,
                child: Transform.translate(
                  offset: Offset(0, math.sin(t * 2.2) * 2),
                  child: Medallion(
                    size: ps,
                    color: UI.mossLight,
                    child: SpriteIcon(sp, npc, sheet: 'NPCS', size: ps),
                  ),
                ),
              ),
            Positioned(
              left: npc != null ? ps * 0.45 + ps * 0.55 : 16,
              top: 0,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: tagFs * 0.8, vertical: tagFs * 0.25),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFA9C95A), Color(0xFF55721C)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF243209), width: 2.5),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(0, 3), blurRadius: 3)],
                ),
                child: GameText(name, size: tagFs, color: Colors.white, stroke: const Color(0xFF243209), shadow: false),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- evolve ----
  Widget _evolve(int rank) {
    final fam = familyById(st.pr.family);
    final f = fam.forms[rank];
    final t = st.time;
    final previewH = wide ? frame.height * 0.42 : frame.height * 0.3;
    final art = SizedBox(
      height: previewH,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: RayBurst(t, color: fam.color, rays: 12, opacity: 0.8)),
          ),
          Positioned.fill(
            child: Entrance(
              key: ValueKey('evo$rank'),
              fromScale: 0.3,
              durationMs: 900,
              curve: Curves.elasticOut,
              child: _formPreview(fam, rank, 'EVOLVE', t - game.screenOpenedAt, previewH),
            ),
          ),
        ],
      ),
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Kicker('Wujud baru terbuka · E$rank', color: UI.moss),
        const SizedBox(height: 4),
        GameText(
          f.name,
          size: clampd(22, 7 * cq, 36),
          color: Colors.white,
          stroke: Color.lerp(fam.color, Colors.black, 0.6)!,
        ),
        const SizedBox(height: 10),
        Inset(
          child: Text(
            f.skill,
            textAlign: TextAlign.center,
            style: body(fsBody, color: UI.inkSoft),
          ),
        ),
        const SizedBox(height: 10),
        StatChip(
          icon: SpriteIcon(sp, 'heart', size: fsBody * 1.5),
          text: 'HP maks ${100 + rank * 10}',
          size: fsBody,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(flex: 4, child: _btn('Nanti', 'evolater', expand: true)),
            const SizedBox(width: 10),
            Expanded(
              flex: 6,
              child: _btn(
                'Pakai Sekarang',
                'evonow',
                arg: rank,
                style: ChunkyStyle.moss,
                icon: Icons.auto_awesome_rounded,
                expand: true,
              ),
            ),
          ],
        ),
      ],
    );
    return GamePanel(
      title: 'Evolusi!',
      ribbon: UI.goldDeep,
      maxWidth: wide ? 680 : 420,
      unit: cq,
      child: _split(art, info),
    );
  }

  // ---- dead ----
  Widget _dead() {
    final fam = familyById(st.pr.family);
    final t = st.time;
    return _panel(
      [
        SizedBox(
          height: clampd(70, 22 * cq, 110),
          child: Transform.rotate(
            angle: -0.35 + math.sin(t * 1.5) * 0.04,
            child: Opacity(
              opacity: 0.85,
              child: ColorFiltered(colorFilter: kGrayscale, child: portrait(sp, fam, st.pr.form)),
            ),
          ),
        ),
        _p('Sporamu tersebar… tapi akar selalu tumbuh kembali.', color: UI.ink, weight: FontWeight.w800),
        _p('Kembali ke checkpoint dengan HP penuh.'),
        _btn(
          'Coba Lagi',
          'respawn',
          style: ChunkyStyle.moss,
          icon: Icons.refresh_rounded,
          expand: true,
          fs: fsBtn * 1.1,
        ),
      ],
      title: 'Kamu Layu…',
      ribbon: const Color(0xFF6B5A7A),
      maxW: 380,
    );
  }

  // ---- victory ----
  Widget _victory() {
    final t = st.time;
    final artH = wide ? frame.height * 0.4 : clampd(110, 32 * cq, 160);
    final art = SizedBox(
      height: artH,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: RayBurst(t, color: UI.mossLight, rays: 12, opacity: 0.85)),
          ),
          Center(
            child: Entrance(
              key: const ValueKey('cap'),
              fromScale: 0.2,
              durationMs: 900,
              curve: Curves.elasticOut,
              child: Transform.rotate(
                angle: math.sin(t * 2) * 0.08,
                child: SpriteIcon(sp, 'cap_daun', sheet: 'OBJECTS_B', size: artH * 0.8),
              ),
            ),
          ),
        ],
      ),
    );
    final info = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Kicker('Cap pertama didapat'),
        const SizedBox(height: 4),
        GameText('Cap Daun', size: clampd(22, 7 * cq, 36), color: Colors.white, stroke: const Color(0xFF2E4A10)),
        const SizedBox(height: 10),
        Inset(
          child: Text(
            'Penjaga Ranting sadar kembali: "Luruh menutup aliran untuk menahan Layu… tapi Layu memakan segelnya dari dalam."',
            textAlign: TextAlign.center,
            style: body(fsBody * 0.95, color: UI.inkSoft).copyWith(fontStyle: FontStyle.italic),
          ),
        ),
        const SizedBox(height: 8),
        _p('Lift Kanopi aktif · jalan pulang ke Sarang Tunggul', color: UI.ink, weight: FontWeight.w900),
        const SizedBox(height: 12),
        _btn('Lanjut', 'next', style: ChunkyStyle.moss, icon: Icons.arrow_forward_rounded, expand: true),
      ],
    );
    return GamePanel(
      title: 'Kemenangan!',
      ribbon: UI.goldDeep,
      maxWidth: wide ? 700 : 460,
      unit: cq,
      child: _split(art, info),
    );
  }
}

class _Logo extends StatelessWidget {
  final double size;
  const _Logo({required this.size});
  @override
  Widget build(BuildContext context) {
    Widget word(String t, double s, Color fill) =>
        GameText(t, size: s, color: fill, strokeWidth: 0.24, stroke: const Color(0xFF2A1808));
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        word('Spore', size, const Color(0xFFFFF4D9)),
        word('hollow', size, UI.gold),
      ],
    );
  }
}
