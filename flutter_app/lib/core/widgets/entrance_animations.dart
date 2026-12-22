import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Khi đổi mục (Sách, Tác giả, Sách nói…) nội dung nâng nhẹ lên và hiện dần;
/// khi mở một nhóm/bộ sưu tập thì bung ra từ một chấm tròn.
class BodyEntrance extends StatefulWidget {
  const BodyEntrance({super.key, required this.burst, required this.child});

  final bool burst;
  final Widget child;

  @override
  State<BodyEntrance> createState() => BodyEntranceState();
}

class BodyEntranceState extends State<BodyEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.burst ? 460 : 240),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.burst) {
      // Mở nhóm/bộ sưu tập: nội dung được kéo xuống từ trên như kéo rèm,
      // tới nơi nảy nhẹ lên một chút.
      final t = CurvedAnimation(parent: _c, curve: const CurtainCurve());
      return AnimatedBuilder(
        animation: _c,
        child: RepaintBoundary(child: widget.child),
        builder: (context, child) => _c.isCompleted
            ? child!
            : ClipRect(
                child: Opacity(
                  opacity: (_c.value * 4).clamp(0.0, 1.0),
                  child: FractionalTranslation(
                    translation: Offset(0, -(1 - t.value)),
                    child: child,
                  ),
                ),
              ),
      );
    }
    final t = CurvedAnimation(parent: _c, curve: Curves.easeOut);
    return FadeTransition(opacity: t, child: widget.child);
  }
}

/// Đi tới nơi rồi nảy quá một chút (~4%) và về chỗ, như kéo rèm.
class CurtainCurve extends Curve {
  const CurtainCurve();

  @override
  double transformInternal(double t) {
    const s = 0.55;
    t -= 1.0;
    return t * t * ((s + 1) * t + s) + 1.0;
  }
}

class CircleReveal extends CustomClipper<Path> {
  CircleReveal(this.t);

  final double t;

  @override
  Path getClip(Size size) {
    // Chấm xuất phát gần góc trên bên trái (chỗ vừa bấm), lan ra phủ hết.
    final origin = Offset(size.width * 0.5, size.height * 0.08);
    final far = math.sqrt(size.width * size.width + size.height * size.height);
    return Path()
      ..addOval(Rect.fromCircle(center: origin, radius: 4 + far * t));
  }

  @override
  bool shouldReclip(covariant CircleReveal old) => old.t != t;
}

/// Từng dòng trượt từ dưới lên lần lượt, mờ → rõ.
class StaggerIn extends StatefulWidget {
  const StaggerIn(
      {required this.index,
      required this.child,
      this.delay = Duration.zero});

  final int index;

  /// Chờ một lúc rồi mới bắt đầu (để hiện sau một hiệu ứng khác).
  final Duration delay;
  final Widget child;

  @override
  State<StaggerIn> createState() => StaggerInState();
}

class StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final begin = math.min(widget.index, 8) * 0.07;
    final t = CurvedAnimation(
      parent: _c,
      curve: Interval(begin, math.min(1.0, begin + 0.5),
          curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: t.value,
        child: Transform.translate(
          offset: Offset(0, (1 - t.value) * 36),
          child: child,
        ),
      ),
    );
  }
}
