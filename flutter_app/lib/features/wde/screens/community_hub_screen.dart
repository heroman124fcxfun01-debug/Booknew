import 'package:flutter/material.dart';
import '../../../core/widgets/neo_controls.dart';

/// Mục Cộng đồng: mặc định hiện Cleanbook; nút hai chiều bên phải tiêu đề
/// chuyển sang Cộng đồng và quay lại. Cả hai giữ nguyên trạng thái.
class CommunityHubScreen extends StatefulWidget {
  const CommunityHubScreen({
    super.key,
    required this.main,
    required this.other,
  });

  /// Cleanbook (hiện trước) và Cộng đồng; nhận nút chuyển mục.
  final Widget Function(Widget modeSwitch) main;
  final Widget Function(Widget modeSwitch) other;

  @override
  State<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends State<CommunityHubScreen> {
  int _index = 0;
  bool _otherVisited = false;

  Widget _switch(BuildContext context, String label) => GestureDetector(
        onTap: () => setState(() => _index = _index == 0 ? 1 : 0),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: neoRaised(context, radius: 99),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.swap_horiz_rounded, size: 17),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_index == 1) _otherVisited = true;
    return IndexedStack(
      index: _index,
      children: [
        widget.main(_switch(context, 'Cộng đồng')),
        _otherVisited
            ? widget.other(_switch(context, 'Cleanbook'))
            : const SizedBox.shrink(),
      ],
    );
  }
}
