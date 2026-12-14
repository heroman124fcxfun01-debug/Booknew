import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

/// Trang đọc và sửa sách: bảng giữ nền đặc và không nhân cỡ chữ của app (chữ
/// trong sách chỉnh riêng ở cài đặt đọc).
class ReadingPageRoute<T> extends MaterialPageRoute<T> {
  ReadingPageRoute({required super.builder});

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
