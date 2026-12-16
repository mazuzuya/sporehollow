// Shared look of the Sporehollow interface: palette, outlined game text,
// chunky 3D buttons, wooden popup panels with ribbons, and the small animated
// effects (floating spores, light rays, pop-in) used by the HUD and screens.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ---------- palette ----------
class UI {
  static const night = Color(0xFF151D0D);
  static const forest = Color(0xFF26331A);
  static const moss = Color(0xFF6F8A2E);
  static const mossLight = Color(0xFFA9C95A);
  static const spore = Color(0xFFD7F78F);
  static const gold = Color(0xFFF5CF6B);
  static const goldDeep = Color(0xFFC08F32);
  static const cream = Color(0xFFFFF6E2);
  static const parch = Color(0xFFF6E7C6);
  static const parchDeep = Color(0xFFE7CC97);
  static const ink = Color(0xFF3D2412);
  static const inkSoft = Color(0xFF7A5634);
  static const wood = Color(0xFF7A4D26);
  static const woodDark = Color(0xFF3A210D);
  static const cap = Color(0xFFE5543A);
  static const capDeep = Color(0xFF9B2A18);
  static const dew = Color(0xFF63CBE6);
  static const plum = Color(0xFF8A5BB8);
}

TextStyle _lilita(double size, double height, double spacing) =>
    GoogleFonts.lilitaOne(fontSize: size, height: height, letterSpacing: spacing);

/// Chunky display face (titles, buttons, numbers).
TextStyle display(double size, {Color color = UI.ink, double height = 1.1, double spacing = 0.3}) =>
    _lilita(size, height, spacing).copyWith(color: color);

/// Readable body face.
TextStyle body(double size, {Color color = UI.ink, FontWeight weight = FontWeight.w700, double height = 1.35}) =>
    GoogleFonts.nunito(fontSize: size, fontWeight: weight, color: color, height: height);

double clampd(double lo, double v, double hi) => math.max(lo, math.min(hi, v));

const ColorFilter kGrayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// grayscale(0.8) brightness(0.85)
const ColorFilter kDimmed = ColorFilter.matrix(<double>[
  0.85 * (0.2 + 0.8 * 0.2126), 0.85 * 0.8 * 0.7152, 0.85 * 0.8 * 0.0722, 0, 0, //
  0.85 * 0.8 * 0.2126, 0.85 * (0.2 + 0.8 * 0.7152), 0.85 * 0.8 * 0.0722, 0, 0, //
  0.85 * 0.8 * 0.2126, 0.85 * 0.8 * 0.7152, 0.85 * (0.2 + 0.8 * 0.0722), 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Dark silhouette for locked forms.
const ColorFilter kSilhouette = ColorFilter.mode(Color(0xFF3A2A1A), BlendMode.srcIn);

// ---------- outlined text ----------
class GameText extends StatelessWidget {
  final String text;
  final double size;
  final Color color;
  final Color stroke;
  final double strokeWidth; // fraction of font size
  final bool shadow;
  final TextAlign align;
  final double height;
  final int? maxLines;
  const GameText(
    this.text, {
    super.key,
    required this.size,
    this.color = UI.cream,
    this.stroke = UI.ink,
    this.strokeWidth = 0.2,
    this.shadow = true,
    this.align = TextAlign.center,
    this.height = 1.1,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final base = _lilita(size, height, 0.4);
    Paint outline(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * strokeWidth
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    Text t(TextStyle s) => Text(
      text,
      textAlign: align,
      style: s,
      maxLines: maxLines,
      overflow: maxLines != null ? TextOverflow.ellipsis : null,
    );
    return Stack(
      children: [
        if (shadow)
          Transform.translate(
            offset: Offset(0, size * 0.09),
            child: t(base.copyWith(foreground: outline(stroke.withValues(alpha: 0.5)))),
          ),
        t(base.copyWith(foreground: outline(stroke))),
        t(base.copyWith(color: color)),
      ],
    );
  }
}

// ---------- chunky 3D buttons ----------
class ChunkyStyle {
  final Color top, bottom, lip, outline, text;
  final bool strokeText;
  const ChunkyStyle(this.top, this.bottom, this.lip, this.outline, this.text, {this.strokeText = true});

  static const moss = ChunkyStyle(
    Color(0xFFC8E77A),
    Color(0xFF6C8C27),
    Color(0xFF3F5716),
    Color(0xFF243209),
    Colors.white,
  );
  static const gold = ChunkyStyle(
    Color(0xFFFFEBA3),
    Color(0xFFE8A63A),
    Color(0xFF9C651B),
    Color(0xFF5C3A0C),
    Colors.white,
  );
  static const cream = ChunkyStyle(
    Color(0xFFFFFCF2),
    Color(0xFFEBD3A2),
    Color(0xFFBF9759),
    Color(0xFF6E4B28),
    UI.ink,
    strokeText: false,
  );
  static const danger = ChunkyStyle(
    Color(0xFFFFA88E),
    Color(0xFFD9452F),
    Color(0xFF8E2616),
    Color(0xFF55130A),
    Colors.white,
  );
  static const dark = ChunkyStyle(Color(0xFF5E7040), Color(0xFF34431F), Color(0xFF1C2610), Color(0xFF0E1508), UI.cream);
  static const sky = ChunkyStyle(
    Color(0xFFC2F1FC),
    Color(0xFF3FA8CF),
    Color(0xFF1F6A8A),
    Color(0xFF0F3A4D),
    Colors.white,
  );
  static const plum = ChunkyStyle(
    Color(0xFFD9B8F0),
    Color(0xFF7A55A0),
    Color(0xFF4A2E66),
    Color(0xFF2A173D),
    Colors.white,
  );

  static ChunkyStyle tint(Color c) => ChunkyStyle(
    Color.lerp(c, Colors.white, 0.5)!,
    c,
    Color.lerp(c, Colors.black, 0.42)!,
    Color.lerp(c, Colors.black, 0.68)!,
    Colors.white,
  );
}

class ChunkyButton extends StatefulWidget {
  final VoidCallback? onTap;
  final ChunkyStyle style;
  final String? label;
  final IconData? icon;
  final Widget? leading;
  final Widget? child;
  final double fontSize;
  final double radius;
  final bool expand;
  final double minHeight;
  final EdgeInsets? padding;

  /// Fire on pointer-down (action buttons) instead of on tap-up (menus).
  final bool instant;
  const ChunkyButton({
    super.key,
    required this.onTap,
    this.style = ChunkyStyle.cream,
    this.label,
    this.icon,
    this.leading,
    this.child,
    this.fontSize = 17,
    this.radius = 999,
    this.expand = false,
    this.minHeight = 46,
    this.padding,
    this.instant = false,
  });

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = w.style;
    final fs = w.fontSize;
    final depth = clampd(3, fs * 0.3, 7);
    final r = w.radius;
    final enabled = w.onTap != null;

    Widget content =
        w.child ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (w.leading != null) ...[w.leading!, if (w.label != null) SizedBox(width: fs * 0.4)],
            if (w.icon != null) ...[
              Icon(
                w.icon,
                size: fs * 1.25,
                color: s.text,
                shadows: s.strokeText ? [Shadow(color: s.outline, offset: const Offset(0, 1.6))] : null,
              ),
              if (w.label != null) SizedBox(width: fs * 0.35),
            ],
            if (w.label != null)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: s.strokeText
                      ? GameText(
                          w.label!,
                          size: fs,
                          color: s.text,
                          stroke: s.outline,
                          strokeWidth: 0.2,
                          shadow: false,
                          maxLines: 1,
                        )
                      : Text(
                          w.label!,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: display(fs, color: s.text),
                        ),
                ),
              ),
          ],
        );
    if (w.expand) content = Center(heightFactor: 1, child: content);

    final face = Stack(
      children: [
        Container(
          constraints: BoxConstraints(minHeight: math.max(0, w.minHeight - depth - 5)),
          padding: w.padding ?? EdgeInsets.symmetric(horizontal: fs * 1.05, vertical: fs * 0.4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [s.top, s.bottom],
            ),
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
        // glossy highlight
        Positioned(
          left: 0,
          right: 0,
          top: 2,
          child: IgnorePointer(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.84,
                child: Container(
                  height: clampd(6, fs * 0.55, 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    Widget btn = AnimatedScale(
      scale: _down ? 0.96 : 1,
      duration: const Duration(milliseconds: 90),
      child: Container(
        margin: EdgeInsets.only(top: _down ? depth * 0.75 : 0),
        padding: EdgeInsets.only(bottom: _down ? depth * 0.25 : depth),
        decoration: BoxDecoration(
          color: s.lip,
          borderRadius: BorderRadius.circular(r),
          border: Border.all(color: s.outline, width: 2.5),
          boxShadow: [
            BoxShadow(color: const Color(0x66000000), blurRadius: _down ? 2 : 6, offset: Offset(0, _down ? 1 : 4)),
          ],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(math.max(0, r - 2.5)), child: face),
      ),
    );

    if (!enabled) {
      btn = Opacity(
        opacity: 0.6,
        child: ColorFiltered(colorFilter: kDimmed, child: btn),
      );
    }
    if (w.expand) btn = SizedBox(width: double.infinity, child: btn);
    if (!enabled) return btn;

    if (w.instant) {
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          _set(true);
          HapticFeedback.lightImpact();
          w.onTap!();
        },
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: btn,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: () {
        HapticFeedback.selectionClick();
        w.onTap!();
      },
      child: btn,
    );
  }
}

/// Small round chunky button holding an icon or widget.
class RoundButton extends StatelessWidget {
  final double size;
  final VoidCallback? onTap;
  final ChunkyStyle style;
  final IconData? icon;
  final Widget? child;
  const RoundButton({
    super.key,
    required this.size,
    required this.onTap,
    this.style = ChunkyStyle.cream,
    this.icon,
    this.child,
  });

  @override
  Widget build(BuildContext context) => ChunkyButton(
    onTap: onTap,
    style: style,
    padding: EdgeInsets.zero,
    minHeight: 0,
    fontSize: size * 0.34,
    child: SizedBox(
      width: size,
      height: size,
      child: Center(
        child:
            child ??
            Icon(
              icon,
              size: size * 0.6,
              color: style.text,
              shadows: style.strokeText ? [Shadow(color: style.outline, offset: const Offset(0, 1.6))] : null,
            ),
      ),
    ),
  );
}

// ---------- ribbon ----------
class Ribbon extends StatelessWidget {
  final String text;
  final double fontSize;
  final Color color;
  const Ribbon(this.text, {super.key, required this.fontSize, this.color = UI.cap});

  @override
  Widget build(BuildContext context) {
    final h = fontSize * 2.15;
    final tail = h * 0.55;
    return SizedBox(
      height: h,
      child: CustomPaint(
        painter: _RibbonPainter(color),
        child: Padding(
          padding: EdgeInsets.fromLTRB(tail + h * 0.45, 0, tail + h * 0.45, h * 0.2),
          child: Center(
            widthFactor: 1,
            child: GameText(
              text,
              size: fontSize,
              color: Colors.white,
              stroke: Color.lerp(color, Colors.black, 0.6)!,
              strokeWidth: 0.22,
              maxLines: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  final Color color;
  _RibbonPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = h * 0.55;
    final band = h * 0.8;
    final fold = h * 0.28;
    final dark = Color.lerp(color, Colors.black, 0.35)!;
    final darker = Color.lerp(color, Colors.black, 0.6)!;
    final outline = Paint()
      ..color = darker
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;

    for (final flip in [false, true]) {
      double x(double v) => flip ? w - v : v;
      final tailPath = Path()
        ..moveTo(x(0), h * 0.2)
        ..lineTo(x(t + fold), h * 0.2)
        ..lineTo(x(t + fold), h)
        ..lineTo(x(0), h)
        ..lineTo(x(t * 0.5), h * 0.6)
        ..close();
      canvas.drawPath(tailPath, Paint()..color = dark);
      canvas.drawPath(tailPath, outline);
      final foldPath = Path()
        ..moveTo(x(t), band)
        ..lineTo(x(t + fold), band)
        ..lineTo(x(t + fold), h)
        ..close();
      canvas.drawPath(foldPath, Paint()..color = darker);
    }
    final main = RRect.fromRectAndRadius(Rect.fromLTRB(t, 0, w - t, band), Radius.circular(h * 0.12));
    canvas.drawRRect(
      main,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, 0.25)!, color],
        ).createShader(main.outerRect),
    );
    canvas.drawRRect(main, outline);
    // stitch line
    final stitch = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1.4;
    for (double sx = t + 6; sx < w - t - 6; sx += 7) {
      canvas.drawLine(Offset(sx, band * 0.14), Offset(sx + 3.5, band * 0.14), stitch);
      canvas.drawLine(Offset(sx, band * 0.86), Offset(sx + 3.5, band * 0.86), stitch);
    }
  }

  @override
  bool shouldRepaint(covariant _RibbonPainter old) => old.color != color;
}

// ---------- popup panel ----------
class GamePanel extends StatelessWidget {
  final String? title;
  final Color ribbon;
  final VoidCallback? onClose;
  final Widget child;
  final double maxWidth;
  final double unit; // cq
  final bool scroll;
  const GamePanel({
    super.key,
    this.title,
    this.ribbon = UI.cap,
    this.onClose,
    required this.child,
    this.maxWidth = 400,
    required this.unit,
    this.scroll = true,
  });

  @override
  Widget build(BuildContext context) {
    final rfs = clampd(16, 4.8 * unit, 26);
    final rh = rfs * 2.15;
    final pad = clampd(12, 3.4 * unit, 22);
    final closeSize = clampd(30, 8.5 * unit, 40);
    final top = title != null ? rh * 0.5 : (onClose != null ? closeSize * 0.4 : 0.0);
    Widget inner = Padding(
      padding: EdgeInsets.fromLTRB(pad, title != null ? rh * 0.55 + pad * 0.4 : pad, pad, pad),
      child: child,
    );
    if (scroll) inner = SingleChildScrollView(child: inner);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF9A6534), Color(0xFF5E3818)],
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: UI.woodDark, width: 3),
                boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 26, offset: Offset(0, 12))],
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: UI.gold, width: 2),
                  gradient: const RadialGradient(
                    center: Alignment(0, -0.7),
                    radius: 1.3,
                    colors: [Color(0xFFFFFAEC), UI.parch, UI.parchDeep],
                    stops: [0, 0.55, 1],
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(child: CustomPaint(painter: _SporeDots())),
                      ),
                      inner,
                    ],
                  ),
                ),
              ),
            ),
            // corner rivets
            for (final a in const [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: a,
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: _Rivet(size: clampd(7, 2 * unit, 10)),
                    ),
                  ),
                ),
              ),
            if (title != null)
              Positioned(
                top: -rh * 0.5,
                left: 0,
                right: 0,
                child: Center(
                  child: Ribbon(title!, fontSize: rfs, color: ribbon),
                ),
              ),
            if (onClose != null)
              Positioned(
                top: -closeSize * 0.4,
                right: -closeSize * 0.25,
                child: RoundButton(
                  size: closeSize,
                  onTap: onClose,
                  style: ChunkyStyle.danger,
                  icon: Icons.close_rounded,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Rivet extends StatelessWidget {
  final double size;
  const _Rivet({required this.size});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(center: Alignment(-0.3, -0.4), colors: [Color(0xFFFFF1B8), UI.goldDeep]),
      boxShadow: [BoxShadow(color: Color(0x66000000), offset: Offset(0, 1))],
    ),
  );
}

class _SporeDots extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final p = Paint()..color = const Color(0x14A07A3A);
    final n = (size.width * size.height / 1800).clamp(10, 140).toInt();
    for (int i = 0; i < n; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        1 + rnd.nextDouble() * 2.6,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Recessed parchment box for descriptions, goals and previews.
class Inset extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const Inset({super.key, required this.child, this.padding = const EdgeInsets.all(10), this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? const Color(0xFFEBD3A5),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0x55603A14), width: 1.5),
      gradient: color != null
          ? null
          : const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFE0C38E), Color(0xFFF1DDB4)],
              stops: [0, 0.35],
            ),
    ),
    child: child,
  );
}

/// Small uppercase label.
class Kicker extends StatelessWidget {
  final String text;
  final Color color;
  final double size;
  const Kicker(this.text, {super.key, this.color = UI.moss, this.size = 12});
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    textAlign: TextAlign.center,
    style: body(size, color: color, weight: FontWeight.w900).copyWith(letterSpacing: 1.2),
  );
}

/// Dark pill with a gold rim (stats, counts).
class StatChip extends StatelessWidget {
  final Widget icon;
  final String text;
  final double size;
  const StatChip({super.key, required this.icon, required this.text, this.size = 15});
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(size * 0.35, size * 0.22, size * 0.8, size * 0.22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF4E3720), Color(0xFF2E1E0E)],
      ),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: UI.gold, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x55000000), offset: Offset(0, 3), blurRadius: 3)],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        SizedBox(width: size * 0.35),
        GameText(text, size: size, color: UI.cream, stroke: const Color(0xFF1E1208), shadow: false),
      ],
    ),
  );
}

/// Round portrait frame with a gold ring and optional rank badge.
class Medallion extends StatelessWidget {
  final double size;
  final Color color;
  final Widget child;
  final String? badge;
  final Color ring;
  const Medallion({
    super.key,
    required this.size,
    required this.color,
    required this.child,
    this.badge,
    this.ring = UI.gold,
  });
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: EdgeInsets.all(size * 0.06),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(ring, Colors.white, 0.5)!, ring, Color.lerp(ring, Colors.black, 0.35)!],
              ),
              border: Border.all(color: UI.woodDark, width: 2),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 3))],
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(0, -0.3),
                  colors: [Color.lerp(color, Colors.white, 0.55)!, Color.lerp(color, Colors.black, 0.35)!],
                ),
              ),
              child: ClipOval(
                child: Padding(padding: EdgeInsets.all(size * 0.06), child: child),
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: -size * 0.14,
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: size * 0.1, vertical: size * 0.01),
                  decoration: BoxDecoration(
                    color: UI.woodDark,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: UI.gold, width: 1.6),
                  ),
                  child: GameText(
                    badge!,
                    size: clampd(10, size * 0.22, 16),
                    color: UI.gold,
                    shadow: false,
                    strokeWidth: 0.12,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- entrance animation ----------
/// Scales + fades + slides its child in once (replays when its key changes).
class Entrance extends StatelessWidget {
  final Widget child;
  final int delayMs;
  final int durationMs;
  final double fromScale;
  final Offset fromOffset;
  final Curve curve;
  const Entrance({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.durationMs = 420,
    this.fromScale = 0.6,
    this.fromOffset = Offset.zero,
    this.curve = Curves.easeOutBack,
  });

  @override
  Widget build(BuildContext context) {
    final total = delayMs + durationMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (context, t, ch) {
        final local = ((t * total - delayMs) / durationMs).clamp(0.0, 1.0);
        final k = curve.transform(local);
        final op = Curves.easeOut.transform((local * 1.6).clamp(0.0, 1.0));
        return Opacity(
          opacity: op,
          child: Transform.translate(
            offset: fromOffset * (1 - k),
            child: Transform.scale(scale: fromScale + (1 - fromScale) * k, child: ch),
          ),
        );
      },
      child: child,
    );
  }
}

// ---------- painters ----------
/// Floating glowing spores drifting upwards.
class SporeField extends CustomPainter {
  final double time;
  final int count;
  final Color color;
  final double speed;
  SporeField(this.time, {this.count = 28, this.color = UI.spore, this.speed = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final core = Paint();
    for (int i = 0; i < count; i++) {
      final a = _hash(i * 3.17);
      final b = _hash(i * 7.31 + 1);
      final c = _hash(i * 1.93 + 2);
      final v = (0.025 + 0.05 * b) * speed;
      final prog = (time * v + a) % 1.0;
      final y = size.height * (1.08 - prog * 1.16);
      final x = size.width * c + math.sin(time * (0.6 + b) + i) * 16;
      final r = 1.2 + 2.4 * _hash(i * 5.7 + 3);
      final fade = math.sin(prog * math.pi);
      final tw = 0.65 + 0.35 * math.sin(time * 3 + i * 1.7);
      glow.color = color.withValues(alpha: 0.45 * fade * tw);
      core.color = Color.lerp(color, Colors.white, 0.6)!.withValues(alpha: 0.9 * fade * tw);
      canvas.drawCircle(Offset(x, y), r * 2.6, glow);
      canvas.drawCircle(Offset(x, y), r * 0.7, core);
    }
  }

  static double _hash(double n) {
    final s = math.sin(n * 12.9898) * 43758.5453;
    return s - s.floorToDouble();
  }

  @override
  bool shouldRepaint(covariant SporeField old) => old.time != time;
}

/// Rotating light rays (evolve / victory / logo glow).
class RayBurst extends CustomPainter {
  final double time;
  final Color color;
  final int rays;
  final double opacity;
  RayBurst(this.time, {this.color = UI.gold, this.rays = 14, this.opacity = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.5;
    final rect = Rect.fromCircle(center: c, radius: r);
    final shader = RadialGradient(
      colors: [
        color.withValues(alpha: 0.75 * opacity),
        color.withValues(alpha: 0.25 * opacity),
        color.withValues(alpha: 0),
      ],
      stops: const [0, 0.45, 1],
    ).createShader(rect);
    final p = Paint()..shader = shader;
    final rot = time * 0.35;
    final half = math.pi / rays * 0.55;
    for (int i = 0; i < rays; i++) {
      final a = rot + i * 2 * math.pi / rays;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - half) * r, c.dy + math.sin(a - half) * r)
        ..lineTo(c.dx + math.cos(a + half) * r, c.dy + math.sin(a + half) * r)
        ..close();
      canvas.drawPath(path, p);
    }
    canvas.drawCircle(
      c,
      r * 0.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.7 * opacity),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r * 0.45)),
    );
  }

  @override
  bool shouldRepaint(covariant RayBurst old) => old.time != time || old.color != color || old.opacity != opacity;
}

/// Round action button face drawn in one pass: lip, face, gloss, optional
/// amanita spots, cooldown pie and charge ring.
class PadButtonPainter extends CustomPainter {
  final ChunkyStyle style;
  final bool pressed;
  final double cooldown; // remaining 0..1
  final double ring; // progress 0..1 (0 = none)
  final bool amanita;
  final Color ringColor;
  PadButtonPainter({
    required this.style,
    required this.pressed,
    this.cooldown = 0,
    this.ring = 0,
    this.amanita = false,
    this.ringColor = UI.gold,
  });

  static double depthFor(double size) => size * 0.075;

  @override
  void paint(Canvas canvas, Size size) {
    final depth = depthFor(size.width);
    final r = (size.width - depth) / 2;
    final cx = size.width / 2;
    final lipC = Offset(cx, r + depth);
    final faceC = Offset(cx, r + (pressed ? depth * 0.8 : 0));
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, r * 0.06)
      ..color = style.outline;

    if (!pressed) {
      canvas.drawCircle(
        lipC.translate(0, 3),
        r,
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawCircle(lipC, r - 1, Paint()..color = style.lip);
    canvas.drawCircle(lipC, r - 1, outline);

    final faceRect = Rect.fromCircle(center: faceC, radius: r - 1);
    canvas.drawCircle(
      faceC,
      r - 1,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.25, -0.45),
          radius: 1.05,
          colors: [style.top, style.bottom],
        ).createShader(faceRect),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(faceRect));
    if (amanita) {
      final spot = Paint()..color = const Color(0xB3FFF8EA);
      const spots = [
        [-2.45, 0.80, 0.13],
        [-1.75, 0.84, 0.09],
        [-0.85, 0.82, 0.12],
        [-0.15, 0.85, 0.08],
        [0.75, 0.82, 0.11],
        [1.55, 0.85, 0.08],
        [2.35, 0.82, 0.12],
        [3.05, 0.85, 0.08],
      ];
      for (final s in spots) {
        final o = faceC + Offset(math.cos(s[0]) * r * s[1], math.sin(s[0]) * r * s[1]);
        canvas.drawOval(Rect.fromCenter(center: o, width: r * s[2] * 2.2, height: r * s[2] * 1.8), spot);
      }
    }
    // gloss
    final gloss = Rect.fromCenter(center: faceC.translate(-r * 0.05, -r * 0.52), width: r * 1.2, height: r * 0.62);
    canvas.drawOval(
      gloss,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.6), Colors.white.withValues(alpha: 0)],
        ).createShader(gloss),
    );
    if (cooldown > 0) {
      canvas.drawArc(
        faceRect.inflate(2),
        -math.pi / 2,
        cooldown * 2 * math.pi,
        true,
        Paint()..color = const Color(0x9914100A),
      );
    }
    canvas.restore();
    canvas.drawCircle(faceC, r - 1, outline);

    if (ring > 0 && ring < 1) {
      final rr = Rect.fromCircle(center: faceC, radius: r - outline.strokeWidth * 1.6);
      final w = math.max(3.0, r * 0.11);
      canvas.drawArc(
        rr,
        0,
        2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..color = const Color(0x66000000),
      );
      canvas.drawArc(
        rr,
        -math.pi / 2,
        ring * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..color = ringColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PadButtonPainter old) =>
      old.pressed != pressed || old.cooldown != cooldown || old.ring != ring || old.style != style;
}

/// Virtual stick: dark glass base with a mushroom-cap knob.
class JoystickPainter extends CustomPainter {
  final Offset knob;
  final bool active;
  JoystickPainter(this.knob, this.active);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0x33101A08), Color.fromRGBO(16, 26, 8, active ? 0.6 : 0.42)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      c,
      r - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = UI.cream.withValues(alpha: active ? 0.85 : 0.6),
    );
    canvas.drawCircle(
      c,
      r * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = UI.cream.withValues(alpha: 0.18),
    );
    // chevrons
    final chev = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = UI.cream.withValues(alpha: 0.55);
    for (int i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final d = Offset(math.cos(a), math.sin(a));
      final n = Offset(-d.dy, d.dx);
      final tip = c + d * (r * 0.86);
      final back = c + d * (r * 0.74);
      canvas.drawPath(
        Path()
          ..moveTo((back + n * r * 0.09).dx, (back + n * r * 0.09).dy)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo((back - n * r * 0.09).dx, (back - n * r * 0.09).dy),
        chev,
      );
    }
    // direction glow
    final len = knob.distance;
    if (active && len > 4) {
      final a = math.atan2(knob.dy, knob.dx);
      final strength = (len / (r * 0.42)).clamp(0.0, 1.0);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 3),
        a - 0.65,
        1.3,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..color = UI.spore.withValues(alpha: 0.85 * strength)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    // knob = mushroom cap from above
    final kc = c + knob;
    final kr = r * 0.44;
    canvas.drawCircle(
      kc.translate(0, 4),
      kr,
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final kRect = Rect.fromCircle(center: kc, radius: kr);
    canvas.drawCircle(
      kc,
      kr,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFF8A6E), UI.cap, UI.capDeep],
          stops: [0, 0.55, 1],
        ).createShader(kRect),
    );
    final spot = Paint()..color = const Color(0xF2FFF6E4);
    const spots = [
      [0.0, 0.0, 0.2],
      [-2.2, 0.58, 0.14],
      [-0.6, 0.62, 0.12],
      [0.9, 0.6, 0.15],
      [2.4, 0.6, 0.11],
    ];
    for (final s in spots) {
      final o = kc + Offset(math.cos(s[0]) * kr * s[1], math.sin(s[0]) * kr * s[1]);
      canvas.drawCircle(o, kr * s[2], spot);
    }
    canvas.drawCircle(
      kc,
      kr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFF5E1A0E),
    );
    final gl = Rect.fromCenter(center: kc.translate(-kr * 0.15, -kr * 0.5), width: kr * 1.1, height: kr * 0.55);
    canvas.drawOval(
      gl,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)],
        ).createShader(gl),
    );
  }

  @override
  bool shouldRepaint(covariant JoystickPainter old) => old.knob != knob || old.active != active;
}

/// Spore charge pip with a refill arc.
class PipPainter extends CustomPainter {
  final bool filled;
  final double progress;
  final Color color;
  final double glow;
  PipPainter({required this.filled, required this.progress, required this.color, this.glow = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    if (filled) {
      canvas.drawCircle(
        c,
        r * 1.15,
        Paint()
          ..color = color.withValues(alpha: 0.55 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF1E140A));
    if (filled) {
      canvas.drawCircle(
        c,
        r * 0.78,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: [Colors.white, Color.lerp(color, Colors.white, 0.3)!, color],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    } else if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.62),
        -math.pi / 2,
        progress * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.32
          ..color = color.withValues(alpha: 0.85),
      );
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = UI.gold.withValues(alpha: filled ? 1 : 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant PipPainter old) =>
      old.filled != filled || old.progress != progress || old.glow != glow || old.color != color;
}

class DashedCircle extends CustomPainter {
  final Color color;
  DashedCircle(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 1.5;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    const n = 14;
    for (int i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawArc(Rect.fromCircle(center: size.center(Offset.zero), radius: r), a, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant DashedCircle old) => old.color != color;
}

class DashedRRect extends CustomPainter {
  final Color color;
  final double radius;
  DashedRRect(this.color, {this.radius = 14});
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(1.5));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (final ui.PathMetric m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), p);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRect old) => old.color != color;
}
