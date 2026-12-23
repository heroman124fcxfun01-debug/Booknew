import 'dart:math' as math;
import '../theme/neo_style.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// 3D Sculpted Crystal Water-Droplet Pill ported from `NeoLiquidGlassDropletPill`.
/// Renders multi-layer soft lift shadow, refractive dome body, inner meniscus bevel,
/// glint dot, and crisp Fresnel rim.
class NeoLiquidGlassDropletPill extends StatelessWidget {
  const NeoLiquidGlassDropletPill({
    super.key,
    this.borderWidth = 1.65,
    this.shadowOffset = 1.2,
    this.stretchX = 1.0,
    this.squishY = 1.0,
    this.radius,
    this.fill,
    this.edge,
    this.child,
  });

  final double borderWidth;
  final double shadowOffset;
  final double stretchX;
  final double squishY;

  /// Bo góc; để trống là viên thuốc tròn hết cỡ.
  final double? radius;

  /// Màu nền đặc: có thì nút che kín chữ phía sau thay vì trong suốt.
  final Color? fill;

  /// Cùng với [fill]: nút phẳng, nền đặc và viền màu này (không bóng, không ánh sáng).
  final Color? edge;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final isDark = neo.isDark;
    // Lumia: vuông vức; E-ink: bo ít; iOS/gốc: viên thuốc.
    final styled = switch (neo.style) {
      NeoStyle.lumia => 0.0,
      NeoStyle.eink => 10.0,
      _ => radius,
    };
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(stretchX, squishY, 1.0),
      child: CustomPaint(
        painter: _LiquidDropletPainter(
          isDark: isDark,
          borderWidth: math.max(borderWidth, 1.55),
          shadowOffset: shadowOffset,
          corner: styled,
          fill: fill,
          edge: edge,
        ),
        child: child,
      ),
    );
  }
}

class _LiquidDropletPainter extends CustomPainter {
  _LiquidDropletPainter({
    required this.isDark,
    required this.borderWidth,
    required this.shadowOffset,
    this.corner,
    this.fill,
    this.edge,
  });

  final Color? edge;
  final Color? fill;
  final double? corner;
  final bool isDark;
  final double borderWidth;
  final double shadowOffset;

  @override
  void paint(Canvas canvas, Size size) {
    final flatEdge = edge;
    final flatFill = fill;
    if (flatEdge != null && flatFill != null) {
      final cr0 = math.min(corner ?? double.infinity,
          math.min(size.width, size.height) / 2.0);
      final rr = RRect.fromRectAndRadius(
          Offset.zero & size, Radius.circular(cr0));
      canvas.drawRRect(rr, Paint()..color = flatFill);
      canvas.drawRRect(
        rr.deflate(0.7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = flatEdge,
      );
      return;
    }
    final w = size.width;
    final h = size.height;
    if (w <= 1 || h <= 1) return;

    final cr = math.min(corner ?? double.infinity, math.min(w, h) / 2.0);
    final radius = Radius.circular(cr);
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // Kiểu iOS: viên thuốc phẳng, mờ đục nhẹ, không bóng/viền bóng/chấm sáng.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.shift(const Offset(0, 2.5)), radius),
      Paint()
        ..color = isDark ? const Color(0x40000000) : const Color(0x1A000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    final solid = fill;
    if (solid != null) {
      // Nút đặc nổi khối nhẹ: bóng đổ mềm bên dưới, giữa hơi nhô lên.
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.shift(const Offset(0, 2.2)), radius),
        Paint()
          ..color = isDark ? const Color(0x66000000) : const Color(0x30000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2),
      );
      canvas.drawRRect(rrect, Paint()..color = solid);
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.25),
            radius: 0.85,
            colors: [
              Colors.white.withValues(alpha: isDark ? 0.10 : 0.45),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: isDark ? 0.22 : 0.10),
            ],
            stops: const [0.55, 1.0],
          ).createShader(rect),
      );
    }
    if (solid == null) {
      // Kính trong: thân gần như trong suốt, bóng trong ở cạnh dưới-phải,
      // vệt sáng cong ở nửa trên, viền sáng mảnh hai tông.
      final dk = isDark;
      // Nền mặc định là kính mờ trắng (như tấm kính phủ sương): sáng ở trên,
      // ngả xám nhạt ở dưới, nên nền phía sau có trong suốt cũng không bị rối.
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dk
                ? [const Color(0x70FFFFFF), const Color(0x2EFFFFFF)]
                : [const Color(0xE6FFFFFF), const Color(0x99C4C8CF)],
          ).createShader(rect),
      );
      // Bóng trong: tối dần vào phía cạnh dưới để thân nhìn dày như thủy tinh.
      canvas.save();
      canvas.clipRRect(rrect);
      canvas.drawRRect(
        rrect.deflate(1.2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: dk ? 0.35 : 0.16),
            ],
            stops: const [0.45, 1.0],
          ).createShader(rect),
      );
      canvas.restore();
      // Vệt sáng cong phía trên.
      final glintH = h * 0.46;
      final glint = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.07, w * 0.84, glintH),
        Radius.circular(math.min(cr, glintH / 2)),
      );
      canvas.drawRRect(
        glint,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: dk ? 0.32 : 0.75),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(glint.outerRect),
      );
      // Gờ nổi như nút thủy tinh: dải sáng trên, dải tối dưới bên trong viền.
      canvas.drawRRect(
        rrect.deflate(2.3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: dk ? 0.6 : 0.95),
              Colors.white.withValues(alpha: 0),
              Colors.black.withValues(alpha: dk ? 0.35 : 0.2),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(rect),
      );
      // Viền mực mảnh phía ngoài tách nút khỏi nền.
      canvas.drawRRect(
        rrect.inflate(0.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = Colors.black.withValues(alpha: dk ? 0.6 : 0.38),
      );
      canvas.drawRRect(
        rrect.deflate(0.7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: dk ? 0.7 : 1.0),
              Colors.white.withValues(alpha: dk ? 0.10 : 0.25),
              Colors.white.withValues(alpha: dk ? 0.4 : 0.8),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(rect),
      );
    } else {
      canvas.drawRRect(
        rrect.deflate(0.4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = isDark ? const Color(0x22FFFFFF) : const Color(0x14000000),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.borderWidth != borderWidth ||
        oldDelegate.shadowOffset != shadowOffset ||
      oldDelegate.corner != corner ||
        oldDelegate.fill != fill ||
        oldDelegate.edge != edge;
  }
}
