import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Nút chuyển trang dạng dây kéo: dây ngắn treo từ trên xuống, đầu dây gắn
/// viên thuốc có biểu tượng và chữ. Lúc chờ dây đung đưa nhẹ; bấm vào thì dây
/// giật xuống rồi nảy lại và gọi [onTap].
class PullCordSwitch extends StatefulWidget {
  const PullCordSwitch({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  State<PullCordSwitch> createState() => _PullCordSwitchState();
}

class _PullCordSwitchState extends State<PullCordSwitch>
    with TickerProviderStateMixin {
  static const _cord = 18.0;

  late final AnimationController _sway = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600))
    ..repeat(reverse: true);
  late final AnimationController _pull = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 620));

  late final Animation<double> _dy = TweenSequence<double>([
    TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 28),
    TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 72),
  ]).animate(_pull);

  @override
  void dispose() {
    _sway.dispose();
    _pull.dispose();
    super.dispose();
  }

  void _tap() {
    if (_pull.isAnimating) return;
    _pull.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    final ink = neo.isDark ? Colors.white : const Color(0xFF111118);
    final pill = Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(neo.r(99)),
        border: Border.all(
            color: BooknewColors.cobaltBlue,
            width: math.max(neo.borderW, 1.8)),
        boxShadow: neo.blockShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.icon, size: 18),
          const SizedBox(width: 5),
          Text(widget.label,
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.2,
                  color: cs.onSurface)),
          const SizedBox(width: 2),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
        ],
      ),
    );
    return GestureDetector(
      onTap: _tap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: Listenable.merge([_sway, _pull]),
        builder: (context, child) {
          final swing =
              math.sin((_sway.value * 2 - 1) * math.pi / 2) * 0.05;
          final dy = _dy.value * 12;
          return Transform.rotate(
            angle: swing,
            alignment: Alignment.topCenter,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: _cord + dy,
                  child: CustomPaint(painter: _CordPainter(color: ink)),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: _cord),
                  child: Transform.translate(
                      offset: Offset(0, dy), child: child),
                ),
              ],
            ),
          );
        },
        child: pill,
      ),
    );
  }
}

class _CordPainter extends CustomPainter {
  _CordPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    canvas.drawLine(
        Offset(x, 3),
        Offset(x, size.height),
        Paint()
          ..color = color.withValues(alpha: 0.8)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(Offset(x, 3), 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_CordPainter o) => o.color != color;
}
