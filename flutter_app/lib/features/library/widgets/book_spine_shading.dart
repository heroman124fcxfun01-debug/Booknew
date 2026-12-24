import 'package:flutter/material.dart';

/// Lớp phủ tạo cảm giác khối cho gáy sách: mặt trụ cong (tối hai mép, sáng
/// giữa), vệt sáng mảnh gần mép trái và mép trang giấy lộ ra ở đỉnh gáy.
/// Đặt lên trên nội dung gáy, không nhận chạm.
class BookSpineShading extends StatelessWidget {
  const BookSpineShading({super.key, this.pageEdge = true});

  final bool pageEdge;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _SpineShadingPainter(pageEdge),
      ),
    );
  }
}

class _SpineShadingPainter extends CustomPainter {
  const _SpineShadingPainter(this.pageEdge);

  final bool pageEdge;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;

    // Mặt trụ: mép tối, vùng sáng lệch trái, mép phải tối đậm hơn.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x66000000),
            Color(0x1AFFFFFF),
            Color(0x38FFFFFF),
            Color(0x00000000),
            Color(0x73000000),
          ],
          stops: [0.0, 0.16, 0.34, 0.68, 1.0],
        ).createShader(rect),
    );

    // Vệt sáng mảnh chạy dọc mép trái, như ánh đèn lướt qua cạnh gáy.
    canvas.drawLine(
      Offset(size.width * 0.22, 6),
      Offset(size.width * 0.22, size.height - 6),
      Paint()
        ..color = const Color(0x40FFFFFF)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );

    if (pageEdge && size.height > 24) {
      // Mép trang giấy lộ ở đỉnh gáy.
      const h = 4.0;
      final strip = Rect.fromLTWH(1.5, 1, size.width - 3, h);
      canvas.drawRect(strip, Paint()..color = const Color(0xFFF1E8D2));
      final line = Paint()
        ..color = const Color(0x668C7A60)
        ..strokeWidth = 0.7;
      canvas.drawLine(
          Offset(strip.left, strip.top + 1.5), Offset(strip.right, strip.top + 1.5), line);
      canvas.drawLine(
          Offset(strip.left, strip.top + 3), Offset(strip.right, strip.top + 3), line);
      canvas.drawLine(
          Offset(strip.left, strip.bottom),
          Offset(strip.right, strip.bottom),
          Paint()
            ..color = const Color(0x80000000)
            ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(_SpineShadingPainter o) => o.pageEdge != pageEdge;
}
