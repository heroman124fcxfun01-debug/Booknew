import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../features/library/models/library_models.dart';
import '../../features/library/widgets/library_book_cover.dart';
import '../theme/app_theme.dart';

/// Đĩa than quay ở góc màn chính khi đang nghe sách, chạm để mở lại sách.
class VinylAudioDisc extends StatefulWidget {
  const VinylAudioDisc({
    super.key,
    required this.book,
    required this.playing,
    required this.onTap,
  });

  final LibraryBook book;
  final bool playing;
  final VoidCallback onTap;

  @override
  State<VinylAudioDisc> createState() => _VinylAudioDiscState();
}

class _VinylAudioDiscState extends State<VinylAudioDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 7500));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _spin.repeat();
  }

  @override
  void didUpdateWidget(VinylAudioDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_spin.isAnimating) _spin.repeat();
    if (!widget.playing) _spin.stop();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final book = widget.book;
    final path = book.coverPath;
    final Widget cover = path != null && File(path).existsSync()
        ? Image.file(File(path), fit: BoxFit.cover, cacheWidth: 200)
        : BookCoverArt(
            template: BookCoverTemplate.forTitle(book.title),
            title: book.title,
            author: book.author,
          );

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: neo.inkBorder, width: 1.5),
          boxShadow: [
            BoxShadow(color: neo.hardShadow, offset: const Offset(3.5, 3.5)),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            RotationTransition(
              turns: _spin,
              child: CustomPaint(
                size: const Size.square(57),
                painter: const _GroovePainter(),
                child: SizedBox(
                  width: 57,
                  height: 57,
                  child: Center(
                    child: Container(
                      width: 33,
                      height: 33,
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xFFE8C27A), width: 1.5),
                      ),
                      child: ClipOval(child: cover),
                    ),
                  ),
                ),
              ),
            ),
            const CircleAvatar(radius: 4, backgroundColor: Color(0xFF111115)),
            // Kim đọc: hạ xuống đĩa khi đang phát.
            Positioned(
              right: 8,
              top: 6,
              child: AnimatedRotation(
                turns: widget.playing ? 0 : -0.05,
                duration: const Duration(milliseconds: 280),
                alignment: Alignment.topCenter,
                child: Transform.rotate(
                  angle: math.pi / 9,
                  alignment: Alignment.topCenter,
                  child: Column(
                    children: [
                      const CircleAvatar(
                          radius: 3, backgroundColor: Color(0xFFEDEDED)),
                      Container(
                          width: 2,
                          height: 13,
                          color: const Color(0xFFD9D9D9)),
                      Container(
                          width: 3.5,
                          height: 9,
                          color: const Color(0xFFF5B82E)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroovePainter extends CustomPainter {
  const _GroovePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF111115));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    const rings = [0.92, 0.85, 0.78, 0.71, 0.64];
    for (var i = 0; i < rings.length; i++) {
      line.color = i.isEven ? const Color(0x26FFFFFF) : const Color(0x1AF5B82E);
      canvas.drawCircle(center, radius * rings[i], line);
    }
    // Hai vệt bóng để thấy đĩa đang quay.
    line
      ..color = const Color(0x30FFFFFF)
      ..strokeWidth = 5;
    final arc = Rect.fromCircle(center: center, radius: radius * 0.78);
    canvas.drawArc(arc, 0.3, 0.6, false, line);
    canvas.drawArc(arc, math.pi + 0.3, 0.6, false, line);
  }

  @override
  bool shouldRepaint(_GroovePainter oldDelegate) => false;
}
