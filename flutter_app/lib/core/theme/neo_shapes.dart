import 'package:flutter/material.dart';

/// Viền mực kèm bóng cứng lệch xuống phải, dùng chung cho nút, chip, thẻ, menu.
class NeoRaisedBorder extends OutlinedBorder {
  const NeoRaisedBorder({
    required this.shadow,
    this.radius = const BorderRadius.all(Radius.circular(14)),
    this.offset = const Offset(2, 3),
    this.glass = false,
    this.dark = false,
    super.side,
  });

  final Color shadow;
  final BorderRadius radius;
  final Offset offset;

  /// Kiểu kính (iOS): thay bóng cứng bằng bóng mềm, mặt kính mờ trắng, gờ nổi và viền mực mảnh.
  final bool glass;
  final bool dark;

  void _paintGlass(Canvas canvas, Rect rect) {
    final rr = radius.toRRect(rect);
    // Bóng mềm bên ngoài.
    canvas.save();
    canvas.clipPath(Path.combine(
      PathOperation.difference,
      Path()..addRect(rect.inflate(30)),
      Path()..addRRect(rr),
    ));
    canvas.drawRRect(
      rr.shift(const Offset(0, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.4 : 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.restore();
    // Mặt kính mờ: sáng ở trên, ngả xám nhạt ở dưới.
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [const Color(0x40FFFFFF), const Color(0x12FFFFFF)]
              : [const Color(0x99FFFFFF), const Color(0x33C4C8CF)],
        ).createShader(rect),
    );
    // Gờ nổi: dải sáng trên, dải tối dưới, nằm trong viền.
    canvas.drawRRect(
      rr.deflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.5 : 0.95),
            Colors.white.withValues(alpha: 0),
            Colors.black.withValues(alpha: dark ? 0.3 : 0.16),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
    // Viền sáng hai tông và viền mực mảnh phía ngoài.
    canvas.drawRRect(
      rr.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.7 : 1),
            Colors.white.withValues(alpha: dark ? 0.1 : 0.3),
            Colors.white.withValues(alpha: dark ? 0.4 : 0.85),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rr.inflate(0.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.black.withValues(alpha: dark ? 0.55 : 0.3),
    );
  }

  Path _face(Rect rect) => Path()..addRRect(radius.toRRect(rect));

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(radius.toRRect(rect).deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _face(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (glass) {
      _paintGlass(canvas, rect);
      return;
    }
    final drop = Path()..addRRect(radius.toRRect(rect).shift(offset));
    canvas.drawPath(
      Path.combine(PathOperation.difference, drop, _face(rect)),
      Paint()..color = shadow,
    );
    if (side.style != BorderStyle.none) {
      canvas.drawRRect(
          radius.toRRect(rect).deflate(side.width / 2), side.toPaint());
    }
  }

  @override
  NeoRaisedBorder copyWith({BorderSide? side}) => NeoRaisedBorder(
      shadow: shadow,
      radius: radius,
      offset: offset,
      glass: glass,
      dark: dark,
      side: side ?? this.side);

  @override
  ShapeBorder scale(double t) => NeoRaisedBorder(
      shadow: shadow,
      radius: radius * t,
      offset: offset * t,
      glass: glass,
      dark: dark,
      side: side.scale(t));

  @override
  bool operator ==(Object other) =>
      other is NeoRaisedBorder &&
      other.shadow == shadow &&
      other.radius == radius &&
      other.offset == offset &&
      other.glass == glass &&
      other.dark == dark &&
      other.side == side;

  @override
  int get hashCode => Object.hash(shadow, radius, offset, glass, dark, side);
}

/// Khung ô nhập nổi khối. Nhãn nằm trong ô nên không cần chừa khe ở viền.
class NeoInputBorder extends InputBorder {
  const NeoInputBorder({
    required this.shadow,
    this.radius = 12,
    super.borderSide,
  });

  final Color shadow;
  final double radius;

  RRect _face(Rect rect) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  NeoInputBorder copyWith({BorderSide? borderSide}) => NeoInputBorder(
      shadow: shadow,
      radius: radius,
      borderSide: borderSide ?? this.borderSide);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_face(rect).deflate(borderSide.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_face(rect));

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(_face(rect).shift(const Offset(2, 3))),
        Path()..addRRect(_face(rect)),
      ),
      Paint()..color = shadow,
    );
    canvas.drawRRect(
        _face(rect).deflate(borderSide.width / 2), borderSide.toPaint());
  }

  @override
  ShapeBorder scale(double t) => NeoInputBorder(
      shadow: shadow, radius: radius * t, borderSide: borderSide.scale(t));
}
