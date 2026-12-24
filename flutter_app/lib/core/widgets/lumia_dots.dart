import 'package:flutter/material.dart';

/// Bốn chấm chạy ngang kiểu Lumia: vào chậm, lướt nhanh ở giữa rồi dồn chậm
/// lại ở cuối, mỗi chấm lệch nhịp một chút.
class LumiaDots extends StatefulWidget {
  const LumiaDots({super.key, this.color, this.width = 150, this.dotSize = 7});

  final Color? color;
  final double width;
  final double dotSize;

  @override
  State<LumiaDots> createState() => _LumiaDotsState();
}

class _LumiaDotsState extends State<LumiaDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: widget.width,
      height: widget.dotSize + 4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          painter: _LumiaPainter(_c.value, color, widget.dotSize),
        ),
      ),
    );
  }
}

class _LumiaPainter extends CustomPainter {
  _LumiaPainter(this.t, this.color, this.dot);
  final double t;
  final Color color;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    const dots = 4;
    for (var i = 0; i < dots; i++) {
      // Mỗi chấm xuất phát trễ dần; phần còn lại của vòng thì nghỉ ngoài mép.
      final local = ((t - i * 0.06) / 0.72);
      if (local < 0 || local > 1) continue;
      final x = Curves.easeInOutCubic.transform(local);
      final edge = (local < 0.12 ? local / 0.12 : (local > 0.88 ? (1 - local) / 0.12 : 1.0));
      canvas.drawCircle(
        Offset(dot / 2 + x * (size.width - dot), size.height / 2),
        dot / 2,
        Paint()..color = color.withValues(alpha: edge.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(_LumiaPainter o) => o.t != t || o.color != color;
}
