import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/app_appearance.dart';

/// Thu phóng cả app và chỉnh cỡ chữ, đặt trong `MaterialApp.builder`.
class AppScale extends StatelessWidget {
  const AppScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppAppearance.instance,
      child: child,
      builder: (context, child) {
        final appearance = AppAppearance.instance;
        final scale = appearance.uiScale;
        final media = MediaQuery.of(context);
        // Cỡ chữ máy chỉ được thu nhỏ, không phóng to, để chữ không tràn khung.
        final system = math.min(media.textScaler.scale(100) / 100, 1.0);
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(
                constraints.maxWidth / scale, constraints.maxHeight / scale);
            return FittedBox(
              fit: BoxFit.fill,
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(
                size: size,
                child: MediaQuery(
                  data: media.copyWith(
                    size: size,
                    devicePixelRatio: media.devicePixelRatio * scale,
                    padding: media.padding / scale,
                    viewPadding: media.viewPadding / scale,
                    viewInsets: media.viewInsets / scale,
                    textScaler:
                        TextScaler.linear(system * appearance.textScale),
                  ),
                  child: child!,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
