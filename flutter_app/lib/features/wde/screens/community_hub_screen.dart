import 'package:flutter/material.dart';
import '../../../core/widgets/circle_reveal_hub.dart';

/// Mục Cộng đồng: mặc định hiện Cleanbook; nút hai chiều chuyển sang Cộng
/// đồng, trang mới nở tròn ra từ chính nút đó.
class CommunityHubScreen extends StatelessWidget {
  const CommunityHubScreen({
    super.key,
    required this.main,
    required this.other,
  });

  final Widget Function(Widget modeSwitch) main;
  final Widget Function(Widget modeSwitch) other;

  @override
  Widget build(BuildContext context) => CircleRevealHub(
        first: main,
        second: other,
        firstSwitchLabel: 'Cộng đồng',
        secondSwitchLabel: 'Cleanbook',
        firstSwitchIcon: Icons.groups_rounded,
        secondSwitchIcon: Icons.cleaning_services_rounded,
      );
}
