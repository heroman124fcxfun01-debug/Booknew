import 'package:flutter/material.dart';
import '../../../core/widgets/circle_reveal_hub.dart';

/// Mục Thư viện: nút hai chiều ở dòng tiêu đề chuyển giữa thư viện sách và
/// thư viện mở rộng, trang mới nở tròn ra từ chính nút đó.
class LibraryHubScreen extends StatelessWidget {
  const LibraryHubScreen({
    super.key,
    required this.main,
    required this.extended,
  });

  final Widget Function(Widget modeSwitch) main;
  final Widget Function(Widget modeSwitch) extended;

  @override
  Widget build(BuildContext context) => CircleRevealHub(
        first: main,
        second: extended,
        firstSwitchLabel: 'Mở rộng',
        secondSwitchLabel: 'Thư viện',
        firstSwitchIcon: Icons.extension_rounded,
        secondSwitchIcon: Icons.auto_stories_rounded,
      );
}
