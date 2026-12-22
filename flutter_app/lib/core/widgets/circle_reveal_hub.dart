import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Hai trang xen kẽ, đổi bằng nút ⇄ ở dòng tiêu đề. Trang mới nở ra từ chính
/// nút vừa bấm: lúc đầu chậm đến cỡ 1/4 bề ngang màn hình, sau đó phóng nhanh
/// tràn toàn màn hình. Cả hai trang luôn được giữ nguyên trạng thái.
class CircleRevealHub extends StatefulWidget {
  const CircleRevealHub({
    super.key,
    required this.first,
    required this.second,
    required this.firstSwitchLabel,
    required this.secondSwitchLabel,
  });

  /// Dựng từng trang, nhận nút chuyển để đặt vào dòng tiêu đề.
  final Widget Function(Widget modeSwitch) first;
  final Widget Function(Widget modeSwitch) second;

  /// Chữ trên nút khi đang ở trang thứ nhất / thứ hai.
  final String firstSwitchLabel;
  final String secondSwitchLabel;

  @override
  State<CircleRevealHub> createState() => _CircleRevealHubState();
}

class _CircleRevealHubState extends State<CircleRevealHub>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1000));
  final GlobalKey _stackKey = GlobalKey();
  final List<GlobalKey> _btnKeys = [GlobalKey(), GlobalKey()];
  int _shown = 0;
  int? _incoming;
  bool _secondBuilt = false;
  Offset _center = Offset.zero;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toggle(int from) {
    if (_ctrl.isAnimating) return;
    final to = 1 - from;
    final bctx = _btnKeys[from].currentContext;
    final sctx = _stackKey.currentContext;
    if (bctx != null && sctx != null) {
      final b = bctx.findRenderObject() as RenderBox;
      final s = sctx.findRenderObject() as RenderBox;
      _center = s.globalToLocal(b.localToGlobal(b.size.center(Offset.zero)));
    } else {
      _center = Offset.zero;
    }
    setState(() {
      _incoming = to;
      if (to == 1) _secondBuilt = true;
    });
    _ctrl.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _shown = _incoming ?? _shown;
        _incoming = null;
      });
    });
  }

  Widget _switch(int i) {
    final label = i == 0 ? widget.firstSwitchLabel : widget.secondSwitchLabel;
    return GestureDetector(
      key: _btnKeys[i],
      onTap: () => _toggle(i),
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(context.neo.r(99)),
          // Viền màu xanh nổi bật để người dùng chú ý bấm.
          border: Border.all(
              color: BooknewColors.cobaltBlue,
              width: math.max(context.neo.borderW, 1.8)),
          boxShadow: context.neo.blockShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.swap_horiz_rounded, size: 20),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                    color: Theme.of(context).colorScheme.onSurface)),
          ],
        ),
      ),
    );
  }

  double _radius(double t, Size size) {
    final far = [
      _center.distance,
      (_center - Offset(size.width, 0)).distance,
      (_center - Offset(0, size.height)).distance,
      (_center - Offset(size.width, size.height)).distance,
    ].reduce(math.max);
    final quarter = math.min(size.width / 4, far);
    const split = 0.55;
    if (t < split) {
      return quarter * Curves.easeInOutSine.transform(t / split);
    }
    final u = (t - split) / (1 - split);
    return quarter + (far - quarter) * Curves.easeInCubic.transform(u);
  }

  Widget _page(int i, Size size) {
    final visible = i == _shown || i == _incoming;
    Widget child;
    if (i == 1 && !_secondBuilt) {
      child = const SizedBox.shrink();
    } else {
      // Mỗi trang là một lớp riêng đã vẽ sẵn: lúc nở tròn chỉ việc cắt lớp
      // ấy theo hình tròn, không phải vẽ lại cả trang ở từng khung hình.
      child = RepaintBoundary(
        child: i == 0 ? widget.first(_switch(0)) : widget.second(_switch(1)),
      );
    }
    if (i == _incoming) {
      child = AnimatedBuilder(
        animation: _ctrl,
        builder: (context, c) => ClipPath(
          clipper: _CircleClipper(_center, _radius(_ctrl.value, size)),
          child: c,
        ),
        child: child,
      );
    }
    return Positioned.fill(
      key: ValueKey(i),
      child: Offstage(
        offstage: !visible,
        child: TickerMode(
          enabled: visible,
          child: IgnorePointer(ignoring: _incoming != null, child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final bottom = _shown;
        final top = _incoming ?? (1 - _shown);
        return Stack(
          key: _stackKey,
          children: [_page(bottom, size), _page(top, size)],
        );
      },
    );
  }
}

class _CircleClipper extends CustomClipper<Path> {
  _CircleClipper(this.center, this.radius);
  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_CircleClipper old) =>
      old.radius != radius || old.center != center;
}
