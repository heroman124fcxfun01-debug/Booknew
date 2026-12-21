import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Trang đọc và sửa sách: bảng giữ nền đặc và không nhân cỡ chữ của app (chữ
/// trong sách chỉnh riêng ở cài đặt đọc).
class ReadingPageRoute<T> extends MaterialPageRoute<T> {
  ReadingPageRoute({required super.builder});

  // Mở nhanh, đóng còn nhanh hơn một chút.
  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  /// Mở sách: bìa lật mở quanh gáy (mép trái) để lộ trang đọc; thoát thì
  /// gập lại như đóng sách (cùng hiệu ứng chạy ngược).
  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final t = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) {
        final v = t.value;
        // Mở xong thì trả trang về nguyên bản (không giữ ma trận phối cảnh).
        if (animation.isCompleted) return child!;
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(-(1 - v) * 1.45);
        return Opacity(
          opacity: (v * 2.2).clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: m,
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
