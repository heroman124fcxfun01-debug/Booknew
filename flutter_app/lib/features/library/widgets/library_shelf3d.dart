import 'book_spine_shading.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../core/theme/app_theme.dart';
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

/// Trượt tiếp theo đúng đà ngón tay: vuốt nhanh chạy nhanh, vuốt chậm trôi chậm.
/// [velocity] tính bằng cuốn/giây; [slow]/[fast] là độ căng lò xo ở hai đầu tốc độ.
void _springTo(AnimationController pos, double target, double velocity,
    {required double slow, required double fast}) {
  final speed = (velocity.abs() / 7).clamp(0.0, 1.0);
  final omega = slow + (fast - slow) * speed;
  // Chặn đà quá lớn để không văng khỏi cuốn đầu/cuối.
  final limit = omega * ((target - pos.value).abs() + 0.6);
  final spring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: omega * omega);
  pos
      .animateWith(SpringSimulation(
        spring,
        pos.value,
        target,
        velocity.clamp(-limit, limit).toDouble(),
        tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
      ))
      .then((_) => pos.value = target);
}

/// Tốc độ ngón tay (điểm/giây) từ mức này mới là "giật" để bay nhiều cuốn.
const _flickSpeed = 2600.0;

/// Cuốn sẽ dừng lại sau khi buông tay. Vuốt thường chỉ qua đúng một cuốn;
/// giật mạnh thì càng nhanh bay càng xa.
///
/// [moved]: số cuốn đã kéo (có dấu); [velocity]: điểm/giây, dương là sang cuốn sau.
int shelfTarget({
  required int start,
  required double moved,
  required double velocity,
  required int last,
}) {
  final speed = velocity.abs();
  var step = 0;
  if (speed >= _flickSpeed) {
    step = velocity.sign.toInt() * (2 + (speed - _flickSpeed) ~/ 500);
  } else if (speed > 250) {
    step = velocity.sign.toInt();
  } else if (moved.abs() > 0.35) {
    step = moved.sign.toInt();
  }
  return (start + step).clamp(0, math.max(0, last));
}

class _LibraryShelf3DState extends State<LibraryShelf3D>
    with SingleTickerProviderStateMixin {
  /// Vị trí lướt tính theo số cuốn (không giới hạn trong 0..1).
  late final AnimationController _pos = AnimationController.unbounded(vsync: this);

  /// Bìa và gáy chỉ dựng một lần, mỗi khung hình chỉ đổi phép xoay cho mượt.
  final _faces = <String, Widget>{};
  final _spines = <String, Widget>{};

  double _dragStart = 0;

  int get _last => widget.books.length - 1;
  int get _active => _pos.value.round().clamp(0, math.max(0, _last));

  @override
  void didUpdateWidget(covariant LibraryShelf3D old) {
    super.didUpdateWidget(old);
    _faces.clear();
    _spines.clear();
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

  /// [velocity]: điểm/giây, dương là sang cuốn sau.
  void _release(double velocity, double pitch) {
    final start = _dragStart.round();
    final target = shelfTarget(
      start: start,
      moved: _pos.value - _dragStart,
      velocity: velocity,
      last: _last,
    );
    final distance = (target - _pos.value).abs();
    if ((target - start).abs() > 1) {
      // Bay qua nhiều cuốn: chạy liên tục rồi chậm dần.
      _pos.animateTo(
        target.toDouble(),
        duration: Duration(
            milliseconds: (450 + distance * 130).clamp(450, 2000).round()),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    // Một cuốn: lò xo mềm, không vọt quá cuốn đích.
    const omega = 6.5;
    final limit = omega * distance;
    _pos
        .animateWith(SpringSimulation(
          SpringDescription.withDampingRatio(
              mass: 1, stiffness: omega * omega),
          _pos.value,
          target.toDouble(),
          (velocity / pitch).clamp(-limit, limit).toDouble(),
          tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
        ))
        .then((_) => _pos.value = target.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      var coverW = math.min(210.0, math.max(150.0, width * 0.58));
      // Màn thấp thì thu nhỏ sách để phần thông tin bên dưới không bị cắt.
      final room = box.maxHeight - 242;
      if (room > 120) coverW = math.min(coverW, room * 50 / 72);
      final coverH = coverW * 72 / 50;
      // Chừa thêm phía trên cho đèn.
      final shelfH = coverH + 66;
      final pitch = coverW * 0.62;
      // Còn dư chỗ (như trong bộ sưu tập) thì đặt kệ giữa phần nhìn thấy,
      // không dính sát mép trên.
      final visible =
          box.hasBoundedHeight ? math.max(0.0, box.maxHeight - 112) : 0.0;
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 112),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: visible),
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) {
                  _pos.stop();
                  _dragStart = _pos.value;
                },
                // Kéo chậm thì sách đi theo ngón tay, tối đa một cuốn.
                onHorizontalDragUpdate: (d) {
                  _pos.value = (_pos.value - d.delta.dx / (coverW * 0.95))
                      .clamp(_dragStart - 1, _dragStart + 1)
                      .clamp(-0.4, _last + 0.4);
                },
                onHorizontalDragEnd: (d) =>
                    _release(-(d.primaryVelocity ?? 0), pitch),
                child: SizedBox(
                  height: shelfH,
                  width: width,
                  child: CustomPaint(
                    painter: _ShelfPainter(context.neo.isDark, context.neo.inkBorder),
                    foregroundPainter: _LampPainter(context.neo.isDark),
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _pos,
                        builder: (context, _) =>
                            _books(width, coverW, coverH, shelfH),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _pos,
                builder: (context, _) => _bookFooter(context, widget.books[_active],
                    _active, widget.books.length, widget.onMenu),
              ),
          ],
          ),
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
    // Tâm cuốn sách trên kệ: hai bên xếp khít gáy như bản cũ.
    // Pha thêm chuyển động thẳng để sách không khựng lại ở giữa khi lướt dài.
    final ramp = t * 0.65 + stand * 0.35;
    final dx = side * ((coverW * 0.5 + 28) * ramp + extra * 42);
    final scale = 1 - stand * 0.06 - math.min(extra, 3) * 0.008;
    // Xoay dần quanh trục đứng tới 83°, đi qua 45° thì thấy cả bìa lẫn gáy.
    // Bên phải xoay ngược lại để hai bên đối xứng, bìa cùng hướng vào giữa.
    final mirrored = offset > 0;
    final turn = mirrored ? 1.0 : -1.0;
    final angle = turn * stand * 83 * math.pi / 180;
    final selected = widget.selectedBookIds.contains(book.id);

    Matrix4 face() => Matrix4.identity()
      ..setEntry(3, 2, 0.0011)
      ..multiply(Matrix4.rotationY(angle));

    final front = face()
      ..multiply(Matrix4.translationValues(0, 0, -thickness / 2));
    // Gáy gắn vào mép ngoài của bìa (trái hoặc phải), vuông góc ra phía sau.
    final spine = face()
      ..multiply(Matrix4.translationValues(turn * coverW / 2, 0,
          -turn * thickness / 2))
      ..multiply(Matrix4.rotationY(-turn * math.pi / 2))
      ..multiply(Matrix4.translationValues(coverW / 2, 0, 0));
    final center = Offset(coverW / 2, bookH / 2);
    // Sách đang lật được nhấc nhẹ lên khỏi ván rồi đặt xuống.
    final lift = math.sin(t * math.pi) * 10;

    return Positioned(
      key: ValueKey(book.id),
      left: width / 2 + dx - coverW / 2,
      bottom: 24 - 2 * stand + lift,
      width: coverW,
      height: bookH,
      child: GestureDetector(
        onTap: () => index == _active ? widget.onTapBook(book) : _glideTo(index),
        onLongPress: () {
          _glideTo(index);
          widget.onMenu(book);
        },
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.bottomCenter,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (stand > 0.01)
                Positioned(
                  key: const ValueKey('spine'),
                  left: 0,
                  top: 0,
                  width: thickness,
                  height: bookH,
                  child: Transform(
                    transform: spine,
                    origin: center,
                    child: _spines.putIfAbsent(
                        book.id,
                        () => RepaintBoundary(
                            child: _Spine(title: book.title, colors: palette))),
                  ),
                ),
              Positioned.fill(
                key: const ValueKey('front'),
                child: Transform(
                  transform: front,
                  origin: center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Cạnh trang giấy lộ bên phải bìa.
                      if (stand < 0.5)
                        Positioned(
                          key: const ValueKey('pages'),
                          right: -8,
                          top: 4,
                          bottom: 4,
                          width: 10,
                          child: Opacity(
                            // Bên phải gáy nằm ở mép này nên ẩn trang sớm.
                            opacity: (1 - stand * (mirrored ? 8 : 2))
                                .clamp(0.0, 1.0),
                            child: CustomPaint(painter: _PageEdgePainter(palette[1])),
                          ),
                        ),
                      Positioned.fill(
                        key: const ValueKey('cover'),
                        child: _faces.putIfAbsent(
                            book.id,
                            () => RepaintBoundary(
                                child: _CoverFace(book: book, fallback: palette))),
                      ),
                      // Bìa quay nghiêng thì khuất sáng dần.
                      Positioned.fill(
                        key: const ValueKey('shade'),
                        child: IgnorePointer(
                          child: ColoredBox(
                              color: Colors.black.withValues(alpha: 0.35 * stand)),
                        ),
                      ),
                      if (selected)
                        const Positioned(
                          left: 6,
                          top: 6,
                          child: Icon(Icons.check_circle_rounded,
                              color: Colors.white, size: 22),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _bookFooter(BuildContext context, LibraryBook book, int active, int total,
  ValueChanged<LibraryBook> onMenu) {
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
            pill(Text('${active + 1} / $total',
                style: const TextStyle(fontSize: 12))),
            const SizedBox(width: 8),
            pill(
                Text('Ch. $chapter/${book.chapterCount}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFFD32F2F))),
                fill: const Color(0x22EF4444)),
            const SizedBox(width: 8),
            pill(const Icon(Icons.more_vert_rounded, size: 16),
                onTap: () => onMenu(book)),
          ],
        ),
        const SizedBox(height: 8),
        // Tên sách và tác giả nằm gọn trong viên thuốc, cùng kiểu các nút phía trên.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: neo.secondaryPaper,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: neo.inkBorder, width: 1.4),
          ),
          child: Column(
            children: [
              Text(book.title,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(book.author,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5, color: cs.onSurfaceVariant)),
            ],
          ),
        ),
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
                  backgroundColor: const Color(0xFFFFF1B8),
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

class _CoverFace extends StatelessWidget {
  const _CoverFace({required this.book, required this.fallback});

  final LibraryBook book;
  final List<Color> fallback;

  @override
  Widget build(BuildContext context) {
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
              builder: (context, box) => LibraryBookCoverThumbnail(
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
        children: [
          band,
          const SizedBox(height: 3),
          band,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: const Color(0x99E0B96A), width: 0.9),
                ),
                child: Center(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          band,
          const SizedBox(height: 3),
          band,
        ],
      ),
          ),
          const Positioned.fill(child: BookSpineShading()),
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

/// Đèn kệ sách: một thanh ngang hắt xuống, hai thanh dọc hai bên hắt vào.
class _LampPainter extends CustomPainter {
  _LampPainter(this.dark);
  final bool dark;

  static const _warm = Color(0xFFFFD58A);

  /// Vùng sáng hình bầu dục, mờ dần ra ngoài.
  void _pool(Canvas canvas, Offset center, double rx, double ry, double alpha) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(rx, ry);
    final unit = Rect.fromCircle(center: Offset.zero, radius: 1);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(colors: [
          _warm.withValues(alpha: alpha),
          _warm.withValues(alpha: alpha * 0.45),
          _warm.withValues(alpha: 0),
        ], stops: const [0, 0.45, 1]).createShader(unit),
    );
    canvas.restore();
  }

  /// Thân đèn kim loại, ống sáng và quầng quanh ống.
  void _lamp(Canvas canvas, Rect body, Rect tube) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(tube.inflate(3), const Radius.circular(6)),
      Paint()
        ..color = _warm.withValues(alpha: 0.85)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    final housing = RRect.fromRectAndRadius(body, const Radius.circular(4));
    canvas.drawRRect(housing, Paint()..color = const Color(0xFF4A3B2E));
    canvas.drawRRect(
      housing,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFB99A6B),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tube, const Radius.circular(3)),
      Paint()..color = const Color(0xFFFFF6DC),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // Ánh sáng phủ nhẹ lên cả sách lẫn ván.
    final strength = dark ? 0.30 : 0.22;
    _pool(canvas, Offset(w / 2, 20), w * 0.52, h * 0.78, strength);
    _pool(canvas, Offset(8, h * 0.5), w * 0.26, h * 0.46, strength);
    _pool(canvas, Offset(w - 8, h * 0.5), w * 0.26, h * 0.46, strength);

    final topW = w * 0.56;
    final topX = (w - topW) / 2;
    _lamp(canvas, Rect.fromLTWH(topX, 12, topW, 8),
        Rect.fromLTWH(topX + 8, 18, topW - 16, 4));

    final sideTop = h * 0.2;
    final sideH = h * 0.56;
    _lamp(canvas, Rect.fromLTWH(1, sideTop, 7, sideH),
        Rect.fromLTWH(6, sideTop + 8, 4, sideH - 16));
    _lamp(canvas, Rect.fromLTWH(w - 8, sideTop, 7, sideH),
        Rect.fromLTWH(w - 10, sideTop + 8, 4, sideH - 16));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LampPainter old) => old.dark != dark;
}

/// Chồng "Thẻ bài" vuốt dọc, port từ `LibraryStackedCardDeckView` bản Kotlin:
/// cuốn đang vuốt bay vượt qua đỉnh cuốn kế tiếp rồi mới vòng ra sau chồng.
class LibraryCardDeck3D extends StatefulWidget {
  const LibraryCardDeck3D({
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
  State<LibraryCardDeck3D> createState() => _LibraryCardDeck3DState();
}

class _LibraryCardDeck3DState extends State<LibraryCardDeck3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this);
  double _dragStart = 0;
  final _faces = <String, Widget>{};

  int get _last => widget.books.length - 1;
  int get _active => _pos.value.round().clamp(0, math.max(0, _last));

  @override
  void didUpdateWidget(covariant LibraryCardDeck3D old) {
    super.didUpdateWidget(old);
    _faces.clear();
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
      duration: Duration(
          milliseconds: (380 + distance * 200).clamp(380, 1600).round()),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final stageH = math.max(280.0, box.maxHeight - 96 - 118);
      // Hẹp hơn một chút để hai bên còn chỗ cho nghiên mực và bút lông.
      var coverW = math.min(252.0, math.max(160.0, box.maxWidth * 0.56));
      final coverH = math.min(coverW * 72 / 50, stageH - 84);
      coverW = coverH * 50 / 72;
      final top = ((stageH - coverH) * 0.62).clamp(46.0, 128.0);
      return SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (_) {
                _pos.stop();
                _dragStart = _pos.value;
              },
              onVerticalDragUpdate: (d) {
                // Kéo đằm tay như bản cũ, mỗi cú vuốt tối đa một cuốn.
                _pos.value = (_pos.value - d.delta.dy * 0.68 / coverH)
                    .clamp(_dragStart - 1, _dragStart + 1)
                    .clamp(-0.25, _last + 0.25);
              },
              onVerticalDragEnd: (d) {
                final velocity = -(d.primaryVelocity ?? 0) / coverH;
                final target = (_pos.value + velocity * 0.12).round().clamp(
                    math.max(0, _dragStart.round() - 1),
                    math.min(_last, _dragStart.round() + 1));
                // 0.68: cùng tỉ lệ với lúc kéo để không giật khi buông tay.
                _springTo(_pos, target.toDouble(), velocity * 0.68,
                    slow: 9, fast: 14);
              },
              child: SizedBox(
                height: stageH,
                width: box.maxWidth,
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned.fill(child: _ScholarDesk()),
                    AnimatedBuilder(
                      animation: _pos,
                      builder: (context, _) =>
                          _stack(box.maxWidth, coverW, coverH, top),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _pos,
              builder: (context, _) => _bookFooter(context,
                  widget.books[_active], _active, widget.books.length,
                  widget.onMenu),
            ),
          ],
        ),
      );
    });
  }

  static const _apex = 0.58;

  /// Cuốn có chỉ số nhỏ hơn vị trí hiện tại là cuốn đã vuốt lên (above > 0).
  double _z(double above) {
    if (above <= 0) return 50 + above;
    return above < _apex ? 60 - above : 46 - above;
  }

  Widget _stack(double width, double coverW, double coverH, double top) {
    final pos = _pos.value;
    final indexes = [
      for (var i = pos.floor() - 4; i <= pos.ceil() + 4; i++)
        if (i >= 0 && i <= _last) i
    ]..sort((a, b) => _z(pos - a).compareTo(_z(pos - b)));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final i in indexes)
          _card(i, pos - i, width, coverW, coverH, top),
      ],
    );
  }

  Widget _card(int index, double above, double width, double coverW,
      double coverH, double top) {
    final book = widget.books[index];
    final h = _hash(book.title);
    final palette = _spinePalettes[h % _spinePalettes.length];
    final up = math.max(0.0, above);
    final down = math.max(0.0, -above);
    final clear = coverH * 0.56;
    final extra = math.min(up - 1, 3.2);

    double y;
    double scale;
    double tilt;
    var shade = 0.0;
    if (up > 0 && up <= _apex) {
      // Pha 1: nhấc lên, vẫn nằm trước, vượt trọn đỉnh cuốn kế.
      final t = up / _apex;
      y = -math.sin(t * math.pi / 2) * clear;
      scale = 1 + math.sin(t * math.pi) * 0.03 - t * 0.09;
      tilt = 22 + math.sin(t * math.pi / 2) * 10;
    } else if (up > _apex && up <= 1) {
      // Pha 2: qua đỉnh thì vòng êm xuống phía sau chồng.
      final t = (up - _apex) / (1 - _apex);
      final s = (1 - math.cos(t * math.pi)) / 2;
      y = -(clear + (26 - clear) * s);
      scale = 0.91 - t * 0.02;
      tilt = 32 - s * 7;
      shade = t * 0.08;
    } else if (up > 1) {
      y = -(26 + extra * 18);
      scale = 0.89 - extra * 0.055;
      tilt = math.min(34.0, 25 + extra * 2.2);
      shade = math.min(0.3, 0.08 + extra * 0.05);
    } else {
      final d = math.min(down, 3.8);
      y = d * 22 - d * d * 1.4;
      scale = 1 - d * 0.058;
      tilt = math.min(34.0, 22 + d * 2.2);
      shade = math.min(0.34, down * 0.085);
    }
    final far = above > 0 ? above : -above;
    final alpha = (1 - math.max(0.0, far - 2.9) * 0.9).clamp(0.0, 1.0);
    if (alpha <= 0.01) return const SizedBox.shrink();

    final thick = (11.5 + (book.chapterCount.clamp(0, 400) / 400) * 3.5 +
            (h % 4) * 0.65)
        .toDouble();
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..multiply(Matrix4.rotationX(-tilt * math.pi / 180))
      ..multiply(Matrix4.diagonal3Values(scale, scale, 1));

    return Positioned(
      key: ValueKey(book.id),
      left: (width - coverW) / 2,
      top: top + y,
      width: coverW,
      height: coverH + thick,
      child: Opacity(
        opacity: alpha,
        child: Transform(
          alignment: const Alignment(0, 0.04),
          transform: matrix,
          child: GestureDetector(
            onTap: () =>
                index == _active ? widget.onTapBook(book) : _glideTo(index),
            onLongPress: () {
              _glideTo(index);
              widget.onMenu(book);
            },
            child: Stack(
              children: [
                // Khối trang giấy dưới đáy bìa: độ dày của cuốn sách.
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ThicknessPainter(
                        coverH, palette[1], context.neo.inkBorder),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: coverW,
                  height: coverH,
                  child: _faces.putIfAbsent(
                      book.id,
                      () => RepaintBoundary(
                          child: _CoverFace(book: book, fallback: palette))),
                ),
                if (shade > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: shade),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                if (widget.selectedBookIds.contains(book.id))
                  const Positioned(
                    right: 6,
                    top: 6,
                    child: Icon(Icons.check_circle_rounded,
                        color: Colors.white, size: 22),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bàn học thư sinh dưới chồng sách: mặt gỗ, nghiên và thỏi mực bên trái,
/// bút lông gác giá bên phải. Ảnh sinh bằng tool/gen_desk.py.
class _ScholarDesk extends StatelessWidget {
  const _ScholarDesk();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, box) {
        final itemW = math.min(120.0, box.maxWidth * 0.265);
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/desk/desk.jpg', fit: BoxFit.cover),
              Positioned(
                left: -2,
                bottom: 18,
                width: itemW,
                child: Image.asset('assets/desk/inkstone.png'),
              ),
              Positioned(
                right: 0,
                bottom: 14,
                width: itemW,
                child: Image.asset('assets/desk/brush.png'),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _ThicknessPainter extends CustomPainter {
  _ThicknessPainter(this.coverH, this.back, this.ink);
  final double coverH;
  final Color back;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final block = size.height - coverH;
    const radius = Radius.circular(8);
    // Bóng đổ dưới cuốn sách.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(-3, 8, size.width + 6, size.height + 2), radius),
      Paint()..color = const Color(0x40000000),
    );
    final base = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, coverH - 8, size.width, block + 8),
        const Radius.circular(4));
    canvas.drawRRect(base, Paint()..color = back);
    final pages = Rect.fromLTWH(2.5, coverH - 0.5, size.width - 5, block - 3);
    canvas.drawRect(pages, Paint()..color = const Color(0xFFF3EBDA));
    final line = Paint()
      ..color = const Color(0x6B8C7A60)
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 4; i++) {
      final ly = pages.top + pages.height * i / 5;
      canvas.drawLine(Offset(pages.left + 1, ly), Offset(pages.right - 1, ly), line);
    }
    canvas.drawRRect(
      base,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = ink.withValues(alpha: 0.78),
    );
  }

  @override
  bool shouldRepaint(covariant _ThicknessPainter old) =>
      old.coverH != coverH || old.back != back || old.ink != ink;
}
