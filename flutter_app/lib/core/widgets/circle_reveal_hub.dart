import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Hai trang xen kẽ, đổi bằng nút ⇄ ở dòng tiêu đề. Trang mới nở ra từ chính
/// nút vừa bấm: trang cũ mờ đi, trang mới phóng nhẹ và hiện dần (nhanh, nhẹ).
/// Cả hai trang luôn được giữ nguyên trạng thái.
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
      vsync: this, duration: const Duration(milliseconds: 380));
  final GlobalKey _stackKey = GlobalKey();
  final List<GlobalKey> _btnKeys = [GlobalKey(), GlobalKey()];
  int _shown = 0;
  int? _incoming;
  bool _secondBuilt = false;
  Offset _center = Offset.zero;

  @override
  void initState() {
    super.initState();
    // Dựng sẵn trang thứ hai lúc rảnh để lần chuyển đầu không bị khựng.
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted && !_secondBuilt) setState(() => _secondBuilt = true);
    });
  }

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
    // Khung bọc luôn cố định (kể cả khi không chạy hiệu ứng) để trang không
    // bị dựng lại giữa chừng, nếu không ảnh bìa và danh sách sẽ nháy.
    final isIn = i == _incoming;
    final isOut = i == _shown && _incoming != null;
    final Animation<double> opacity;
    final Animation<double> scale;
    var align = Alignment.center;
    if (isIn) {
      align = Alignment(
        size.width <= 0 ? 0 : (_center.dx / size.width) * 2 - 1,
        size.height <= 0 ? 0 : (_center.dy / size.height) * 2 - 1,
      );
      opacity = CurvedAnimation(
          parent: _ctrl,
          curve: const Interval(0.4, 1.0, curve: Curves.easeOut));
      scale = Tween<double>(begin: 0.9, end: 1.0).animate(CurvedAnimation(
          parent: _ctrl,
          curve: const Interval(0.2, 1.0, curve: Curves.easeOutCubic)));
    } else if (isOut) {
      opacity = Tween<double>(begin: 1.0, end: 0.0).animate(CurvedAnimation(
          parent: _ctrl,
          curve: const Interval(0.0, 0.45, curve: Curves.easeIn)));
      scale = const AlwaysStoppedAnimation<double>(1.0);
    } else {
      opacity = const AlwaysStoppedAnimation<double>(1.0);
      scale = const AlwaysStoppedAnimation<double>(1.0);
    }
    child = FadeTransition(
      opacity: opacity,
      child: ScaleTransition(scale: scale, alignment: align, child: child),
    );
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
