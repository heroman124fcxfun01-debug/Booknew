import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Trang đọc và sửa sách: bảng giữ nền đặc và không nhân cỡ chữ của app (chữ
/// trong sách chỉnh riêng ở cài đặt đọc).
class ReadingPageRoute<T> extends MaterialPageRoute<T> {
  ReadingPageRoute({required super.builder});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 380);

  /// Mở sách: quyển sách nhảy ra giữa rồi phóng to ra kín màn hình.
  /// Thoát: trang kéo nhẹ xuống một chút rồi nảy vút lên như kéo rèm, biến mất.
  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final v = animation.value;
        if (animation.isCompleted) return child!;
        if (animation.status == AnimationStatus.reverse ||
            animation.isDismissed) {
          final p = (1 - v).clamp(0.0, 1.0); // 0 → 1 khi đóng
          final y = 0.08 * math.sin(math.pi * p) * (1 - p) - 1.1 * p * p * p;
          return FractionalTranslation(
            translation: Offset(0, y),
            child: child,
          );
        }
        final t = Curves.easeOutBack.transform(v.clamp(0.0, 1.0));
        return Opacity(
          opacity: (v * 3).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.3 + 0.7 * t,
            alignment: Alignment.center,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget buildContent(BuildContext context) =>
      _ReadingSurface(builder: super.buildContent);
}

class _ReadingSurface extends StatelessWidget {
  const _ReadingSurface({required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final system = math.min(
        MediaQueryData.fromView(View.of(context)).textScaler.scale(100) / 100,
        1.0);
    return Theme(
      data: BooknewTheme.of(Theme.of(context).brightness, solid: true),
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(system)),
        child: Builder(builder: builder),
      ),
    );
  }
}
