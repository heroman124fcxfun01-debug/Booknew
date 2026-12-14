import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';

/// Kệ sách gỗ 3D, port từ `LibraryBookshelf3DCarouselView` bản Kotlin:
/// cuốn giữa quay mặt bìa, hai bên đứng dọc quay gáy, xếp sát nhau.
class LibraryShelf3D extends StatefulWidget {
  const LibraryShelf3D({
    super.key,
    required this.books,
    required this.selectedBookIds,
    required this.onTapBook,
    required this.onMenu,
    this.highlightedBookId,
  });

  final List<LibraryBook> books;
  final Set<String> selectedBookIds;
  final ValueChanged<LibraryBook> onTapBook;
  final ValueChanged<LibraryBook> onMenu;
  final String? highlightedBookId;

  @override
  State<LibraryShelf3D> createState() => _LibraryShelf3DState();
}

const _spinePalettes = <List<Color>>[
  [Color(0xFF2B56C5), Color(0xFF1A378A)],
  [Color(0xFFB8543B), Color(0xFF7D3120)],
  [Color(0xFF257157), Color(0xFF154736)],
  [Color(0xFF5C43A4), Color(0xFF392670)],
  [Color(0xFF3C4959), Color(0xFF222B36)],
  [Color(0xFF9C6644), Color(0xFF663F26)],
];

int _hash(String s) => s.hashCode & 0x7fffffff;

class _LibraryShelf3DState extends State<LibraryShelf3D>
    with SingleTickerProviderStateMixin {
  /// Vị trí lướt tính theo số cuốn (không giới hạn trong 0..1).
  late final AnimationController _pos = AnimationController.unbounded(vsync: this);

  int get _last => widget.books.length - 1;
  int get _active => _pos.value.round().clamp(0, math.max(0, _last));

  @override
  void didUpdateWidget(covariant LibraryShelf3D old) {
    super.didUpdateWidget(old);
    final id = widget.highlightedBookId;
    if (id != null && id != old.highlightedBookId) {
      final i = widget.books.indexWhere((b) => b.id == id);
      if (i >= 0) _glideTo(i);
    }
    if (_pos.value > _last) _pos.value = math.max(0, _last).toDouble();
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  void _glideTo(int index) {
    final distance = (index - _pos.value).abs();
    _pos.animateTo(
      index.toDouble(),
      duration: Duration(milliseconds: (320 + distance * 90).clamp(320, 1100).round()),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      var coverW = math.min(210.0, math.max(150.0, width * 0.58));
      // Màn thấp thì thu nhỏ sách để phần thông tin bên dưới không bị cắt.
      final room = box.maxHeight - 230;
      if (room > 120) coverW = math.min(coverW, room * 50 / 72);
      final coverH = coverW * 72 / 50;
      final shelfH = coverH + 54;
      final pitch = coverW * 0.62;
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 112),
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => _pos.stop(),
              onHorizontalDragUpdate: (d) {
                _pos.value = (_pos.value - d.delta.dx / pitch).clamp(-0.4, _last + 0.4);
              },
              onHorizontalDragEnd: (d) {
                final velocity = -(d.primaryVelocity ?? 0) / pitch;
                _glideTo((_pos.value + velocity * 0.22).round().clamp(0, _last));
              },
              child: SizedBox(
                height: shelfH,
                width: width,
                child: CustomPaint(
                  painter: _ShelfPainter(context.neo.isDark, context.neo.inkBorder),
                  child: AnimatedBuilder(
                    animation: _pos,
                    builder: (context, _) => _books(width, coverW, coverH, shelfH),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _pos,
              builder: (context, _) => _footer(widget.books[_active]),
            ),
          ],
        ),
      );
    });
  }

  Widget _books(double width, double coverW, double coverH, double shelfH) {
    final pos = _pos.value;
    final center = pos.round();
    // Vẽ từ ngoài vào trong để cuốn giữa nằm trên cùng.
    final indexes = [
      for (var i = center - 8; i <= center + 8; i++)
        if (i >= 0 && i <= _last) i
    ]..sort((a, b) => (b - pos).abs().compareTo((a - pos).abs()));
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [for (final i in indexes) _book(i, i - pos, width, coverW, coverH, shelfH)],
    );
  }

  Widget _book(int index, double offset, double width, double coverW, double coverH, double shelfH) {
    final book = widget.books[index];
    final h = _hash(book.title);
    final palette = _spinePalettes[h % _spinePalettes.length];
    final t = offset.abs().clamp(0.0, 1.0);
    final stand = t * t * (3 - 2 * t); // 0 = quay bìa, 1 = đứng gáy
    final thickness = 30 + (book.chapterCount.clamp(0, 400) / 400) * 6 + (h % 5) * 0.6;
    final bookH = coverH + ((h % 5) - 2) * 2.5 * stand;
    final side = offset.sign;
    final extra = math.max(0.0, offset.abs() - 1);
    // Tâm của cuốn sách trên kệ.
    final dx = side * ((coverW * 0.5 + thickness * 0.5 + 2) * stand + extra * (thickness + 8));
    final visibleW = coverW * (1 - stand) + thickness * stand;
    final spineW = thickness * stand;
    final coverVisible = math.max(0.0, visibleW - spineW);
    final left = width / 2 + dx - visibleW / 2;
    final selected = widget.selectedBookIds.contains(book.id);

    return Positioned(
      left: left,
      bottom: 24 - 2 * stand,
      width: visibleW + 8,
      height: bookH,
      child: GestureDetector(
        onTap: () => index == _active ? widget.onTapBook(book) : _glideTo(index),
        onLongPress: () {
          _glideTo(index);
          widget.onMenu(book);
        },
        child: Stack(
          children: [
            // Cạnh trang giấy bên phải khi sách nằm giữa.
            if (stand < 0.3)
              Positioned(
                right: 0,
                top: 4,
                bottom: 4,
                width: 9,
                child: Opacity(
                  opacity: (1 - stand / 0.3).clamp(0.0, 1.0),
                  child: CustomPaint(painter: _PageEdgePainter(palette[1])),
                ),
              ),
            if (spineW > 1)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: spineW,
                child: _Spine(title: book.title, colors: palette),
              ),
            if (coverVisible > 1)
              Positioned(
                left: spineW,
                top: 0,
                bottom: 0,
                width: coverVisible,
                child: ClipRect(
                  child: FittedBox(
                    // Bìa bị ép ngang dần như đang xoay vào trong.
                    fit: BoxFit.fill,
                    child: SizedBox(
                      width: coverW,
                      height: bookH,
                      child: _CoverFace(book: book, fallback: palette),
                    ),
                  ),
                ),
              ),
            if (selected)
              const Positioned(
                left: 6,
                top: 6,
                child: Icon(Icons.check_circle_rounded, color: Colors.white, size: 22),
              ),
          ],
        ),
      ),
    );
  }

  Widget _footer(LibraryBook book) {
    final cs = Theme.of(context).colorScheme;
    final neo = context.neo;
    final chapter = (book.lastChapterIndex + 1).clamp(1, math.max(1, book.chapterCount));
    Widget pill(Widget child, {Color? fill, VoidCallback? onTap}) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: fill ?? neo.secondaryPaper,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: neo.inkBorder, width: 1.4),
            ),
            child: child,
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 14, 32, 0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              pill(Text('${_active + 1} / ${widget.books.length}',
                  style: const TextStyle(fontSize: 12))),
              const SizedBox(width: 8),
              pill(
                  Text('Ch. $chapter/${book.chapterCount}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFFD32F2F))),
                  fill: const Color(0x22EF4444)),
              const SizedBox(width: 8),
              pill(const Icon(Icons.more_vert_rounded, size: 16),
                  onTap: () => widget.onMenu(book)),
            ],
          ),
          const SizedBox(height: 8),
          Text(book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: LinearProgressIndicator(
                    value: book.progressPercent / 100,
                    minHeight: 6,
                    color: const Color(0xFFD32F2F),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('${book.progressPercent}%', style: const TextStyle(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoverFace extends StatelessWidget {
  const _CoverFace({required this.book, required this.fallback});

  final LibraryBook book;
  final List<Color> fallback;

  @override
  Widget build(BuildContext context) {
    final path = book.coverPath;
    final hasImage = path != null && path.isNotEmpty && File(path).existsSync();
    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(2), right: Radius.circular(8)),
        border: Border.all(color: context.neo.inkBorder, width: 1.4),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(2), right: Radius.circular(8)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            LayoutBuilder(
              builder: (context, box) => hasImage
                  ? Image.file(File(path), fit: BoxFit.cover)
                  : LibraryBookCoverThumbnail(
                      title: book.title,
                      author: book.author,
                      coverPath: book.coverPath,
                      coverTemplateKey: book.coverTemplateKey,
                      coverAccentArgb: book.coverAccentArgb,
                      width: box.maxWidth,
                      height: box.maxHeight,
                      cornerRadius: 2,
                      showFullTypography: true,
                    ),
            ),
            // Rãnh gáy bìa cứng.
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 11,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Color(0x29FFFFFF),
                    Color(0x00000000),
                    Color(0x2E000000),
                    Color(0x1AFFFFFF),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Spine extends StatelessWidget {
  const _Spine({required this.title, required this.colors});

  final String title;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    const band = SizedBox(
        height: 3, width: double.infinity, child: ColoredBox(color: Color(0xCCE7C780)));
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [colors[1], colors[0], colors[1]]),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: context.neo.inkBorder, width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          band,
          const SizedBox(height: 3),
          band,
          Expanded(
            child: Center(
              child: RotatedBox(
                quarterTurns: 3,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          band,
          const SizedBox(height: 3),
          band,
        ],
      ),
    );
  }
}

class _PageEdgePainter extends CustomPainter {
  _PageEdgePainter(this.back);
  final Color back;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(2)),
      Paint()..color = back,
    );
    canvas.drawRect(Rect.fromLTWH(0, 2, size.width - 2.5, size.height - 4),
        Paint()..color = const Color(0xFFF3EBDA));
    final line = Paint()
      ..color = const Color(0x618C7A60)
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 3; i++) {
      final x = (size.width - 2.5) * i / 4;
      canvas.drawLine(Offset(x, 3), Offset(x, size.height - 3), line);
    }
  }

  @override
  bool shouldRepaint(covariant _PageEdgePainter old) => old.back != back;
}

class _ShelfPainter extends CustomPainter {
  _ShelfPainter(this.dark, this.ink);
  final bool dark;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    void band(Rect r, List<Color> colors) => canvas.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors)
                .createShader(r),
        );
    const rail = 12.0, deck = 14.0, face = 13.0;
    final plankY = size.height - deck - face;

    band(
      Offset.zero & size,
      dark
          ? const [Color(0xFF18120E), Color(0xFF231B15), Color(0xFF2D231B)]
          : const [Color(0xFFE3D2BA), Color(0xFFEFE4D3), Color(0xFFF6EFE2)],
    );
    final groove = Paint()
      ..color = dark ? const Color(0x38000000) : const Color(0x249C7B56)
      ..strokeWidth = 1;
    for (var i = 1; i < 7; i++) {
      final x = size.width * i / 7;
      canvas.drawLine(Offset(x, rail), Offset(x, plankY), groove);
    }
    final glow = Offset.zero & size;
    canvas.drawRect(
      glow,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.1),
          radius: 0.6,
          colors: [
            (dark ? const Color(0xFFFFD8A8) : Colors.white).withValues(alpha: dark ? 0.10 : 0.34),
            Colors.transparent,
          ],
        ).createShader(glow),
    );
    band(Rect.fromLTWH(0, rail, size.width, size.height * 0.18),
        [Color(dark ? 0x80000000 : 0x33000000), Colors.transparent]);
    band(
        Rect.fromLTWH(0, 0, size.width, rail),
        dark
            ? const [Color(0xFF47372B), Color(0xFF30241C)]
            : const [Color(0xFFDFBE96), Color(0xFFC4996A)]);
    band(
        Rect.fromLTWH(0, plankY, size.width, deck),
        dark
            ? const [Color(0xFF534031), Color(0xFF6B5341)]
            : const [Color(0xFFD9B284), Color(0xFFEAD0AC)]);
    band(
        Rect.fromLTWH(0, plankY + deck, size.width, face),
        dark
            ? const [Color(0xFF33261C), Color(0xFF30241C)]
            : const [Color(0xFFB58654), Color(0xFFC4996A)]);
    final edge = Paint()
      ..color = ink.withValues(alpha: 0.65)
      ..strokeWidth = 1.4;
    for (final y in [0.8, rail, plankY, size.height - 0.8]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), edge);
    }
    canvas.drawOval(Rect.fromLTWH(size.width * 0.25, plankY + 1, size.width * 0.5, 9),
        Paint()..color = Color(dark ? 0x8F000000 : 0x3D000000));
  }

  @override
  bool shouldRepaint(covariant _ShelfPainter old) => old.dark != dark;
}
