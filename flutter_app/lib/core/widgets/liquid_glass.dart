import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/neo_style.dart';

/// Giao diện gốc và iOS đều dùng khối kính (liquid glass).
bool glassStyleOf(NeoBrutalistTokens neo) =>
    neo.style == NeoStyle.goc || neo.style == NeoStyle.ios;

/// Khung kính cho những chỗ chỉ nhận được BoxDecoration: nền trong sáng dần
/// chéo, viền sáng mảnh, bóng mềm đổ xuống. (Chỗ nào dựng được widget thì
/// dùng [GlassSurface] để có thêm vệt sáng và bóng trong.)
BoxDecoration liquidGlassDecoration(BuildContext context,
    {double radius = 16, Color? tint, bool circle = false}) {
  final neo = context.neo;
  final dark = neo.isDark;
  final base = tint ?? (dark ? const Color(0xFF4A4A52) : Colors.white);
  final solid = tint != null;
  return BoxDecoration(
    shape: circle ? BoxShape.circle : BoxShape.rectangle,
    borderRadius: circle ? null : BorderRadius.circular(neo.r(radius)),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        base.withValues(alpha: solid ? 0.95 : (dark ? 0.24 : 0.5)),
        base.withValues(alpha: solid ? 0.8 : (dark ? 0.08 : 0.16)),
      ],
    ),
    border: Border.all(
        color: Colors.white.withValues(alpha: dark ? 0.3 : 0.95), width: 1.1),
    boxShadow: [
      BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
          blurRadius: 18,
          offset: const Offset(0, 8)),
      BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.3 : 0.08),
          blurRadius: 3,
          offset: const Offset(0, 1.5)),
    ],
  );
}

/// Khối kính nổi: bóng mềm bên ngoài, thân trong có dải sáng chéo, vệt phản
/// chiếu cong ở nửa trên, bóng trong ở cạnh dưới-phải và viền sáng hai tông.
/// [blur] > 0 làm mờ phần nền phía sau (tốn máy, chỉ dùng cho dock, thanh nhỏ).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 16,
    this.circle = false,
    this.tint,
    this.padding,
    this.width,
    this.height,
    this.alignment,
    this.blur = 0,
    this.pressed = false,
    this.shadow = true,
    this.clear = true,
  });

  /// Kính trong như thấu kính: thân gần như trong suốt, mép dày sáng.
  final bool clear;
  final Widget child;
  final double radius;
  final bool circle;

  /// Màu kính (nút màu); để trống là kính trong.
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final double blur;
  final bool pressed;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final dark = neo.isDark;
    final r = neo.r(radius);
    Widget content = Container(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      child: child,
    );
    Widget body = CustomPaint(
      painter: _GlassBodyPainter(
        radius: r,
        circle: circle,
        dark: dark,
        tint: tint,
        pressed: pressed,
        clear: clear,
      ),
      child: content,
    );
    if (blur > 0) {
      body = ClipRRect(
        borderRadius: circle
            ? BorderRadius.circular(9999)
            : BorderRadius.circular(r),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: body,
        ),
      );
    }
    if (!shadow) return RepaintBoundary(child: body);
    // Mỗi khối là một lớp riêng đã vẽ sẵn: cuộn và chạy hiệu ứng không phải
    // vẽ lại bóng, vệt sáng ở từng khung hình.
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GlassShadowPainter(
            radius: r, circle: circle, dark: dark, pressed: pressed),
        child: body,
      ),
    );
  }
}

RRect _rrectOf(Size size, double radius, bool circle) {
  final cr = circle ? size.shortestSide / 2 : math.min(radius, size.shortestSide / 2);
  return RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(cr));
}

class _GlassShadowPainter extends CustomPainter {
  _GlassShadowPainter(
      {required this.radius,
      required this.circle,
      required this.dark,
      required this.pressed});

  final double radius;
  final bool circle;
  final bool dark;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rr = _rrectOf(size, radius, circle);
    // Chỉ vẽ bóng phía ngoài khối, để thân kính không bị tối đi.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(-80, -80, size.width + 160, size.height + 180)),
      Path()..addRRect(rr),
    );
    canvas.save();
    canvas.clipPath(outside);
    final k = pressed ? 0.5 : 1.0;
    canvas.drawRRect(
      rr.shift(Offset(0, 9 * k)),
      Paint()
        ..color = Colors.black.withValues(alpha: (dark ? 0.5 : 0.17) * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 * k + 2),
    );
    canvas.drawRRect(
      rr.shift(Offset(0, 2 * k)),
      Paint()
        ..color = Colors.black.withValues(alpha: (dark ? 0.35 : 0.12))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter o) =>
      o.radius != radius ||
      o.circle != circle ||
      o.dark != dark ||
      o.pressed != pressed;
}

class _GlassBodyPainter extends CustomPainter {
  _GlassBodyPainter({
    required this.radius,
    required this.circle,
    required this.dark,
    required this.tint,
    required this.pressed,
    this.clear = false,
  });

  final bool clear;
  final double radius;
  final bool circle;
  final bool dark;
  final Color? tint;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rr = _rrectOf(size, radius, circle);
    final base = tint ?? (dark ? const Color(0xFF4A4A52) : Colors.white);
    final solid = tint != null;

    // Thân kính: sáng ở góc trên-trái, trong dần về góc dưới-phải.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base.withValues(
                alpha: solid ? 0.96 : clear ? (dark ? 0.16 : 0.26) : (dark ? 0.36 : 0.74)),
            base.withValues(
                alpha: solid ? 0.82 : clear ? (dark ? 0.05 : 0.07) : (dark ? 0.14 : 0.3)),
          ],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(rr);

    // Bóng trong ở cạnh dưới-phải: làm thân kính trông dày.
    canvas.drawRRect(
      rr.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.transparent,
            (solid ? Colors.black : const Color(0xFF3B4A66))
                .withValues(alpha: dark ? 0.4 : (solid ? 0.28 : 0.2)),
          ],
          stops: const [0.4, 1.0],
        ).createShader(rect),
    );

    // Ánh sáng ngược ở mép dưới (kính tụ sáng).
    canvas.drawRRect(
      rr.deflate(2.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: dark ? 0.25 : 0.65),
          ],
          stops: const [0.6, 1.0],
        ).createShader(rect),
    );

    // Vệt phản chiếu cong ở nửa trên.
    if (!pressed) {
      final gh = size.height * 0.46;
      final glint = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.07, size.height * 0.05,
            size.width * 0.86, gh),
        Radius.circular(math.min(radius, gh / 2)),
      );
      canvas.drawRRect(
        glint,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: dark ? 0.26 : (solid ? 0.5 : 0.85)),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(glint.outerRect),
      );
    }
    canvas.restore();

    if (clear) {
      // Mép kính dày: dải sáng bên trong viền, sáng ở góc trên-trái và dưới-phải.
      canvas.drawRRect(
        rr.deflate(2.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: dark ? 0.45 : 0.75),
              Colors.white.withValues(alpha: dark ? 0.05 : 0.1),
              Colors.white.withValues(alpha: dark ? 0.3 : 0.55),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(rect),
      );
      // Nét tối mảnh ở mép trong của dải sáng: tạo cảm giác thấu kính.
      canvas.drawRRect(
        rr.deflate(5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.black.withValues(alpha: dark ? 0.35 : 0.1),
      );
    }

    // Viền sáng hai tông: rất sáng ở góc trên-trái và dưới-phải.
    canvas.drawRRect(
      rr.deflate(0.65),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.75 : 1.0),
            Colors.white.withValues(alpha: dark ? 0.1 : 0.25),
            Colors.white.withValues(alpha: dark ? 0.45 : 0.85),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
    // Nét tối rất mảnh bên ngoài viền sáng để tách khối khỏi nền sáng.
    canvas.drawRRect(
      rr.inflate(0.3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.black.withValues(alpha: dark ? 0.5 : 0.1),
    );
  }

  @override
  bool shouldRepaint(_GlassBodyPainter o) =>
      o.radius != radius ||
      o.circle != circle ||
      o.dark != dark ||
      o.tint != tint ||
      o.clear != clear ||
      o.pressed != pressed;
}

/// Mảng màu loang rất nhạt phía sau trang để kính có cái để "ăn" màu.
class AmbientGlow extends StatelessWidget {
  const AmbientGlow({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.neo.isDark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GlowPainter(dark),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    void blob(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    final w = size.width, h = size.height;
    final a = dark ? 0.32 : 0.5;
    blob(Offset(w * 0.1, h * 0.12), w * 0.75,
        (dark ? const Color(0xFF3D5AFE) : const Color(0xFFFFC7A8)).withValues(alpha: a));
    blob(Offset(w * 0.95, h * 0.38), w * 0.7,
        (dark ? const Color(0xFF8E24AA) : const Color(0xFFB6D8FF)).withValues(alpha: a));
    blob(Offset(w * 0.2, h * 0.78), w * 0.8,
        (dark ? const Color(0xFF00897B) : const Color(0xFFBFE8D2)).withValues(alpha: a));
    blob(Offset(w * 0.9, h * 0.95), w * 0.6,
        (dark ? const Color(0xFFE64A19) : const Color(0xFFF7C6E0)).withValues(alpha: a));
  }

  @override
  bool shouldRepaint(_GlowPainter o) => o.dark != dark;
}

/// Khung ô chung: kính ở giao diện gốc/iOS, còn lại giữ viền mực + bóng cứng.
BoxDecoration neoBoxDecoration(BuildContext context,
    {double radius = 16,
    double borderWidth = 1.5,
    double shadowOffset = 2.5,
    Color? color}) {
  final neo = context.neo;
  if (glassStyleOf(neo)) {
    return liquidGlassDecoration(context,
        radius: radius,
        tint: (color == null || color == neo.paperSurface) ? null : color);
  }
  return BoxDecoration(
    color: color ?? neo.paperSurface,
    borderRadius: BorderRadius.circular(neo.r(radius)),
    border: neo.borderW <= 0
        ? null
        : Border.all(
            color: neo.inkBorder, width: neo.isGoc ? borderWidth : neo.borderW),
    boxShadow: neo.isGoc
        ? [
            BoxShadow(
                color: neo.hardShadow,
                offset: Offset(shadowOffset, shadowOffset),
                blurRadius: 0),
          ]
        : neo.blockShadow,
  );
}
