import 'package:flutter/material.dart';

/// Thanh dọc bên phải, nắm kéo để lướt nhanh qua danh sách dài (mục lục).
class FastScrollbar extends StatelessWidget {
  const FastScrollbar({super.key, required this.controller, required this.child, this.color});

  final ScrollController controller;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return RawScrollbar(
      controller: controller,
      thumbVisibility: true,
      interactive: true,
      thickness: 9,
      minThumbLength: 56,
      radius: const Radius.circular(99),
      thumbColor: color ?? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
      // Tắt thanh cuộn mặc định để khỏi hiện hai thanh.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: child,
      ),
    );
  }
}
