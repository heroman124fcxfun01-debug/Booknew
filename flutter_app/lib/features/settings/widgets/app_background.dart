import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import '../data/app_appearance.dart';

/// Vẽ màu + ảnh nền phía sau một trang.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    // Luôn giữ đúng hai lớp để đổi nền không làm mất trạng thái của trang.
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: AppAppearance.instance,
            builder: (context, _) {
              final appearance = AppAppearance.instance;
              if (!appearance.hasImage) return const SizedBox.shrink();
              return ColoredBox(
                color: appearance.baseColor(brightness),
                child: RawImage(
                  image: appearance.backdrop,
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.cover,
                  opacity: AlwaysStoppedAnimation(appearance.imageOpacity),
                ),
              );
            },
          ),
        ),
        child,
      ],
    );
  }
}

/// Mỗi trang tự mang nền của mình, nên lúc chuyển trang không nhìn xuyên
/// sang trang cũ.
class BackdropTransitionsBuilder extends CupertinoPageTransitionsBuilder {
  const BackdropTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      super.buildTransitions<T>(route, context, animation, secondaryAnimation,
          AppBackground(child: child));
}
