import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Màn mở đầu khi vào app: quyển sách khép lại rồi lật mở, hướng vào trong
/// các trang rồi hiện giao diện. Chỉ chạy một lần mỗi lần mở app, chạm để bỏ qua.
class BookIntro extends StatefulWidget {
  const BookIntro({super.key, required this.child});

  /// Giao diện app nằm phía dưới, hiện ra khi sách mở xong.
  final Widget child;

  static bool _played = true; // tắt màn mở đầu: vào app là thấy giao diện ngay

  @override
  State<BookIntro> createState() => _BookIntroState();
}

class _BookIntroState extends State<BookIntro>
    with SingleTickerProviderStateMixin {
  static const _navy = Color(0xFF14293F);
  late final AnimationController _controller;
  bool _done = BookIntro._played;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100));
    if (!_done) {
      _controller.addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
      _controller.forward();
      // Phòng khi máy bận lúc mở app làm hoạt ảnh đứng giữa chừng: sau 2,5 giây (đồng hồ thật) luôn bỏ lớp phủ.
      Future<void>.delayed(const Duration(milliseconds: 2500), () {
        if (mounted && !_done) _finish();
      });
    }
  }

  void _finish() {
    BookIntro._played = true;
    if (mounted) setState(() => _done = true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            // Nửa sau (đang phóng to và mờ dần) không chặn chạm nữa, để bấm được ngay vào giao diện.
            final late = _controller.value > 0.6;
            return IgnorePointer(ignoring: late, child: child!);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _finish,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _frame(_controller.value),
            ),
          ),
        ),
      ],
    );
  }

  static double _seg(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  Widget _frame(double t) {
    final size = MediaQuery.sizeOf(context);
    final w = math.min(size.width * 0.5, 260.0);
    final h = w * 1.4;

    final appear = Curves.easeOut.transform(_seg(t, 0.0, 0.14));
    final open = Curves.easeInOutCubic.transform(_seg(t, 0.14, 0.62));
    final zoom = Curves.easeInCubic.transform(_seg(t, 0.58, 1.0));
    final fade = _seg(t, 0.78, 1.0);

    // Cạnh gáy ở giữa: sách khép nằm nửa phải, mở ra thì dàn ra hai bên.
    final shift = w / 2 * (1 - open);
    final angle = math.pi * 0.96 * open;
    final scale = (0.9 + 0.1 * appear) * (1 + zoom * 7);

    return Opacity(
      opacity: 1 - fade,
      child: ColoredBox(
        color: _navy,
        child: Center(
          child: Transform.scale(
            scale: scale,
            child: Transform.translate(
              offset: Offset(shift, 0),
              child: SizedBox(
                width: w * 2,
                height: h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Trang bên phải.
                    Positioned(left: w, width: w, top: 0, height: h,
                        child: _page(right: true)),
                    // Trang bên trái lộ ra khi bìa lật sang.
                    Positioned(left: 0, width: w, top: 0, height: h,
                        child: Opacity(
                            opacity: _seg(t, 0.36, 0.5),
                            child: _page(right: false))),
                    // Bìa lật quanh gáy sách.
                    Positioned(
                      left: w,
                      width: w,
                      top: 0,
                      height: h,
                      child: Transform(
                        alignment: Alignment.centerLeft,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0011)
                          ..rotateY(-angle),
                        child: angle < math.pi / 2
                            ? _cover(w)
                            : Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.diagonal3Values(-1, 1, 1),
                                child: _coverInside(),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page({required bool right}) {
    final radius = right
        ? const BorderRadius.horizontal(right: Radius.circular(8))
        : const BorderRadius.horizontal(left: Radius.circular(8));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFBF3DE),
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      child: CustomPaint(painter: _LinesPainter(right)),
    );
  }

  Widget _coverInside() => const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFFF1E6C8),
          borderRadius: BorderRadius.horizontal(right: Radius.circular(8)),
        ),
      );

  Widget _cover(double w) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8C3B2A), Color(0xFF5E2418)],
        ),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
        border: Border.all(color: const Color(0xFFE2B857), width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      child: Center(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_stories_rounded,
                  size: w * 0.3, color: const Color(0xFFE2B857)),
              SizedBox(height: w * 0.06),
              Text('Booknew',
                  style: TextStyle(
                      fontSize: w * 0.15,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFFE2B857),
                      letterSpacing: 1)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.right);
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final left = size.width * (right ? 0.14 : 0.1);
    final end = size.width * (right ? 0.9 : 0.86);
    for (var i = 0; i < 9; i++) {
      final y = size.height * (0.2 + i * 0.07);
      canvas.drawLine(Offset(left, y), Offset(i % 4 == 3 ? end * 0.7 : end, y), paint);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.right != right;
}
