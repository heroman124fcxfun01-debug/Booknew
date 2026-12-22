import 'package:flutter/material.dart';

/// Mục Cộng đồng: phía trên là thư viện cộng đồng và web, lướt xuống hết cỡ
/// thì sang Cleanbook nằm ngay dưới; kéo xuống ở đầu Cleanbook để quay lại.
class CommunityHubScreen extends StatefulWidget {
  const CommunityHubScreen({
    super.key,
    required this.top,
    required this.bottom,
  });

  final Widget top;
  final Widget bottom;

  @override
  State<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends State<CommunityHubScreen> {
  final PageController _page = PageController();
  int _current = 0;
  bool _moving = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _goTo(int i) async {
    if (_moving || i == _current) return;
    _moving = true;
    setState(() => _current = i);
    await _page.animateToPage(i,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic);
    // Chờ một nhịp để cú vuốt vừa rồi không kích hoạt lần nữa.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    _moving = false;
  }

  bool _onOverscroll(OverscrollNotification n, int page) {
    // Vuốt tiếp khi đã hết danh sách: đi xuống ở trang trên, lên ở trang dưới.
    if (n.metrics.axis != Axis.vertical) return false;
    if (page == 0 && n.overscroll > 8) {
      _goTo(1);
    } else if (page == 1 && n.overscroll < -8) {
      _goTo(0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget dot(bool on) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 5,
          height: on ? 16 : 5,
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: scheme.onSurface.withValues(alpha: on ? 0.55 : 0.2),
            borderRadius: BorderRadius.circular(99),
          ),
        );
    return Stack(
      children: [
        PageView(
          controller: _page,
          scrollDirection: Axis.vertical,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            NotificationListener<OverscrollNotification>(
              onNotification: (n) => _onOverscroll(n, 0),
              child: widget.top,
            ),
            NotificationListener<OverscrollNotification>(
              onNotification: (n) => _onOverscroll(n, 1),
              child: widget.bottom,
            ),
          ],
        ),
        // Hai chấm báo đang ở trang nào của mục này.
        Positioned(
          right: 4,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [dot(_current == 0), dot(_current == 1)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
