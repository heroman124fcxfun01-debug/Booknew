import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'pull_cord_switch.dart';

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
    required this.firstSwitchIcon,
    required this.secondSwitchIcon,
  });

  /// Dựng từng trang, nhận nút chuyển để đặt vào dòng tiêu đề.
  final Widget Function(Widget modeSwitch) first;
  final Widget Function(Widget modeSwitch) second;

  /// Chữ trên nút khi đang ở trang thứ nhất / thứ hai.
  final String firstSwitchLabel;
  final String secondSwitchLabel;
  final IconData firstSwitchIcon;
  final IconData secondSwitchIcon;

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

  Widget _switch(int i) => PullCordSwitch(
        key: _btnKeys[i],
        label: i == 0 ? widget.firstSwitchLabel : widget.secondSwitchLabel,
        icon: i == 0 ? widget.firstSwitchIcon : widget.secondSwitchIcon,
        onTap: () => _toggle(i),
      );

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
    Animation<Offset> slide =
        const AlwaysStoppedAnimation<Offset>(Offset.zero);
    if (isIn) {
      // Trang mới nhảy từ trên xuống, như kéo dây thả xuống.
      opacity = CurvedAnimation(
          parent: _ctrl,
          curve: const Interval(0.0, 0.6, curve: Curves.easeOut));
      slide = Tween<Offset>(begin: const Offset(0, -0.12), end: Offset.zero)
          .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack));
    } else if (isOut) {
      opacity = Tween<double>(begin: 1.0, end: 0.0).animate(CurvedAnimation(
          parent: _ctrl,
          curve: const Interval(0.0, 0.5, curve: Curves.easeIn)));
      slide = Tween<Offset>(begin: Offset.zero, end: const Offset(0, 0.06))
          .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeIn));
    } else {
      opacity = const AlwaysStoppedAnimation<double>(1.0);
    }
    child = FadeTransition(
      opacity: opacity,
      child: SlideTransition(position: slide, child: child),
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
