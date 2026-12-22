import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../settings/widgets/reading_surface.dart';
import 'library_book_cover.dart';
import '../models/library_models.dart';

/// Mở sách: bìa sách lắc lư bay ra giữa màn hình, mở bìa ra, rồi phóng to dần
/// vào giao diện đọc. Thoát thì giữ kiểu kéo rèm của [ReadingPageRoute].
class BookOpenRoute<T> extends ReadingPageRoute<T> {
  BookOpenRoute({required super.builder, required this.cover});

  /// Bìa sách vẽ theo cỡ (rộng, cao) cho hiệu ứng bay.
  final Widget Function(double width, double height) cover;

  /// Bìa của sách trong thư viện chính.
  static Widget Function(double, double) coverOf(LibraryBook book) =>
      (w, h) => LibraryBookCoverThumbnail(
            title: book.title,
            author: book.author,
            coverPath: book.coverPath,
            coverTemplateKey: book.coverTemplateKey,
            coverAccentArgb: book.coverAccentArgb,
            width: w,
            height: h,
            cornerRadius: 6,
          );

  @override
  Duration get transitionDuration => const Duration(milliseconds: 1300);

  /// Trang phía sau đứng yên (mặc định Flutter đẩy nó trượt sang trái).
  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      (context, animation, secondaryAnimation, allowSnapshotting, child) =>
          child;

  static const double _w = 190;
  static const double _h = 270;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // Xong hoặc đang đóng: bỏ hết phép biến đổi (tránh méo 3D còn sót).
        if (animation.isCompleted ||
            animation.status == AnimationStatus.reverse ||
            animation.isDismissed) {
          return super.buildTransitions(
              context, animation, secondaryAnimation, child!);
        }
        final v = animation.value;
        final size = MediaQuery.sizeOf(context);
        double seg(double a, double b, [Curve c = Curves.linear]) =>
            c.transform(((v - a) / (b - a)).clamp(0.0, 1.0));

        final fly = seg(0, 0.28, Curves.easeOutCubic); // bay ra giữa
        final wobbleT = seg(0.1, 0.5); // lắc lư tắt dần
        final wobble =
            0.16 * math.sin(wobbleT * math.pi * 5) * (1 - wobbleT);
        final grow = 0.45 + 0.55 * seg(0, 0.4, Curves.easeOutBack);
        final open = seg(0.48, 0.68, Curves.easeInOutCubic) * math.pi * 0.62;
        final zoomTarget = math.max(size.width / _w, size.height / _h) * 1.5;
        final zoom = 1 + (zoomTarget - 1) * seg(0.66, 1, Curves.easeInCubic);
        final groupOpacity = (fly * 4).clamp(0.0, 1.0) *
            (1 - seg(0.88, 1, Curves.easeIn));
        final readerOpacity = seg(0.78, 0.98, Curves.easeIn);
        final dim = 0.5 * seg(0, 0.25) * (1 - seg(0.8, 1));

        final coverWidget = ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(width: _w, height: _h, child: cover(_w, _h)),
        );
        final page = Container(
          width: _w,
          height: _h,
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 18),
          decoration: BoxDecoration(
            color: const Color(0xFFF4ECDD),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 9; i++)
                Container(
                  height: 5,
                  width: i % 4 == 3 ? 90 : double.infinity,
                  margin: const EdgeInsets.only(bottom: 11),
                  decoration: BoxDecoration(
                    color: const Color(0x22000000),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        );
        final back = Container(
          width: _w,
          height: _h,
          decoration: BoxDecoration(
            color: const Color(0xFFE6DBC6),
            borderRadius: BorderRadius.circular(6),
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: dim)),
            ),
            Opacity(opacity: readerOpacity, child: child),
            if (groupOpacity > 0)
              IgnorePointer(
                child: Opacity(
                  opacity: groupOpacity,
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(0, (1 - fly) * size.height * 0.3),
                      child: Transform.scale(
                        scale: grow * zoom,
                        child: Transform.rotate(
                          angle: wobble,
                          child: SizedBox(
                            width: _w,
                            height: _h,
                            child: Stack(
                              children: [
                                page,
                                Transform(
                                  alignment: Alignment.centerLeft,
                                  transform: Matrix4.identity()
                                    ..setEntry(3, 2, 0.0011)
                                    ..rotateY(-open),
                                  child: open > math.pi / 2 ? back : coverWidget,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
