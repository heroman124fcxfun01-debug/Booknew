import 'package:flutter/material.dart';
import 'neo_droplet_segmented.dart';

/// Viên thuốc dài ở đầu trang để chuyển qua lại giữa hai mục.
class HubPill extends StatelessWidget {
  const HubPill({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.height = 42,
    this.maxWidth = 340,
  });

  final double height;
  final double maxWidth;

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: NeoDropletSegmented<int>(
              height: height,
              values: [for (var i = 0; i < labels.length; i++) i],
              selected: index,
              labelOf: (i) => labels[i],
              onChanged: onChanged,
            ),
          ),
        ),
      ),
    );
  }
}
