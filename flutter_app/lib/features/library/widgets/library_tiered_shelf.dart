import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';
import 'book_spine_shading.dart';

/// Kệ sách gỗ 3 tầng: sách đứng xếp gáy, chỉ hiện những cuốn đầu danh sách
/// vừa trong 3 tầng (không cuộn). Cuốn mới đọc gần nhất đặt quay bìa ra ngoài
/// ở cuối tầng trên cùng để bấm mở nhanh.
class LibraryTieredShelf extends StatelessWidget {
  const LibraryTieredShelf({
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

  static const _tiers = 3;
  static const _plank = 10.0;
  static const _dockRoom = 84.0;

  static const _palettes = <List<Color>>[
    [Color(0xFF2B56C5), Color(0xFF1A378A)],
    [Color(0xFFB8543B), Color(0xFF7D3120)],
    [Color(0xFF257157), Color(0xFF154736)],
    [Color(0xFF5C43A4), Color(0xFF392670)],
    [Color(0xFF3C4959), Color(0xFF222B36)],
    [Color(0xFF9C6644), Color(0xFF663F26)],
    [Color(0xFFC79A3B), Color(0xFF8A6521)],
    [Color(0xFF8E2F4A), Color(0xFF5A1B2D)],
  ];

  static int _h(String s) => s.hashCode & 0x7fffffff;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final media = MediaQuery.sizeOf(context);
      final totalH = box.hasBoundedHeight ? box.maxHeight : media.height * 0.7;
      final usable = math.max(240.0, totalH - _dockRoom - 8);
      final tierH = (usable - _tiers * _plank) / _tiers;
      final width = box.maxWidth;
      final inner = width - 12;

      // Cuốn mới đọc gần nhất (nếu chưa đọc cuốn nào thì lấy cuốn đầu danh sách).
      LibraryBook? recent;
      for (final b in books) {
        if (b.lastOpenedAtMillis > 0 &&
            (recent == null ||
                b.lastOpenedAtMillis > recent.lastOpenedAtMillis)) {
          recent = b;
        }
      }
      recent ??= books.isEmpty ? null : books.first;
      final rest = [for (final b in books) if (b.id != recent?.id) b];

      final faceH = tierH * 0.78;
      final faceW = faceH * 50 / 72;

      // Chia sách vào từng tầng cho tới khi hết chỗ. Có cuốn đứng, cuốn nghiêng
      // tựa vào cuốn bên cạnh, và chồng sách nằm ngang.
      final tiers = <List<_Item>>[for (var i = 0; i < _tiers; i++) []];
      var next = 0;
      for (var t = 0; t < _tiers; t++) {
        var room = inner - (t == 0 && recent != null ? faceW + 22 : 0);
        while (next < rest.length) {
          final item = _makeItem(rest, next, tierH);
          if (item.width > room) break;
          room -= item.width;
          tiers[t].add(item);
          next += item.count;
        }
      }

      return RepaintBoundary(
          child: Padding(
        padding: EdgeInsets.fromLTRB(0, 4, 0, box.hasBoundedHeight ? _dockRoom : 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: const Border.symmetric(
                horizontal: BorderSide(color: Color(0xFF1F1109), width: 2.5)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF6B4423), Color(0xFF4A2C14)],
            ),
            boxShadow: [
              BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 8,
                  offset: Offset(0, 4)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
            child: Column(
              children: [
                for (var t = 0; t < _tiers; t++)
                  _tier(context, tierH, tiers[t],
                      t == 0 ? recent : null, faceW, faceH),
              ],
            ),
          ),
        ),
      ));
    });
  }

  /// Dựng một mục trên tầng: cuốn đứng, cuốn nghiêng hoặc chồng sách nằm.
  _Item _makeItem(List<LibraryBook> list, int at, double tierH) {
    final b = list[at];
    final h = _h(b.id);
    final left = list.length - at;
    if (h % 8 == 0 && left >= 2) {
      final n = (h % 16 == 0 && left >= 3) ? 3 : 2;
      final group = list.sublist(at, at + n);
      return _Item(n, 94.0 + (h % 30), (ctx) => _flatStack(group));
    }
    final w = 27.5;
    final height = tierH * (0.64 + (h % 40) * 0.0085);
    if (h % 6 == 1 && left >= 2) {
      const lean = 0.17;
      final extra = height * 0.17;
      return _Item(1, w + extra,
          (ctx) => _spine(ctx, b, w, height, lean: lean));
    }
    return _Item(1, w + 2, (ctx) => _spine(ctx, b, w, height));
  }

  Widget _flatStack(List<LibraryBook> group) {
    // Cuốn đầu danh sách nằm trên cùng; mỗi cuốn dưới bị cuốn trên đổ bóng.
    final order = group.reversed.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < order.length; i++)
          Builder(builder: (ctx) {
            final b = order[i];
            final h = _h(b.id);
            final pal = _palettes[h % _palettes.length];
            final c1 = _spineColor(b, pal);
            final selected =
                selectedBookIds.contains(b.id) || b.id == highlightedBookId;
            return GestureDetector(
              onTap: () => onTapBook(b),
              onLongPress: () => onMenu(b),
              child: Transform.translate(
                offset: Offset(((h % 9) - 4).toDouble(), 0),
                child: _flatBook(
                  b,
                  c1,
                  84.0 + (h % 26),
                  26.0 + (h % 9),
                  selected,
                  // Sách xếp chồng quay gáy bên trái hoặc bên phải cho tự nhiên.
                  flip: ((h >> 5) & 1) == 1,
                  shadeTop: i > 0,
                  seed: h >> 3,
                ),
              ),
            );
          }),
      ],
    );
  }

  /// Cuốn sách nằm ngang nhìn chếch ở góc: một bên là gáy (gân vàng, nhãn
  /// tên), bên kia là đầu sách với hai tấm bìa kẹp khối giấy có vạch trang.
  Widget _flatBook(
      LibraryBook b, Color c1, double w, double h, bool selected,
      {required bool flip, required bool shadeTop, required int seed}) {
    final sw = w * _FlatBookPainter.spineFrac;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FlatBookPainter(
                color: c1,
                flip: flip,
                shadeTop: shadeTop,
                selected: selected,
                seed: seed,
              ),
            ),
          ),
          // Tên sách nằm trong nhãn trên gáy (nhãn do bộ vẽ tạo ra).
          Positioned(
            left: flip ? w - sw + 10.5 : 10.5,
            top: 3.6,
            width: sw - 21,
            height: h - 7.2,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  b.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.0),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _spineColor(LibraryBook b, List<Color> pal) {
    final accent = b.coverAccentArgb == null ? null : Color(b.coverAccentArgb!);
    return accent != null && accent.computeLuminance() < 0.7 ? accent : pal[0];
  }

  Widget _tier(BuildContext context, double tierH, List<_Item> list,
      LibraryBook? face, double faceW, double faceH) {
    // Vùng ngang bị bìa cuốn đang đọc che, để đèn không rọi vào sau nó.
    var blockFrom = 0.0, blockTo = 0.0;
    if (face != null) {
      final at = math.min(list.length, (list.length + 1) ~/ 2);
      for (var i = 0; i < at; i++) {
        blockFrom += list[i].width;
      }
      blockTo = blockFrom + faceW + 22;
    }
    return Column(
      children: [
        SizedBox(
          height: tierH,
          child: Stack(
            children: [
              // Ván lưng tối của tầng, hai đèn rọi gắn trên trần hắt ánh sáng xuống.
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter: _TierLightPainter(
                          blockFrom: blockFrom, blockTo: blockTo)),
                ),
              ),
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Cuốn đang đọc đứng giữa hàng, sách tản ra hai bên.
                    for (var i = 0; i < list.length; i++) ...[
                      if (face != null && i == (list.length + 1) ~/ 2)
                        _face(face, faceW, faceH),
                      list[i].build(context),
                    ],
                    if (face != null && list.length <= (list.length + 1) ~/ 2)
                      _face(face, faceW, faceH),
                    const Spacer(),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          height: _plank,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFB57F49), Color(0xFF7A4E27)],
            ),
            boxShadow: [
              BoxShadow(
                  color: Color(0x88000000),
                  blurRadius: 3,
                  offset: Offset(0, 2)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _spine(BuildContext context, LibraryBook b, double w, double height,
      {double lean = 0}) {
    final h = _h(b.id);
    final pal = _palettes[h % _palettes.length];
    final c1 = _spineColor(b, pal);
    final c2 = Color.lerp(c1, Colors.black, 0.4)!;
    final selected = selectedBookIds.contains(b.id) || b.id == highlightedBookId;
    Widget book = Container(
      width: w,
      height: height,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        gradient: LinearGradient(colors: [c1, c2]),
        boxShadow: const [
          BoxShadow(
              color: Color(0x59000000), blurRadius: 3, offset: Offset(2, 1)),
        ],
        border: Border.all(
            color: selected
                ? const Color(0xFFFFC53D)
                : Colors.black.withValues(alpha: 0.55),
            width: selected ? 2 : 1),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              children: [
                _goldBands(),
                const SizedBox(height: 4),
                // Nhãn tên sách dán trên gáy.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.26),
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(
                            color: const Color(0x99E0B96A), width: 0.8),
                      ),
                      child: RotatedBox(
                        quarterTurns: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Center(
                            child: Text(
                              b.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                _goldBands(),
              ],
            ),
          ),
          const Positioned.fill(child: BookSpineShading()),
        ],
      ),
    );
    if (lean != 0) {
      // Lộ mặt bìa mỏng bên cạnh gáy để thấy độ dày cuốn sách.
      book = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: w - 1,
            top: 2,
            bottom: 0,
            width: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  Color.lerp(c1, Colors.black, 0.55)!,
                  Color.lerp(c1, Colors.black, 0.75)!,
                ]),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(2)),
                border: Border.all(
                    color: Colors.black.withValues(alpha: 0.55), width: 0.8),
              ),
            ),
          ),
          book,
        ],
      );
      // Nghiêng quanh góc dưới-trái, đầu sách tựa vào cuốn bên cạnh.
      book = Transform.rotate(
          angle: lean, alignment: Alignment.bottomLeft, child: book);
    }
    return GestureDetector(
      onTap: () => onTapBook(b),
      onLongPress: () => onMenu(b),
      child: SizedBox(
        width: lean != 0 ? w + height * lean : w + 2,
        height: height,
        child: Align(alignment: Alignment.bottomLeft, child: book),
      ),
    );
  }

  /// Hai vạch vàng đồng trang trí ở đầu/chân gáy.
  Widget _goldBands() {
    const line = SizedBox(
        height: 1.5,
        width: double.infinity,
        child: ColoredBox(color: Color(0xCCE0B96A)));
    return const Column(children: [line, SizedBox(height: 2), line]);
  }

  Widget _face(LibraryBook b, double w, double h) {
    final selected = selectedBookIds.contains(b.id) || b.id == highlightedBookId;
    final base = b.coverAccentArgb == null
        ? const Color(0xFF4A3322)
        : Color(b.coverAccentArgb!);
    final spineDark = Color.lerp(base, Colors.black, 0.6)!;
    final spineLight = Color.lerp(base, Colors.black, 0.3)!;
    const cover = BorderRadius.horizontal(
        left: Radius.circular(2), right: Radius.circular(5));
    return GestureDetector(
      onTap: () => onTapBook(b),
      onLongPress: () => onMenu(b),
      child: Container(
        margin: const EdgeInsets.only(left: 14, right: 7),
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Khối giấy lộ ra ở cạnh phải bìa.
            Positioned(
              left: 4,
              right: -6,
              top: 3,
              bottom: 2,
              child: const CustomPaint(painter: _PagesPainter()),
            ),
            // Gáy sách lộ ra ở cạnh trái.
            Positioned(
              left: -7,
              top: 1,
              bottom: 1,
              width: 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(3)),
                  gradient: LinearGradient(colors: [spineDark, spineLight]),
                  border: Border.all(
                      color: Colors.black.withValues(alpha: 0.6), width: 0.8),
                ),
              ),
            ),
            // Bìa trước.
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  borderRadius: cover,
                  boxShadow: [
                    BoxShadow(
                        color: Color(0xAA000000),
                        blurRadius: 6,
                        offset: Offset(3, 3)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: cover,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LibraryBookCoverThumbnail(
                        title: b.title,
                        author: b.author,
                        coverPath: b.coverPath,
                        coverTemplateKey: b.coverTemplateKey,
                        coverAccentArgb: b.coverAccentArgb,
                        width: w,
                        height: h,
                        cornerRadius: 0,
                      ),
                      // Rãnh gập sát gáy.
                      const Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: 13,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Color(0x40FFFFFF),
                                Color(0x00000000),
                                Color(0x66000000),
                                Color(0x24FFFFFF),
                              ],
                              stops: [0.0, 0.3, 0.62, 1.0],
                            ),
                          ),
                        ),
                      ),
                      // Ánh sáng lướt chéo và mép phải tối dần.
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0x2EFFFFFF),
                              Color(0x00000000),
                              Color(0x33000000),
                            ],
                          ),
                        ),
                      ),
                      const Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: 7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              Color(0x00000000),
                              Color(0x4D000000),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: cover,
                      border:
                          Border.all(color: const Color(0xFFFFC53D), width: 2),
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

/// Một mục trên tầng kệ: [count] cuốn, chiếm [width] bề ngang.
class _Item {
  _Item(this.count, this.width, this.build);
  final int count;
  final double width;
  final Widget Function(BuildContext) build;
}

class _TierLightPainter extends CustomPainter {
  const _TierLightPainter({this.blockFrom = 0, this.blockTo = 0});

  /// Khoảng ngang bị bìa sách che; đèn nằm trong khoảng này sẽ dời ra ngoài.
  final double blockFrom;
  final double blockTo;

  static const _warm = Color(0xFFFFD58A);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Nền gỗ tối phía sau sách.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B200E), Color(0xFF241208)],
        ).createShader(Offset.zero & size),
    );
    for (final fx in const [0.27, 0.73]) {
      var cx = size.width * fx;
      if (blockTo > blockFrom && cx > blockFrom - 18 && cx < blockTo + 18) {
        cx = (cx - blockFrom < blockTo - cx) ? blockFrom - 40 : blockTo + 40;
      }
      if (cx < 24 || cx > size.width - 24) continue;
      // Chùm sáng hình nón loe dần xuống dưới.
      final cone = Path()
        ..moveTo(cx - 12, 8)
        ..lineTo(cx + 12, 8)
        ..lineTo(cx + size.height * 0.5, size.height)
        ..lineTo(cx - size.height * 0.5, size.height)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _warm.withValues(alpha: 0.55),
              _warm.withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromLTWH(cx - size.height * 0.5, 0,
              size.height, size.height))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      // Thân đèn rọi + bóng đèn sáng.
      final body = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, 4), width: 30, height: 8),
          const Radius.circular(4));
      canvas.drawRRect(body, Paint()..color = const Color(0xFF15100B));
      canvas.drawRRect(
          body,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFFB99A6B));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 7.5), width: 18, height: 4),
        Paint()
          ..color = const Color(0xFFFFF3CF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
  }

  @override
  bool shouldRepaint(_TierLightPainter o) =>
      o.blockFrom != blockFrom || o.blockTo != blockTo;
}

/// Khối giấy nhìn từ cạnh phải: nền kem với các đường mép trang mảnh.
class _PagesPainter extends CustomPainter {
  const _PagesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
        Offset.zero & size, const Radius.circular(2));
    canvas.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFE9DFC6), Color(0xFFFBF4E2)],
          ).createShader(Offset.zero & size));
    final line = Paint()
      ..color = const Color(0x558C7A60)
      ..strokeWidth = 0.6;
    for (var x = size.width * 0.35; x < size.width; x += 1.6) {
      canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), line);
    }
    canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = Colors.black.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(_PagesPainter o) => false;
}

/// Vẽ cuốn sách nằm ngang nhìn chếch ở góc (không gồm chữ):
/// gáy bìa vải có gân vàng và nhãn; đầu sách có tấm bìa trên và dưới kẹp khối
/// giấy với các vạch trang, bìa nhô ra hơn giấy một chút ở mép ngoài.
class _FlatBookPainter extends CustomPainter {
  const _FlatBookPainter({
    required this.color,
    required this.flip,
    required this.shadeTop,
    required this.selected,
    required this.seed,
  });

  final Color color;

  /// true: gáy ở bên phải (vẽ phản chiếu).
  final bool flip;

  /// true: có cuốn khác nằm ngay trên, đổ bóng xuống bìa trên.
  final bool shadeTop;
  final bool selected;
  final int seed;

  /// Phần chiều ngang dành cho gáy.
  static const spineFrac = 0.56;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sw = w * spineFrac;
    final bt = math.max(3.8, h * 0.16); // độ dày tấm bìa
    final light = Color.lerp(color, Colors.white, 0.22)!;
    final dark = Color.lerp(color, Colors.black, 0.45)!;
    final deep = Color.lerp(color, Colors.black, 0.62)!;
    const gTop = Alignment.topCenter;
    const gBottom = Alignment.bottomCenter;

    canvas.save();
    if (flip) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, w, h),
      topLeft: const Radius.circular(5),
      bottomLeft: const Radius.circular(5),
      topRight: const Radius.circular(2),
      bottomRight: const Radius.circular(2),
    );

    // Bóng đổ xuống kệ.
    canvas.drawRRect(
      body.shift(const Offset(0.5, 1.8)),
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
    );

    canvas.save();
    canvas.clipRRect(body);

    // Nền tối giữa hai tấm bìa.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = deep);
    canvas.drawRect(
        Rect.fromLTWH(w - 1.8, bt, 1.8, h - 2 * bt),
        Paint()..color = Color.lerp(color, Colors.black, 0.5)!);

    // Khối giấy: nền kem, vạch trang mảnh, bóng của bìa trên và của gáy.
    final pages = Rect.fromLTRB(sw + 1.0, bt, w - 1.8, h - bt);
    canvas.drawRect(
      pages,
      Paint()
        ..shader = const LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [
            Color(0xFFE9DCBE),
            Color(0xFFFAF2DB),
            Color(0xFFF3E8CC),
            Color(0xFFDCCBA4),
          ],
          stops: [0, 0.18, 0.7, 1],
        ).createShader(pages),
    );
    final rnd = math.Random(seed);
    final line = Paint()..strokeWidth = 0.45;
    for (var y = pages.top + 1.0;
        y < pages.bottom - 0.4;
        y += 1.2 + 0.25 * rnd.nextDouble()) {
      line.color =
          Color.fromRGBO(107, 84, 51, 0.10 + 0.14 * rnd.nextDouble());
      canvas.drawLine(Offset(pages.left, y), Offset(pages.right, y), line);
    }
    final topShadow = Rect.fromLTWH(pages.left, pages.top, pages.width, 3.2);
    canvas.drawRect(
      topShadow,
      Paint()
        ..shader = const LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [Color(0x61000000), Color(0x00000000)],
        ).createShader(topShadow),
    );
    final joint = Rect.fromLTWH(pages.left, pages.top, 6, pages.height);
    canvas.drawRect(
      joint,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x4D000000), Color(0x00000000)],
        ).createShader(joint),
    );
    final tip = Rect.fromLTRB(pages.right - 3, pages.top, pages.right, pages.bottom);
    canvas.drawRect(
      tip,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00000000), Color(0x384D331A)],
        ).createShader(tip),
    );

    // Tấm bìa trên (đón sáng từ đèn) và bìa dưới (tối hơn).
    final topBoard = Rect.fromLTWH(sw, 0, w - sw, bt);
    canvas.drawRect(
      topBoard,
      Paint()
        ..shader = LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [light, color, dark],
          stops: const [0, 0.35, 1],
        ).createShader(topBoard),
    );
    final bottomBoard = Rect.fromLTWH(sw, h - bt, w - sw, bt);
    canvas.drawRect(
      bottomBoard,
      Paint()
        ..shader = LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [dark, deep],
        ).createShader(bottomBoard),
    );
    final seam = Paint()
      ..color = const Color(0x8C000000)
      ..strokeWidth = 0.6;
    canvas.drawLine(Offset(sw, bt), Offset(w, bt), seam);
    canvas.drawLine(Offset(sw, h - bt), Offset(w, h - bt), seam);
    canvas.drawLine(
        Offset(sw, 0.6),
        Offset(w, 0.6),
        Paint()
          ..color = const Color(0x61FFFFFF)
          ..strokeWidth = 0.7);

    // Gáy: bìa vải bo tròn, sáng ở trên, tối dần xuống dưới.
    final spine = Rect.fromLTWH(0, 0, sw, h);
    canvas.drawRect(
      spine,
      Paint()
        ..shader = LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [
            Color.lerp(color, Colors.black, 0.25)!,
            light,
            color,
            dark,
            deep,
          ],
          stops: const [0, 0.2, 0.5, 0.85, 1],
        ).createShader(spine),
    );
    final cloth = Paint()..strokeWidth = 0.4;
    final rnd2 = math.Random(seed + 7);
    for (var y = 1.0; y < h; y += 1.6) {
      cloth.color =
          Color.fromRGBO(255, 255, 255, 0.035 + 0.03 * rnd2.nextDouble());
      canvas.drawLine(Offset(0, y), Offset(sw, y), cloth);
    }
    // Gân gáy mạ vàng ở hai đầu.
    final gold = Paint()
      ..strokeWidth = 0.9
      ..color = const Color(0xD9E0B86B);
    final goldShadow = Paint()
      ..strokeWidth = 0.9
      ..color = const Color(0x59000000);
    for (final gx in [4.4, 7.2, sw - 7.2, sw - 4.4]) {
      canvas.drawLine(Offset(gx + 0.9, 1.2), Offset(gx + 0.9, h - 1.2), goldShadow);
      canvas.drawLine(Offset(gx, 1.2), Offset(gx, h - 1.2), gold);
    }
    // Nhãn dán tên sách.
    final label = RRect.fromLTRBR(
        10.5, 3.6, sw - 10.5, h - 3.6, const Radius.circular(2));
    canvas.drawRRect(label, Paint()..color = const Color(0x4D000000));
    canvas.drawRRect(
        label,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x99E0B86B));

    // Cạnh góc giữa gáy và đầu sách.
    canvas.drawLine(
        Offset(sw, 0),
        Offset(sw, h),
        Paint()
          ..color = const Color(0x80000000)
          ..strokeWidth = 0.9);
    canvas.drawLine(
        Offset(sw + 0.9, bt),
        Offset(sw + 0.9, h - bt),
        Paint()
          ..color = const Color(0x29FFFFFF)
          ..strokeWidth = 0.6);

    // Cuốn nằm trên đổ bóng xuống mép trên cuốn này.
    if (shadeTop) {
      final r = Rect.fromLTWH(0, 0, w, 4);
      canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: gTop,
            end: gBottom,
            colors: [Color(0x66000000), Color(0x00000000)],
          ).createShader(r),
      );
    }
    // Ánh sáng tròn trên toàn cuốn.
    final all = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: gTop,
          end: gBottom,
          colors: [Color(0x1FFFFFFF), Color(0x00FFFFFF), Color(0x2E000000)],
          stops: [0, 0.4, 1],
        ).createShader(all),
    );
    canvas.restore();

    // Viền ngoài (vàng khi đang chọn).
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : 0.9
        ..color = selected ? const Color(0xFFFFC53D) : const Color(0x9E000000),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlatBookPainter o) =>
      o.color != color ||
      o.flip != flip ||
      o.shadeTop != shadeTop ||
      o.selected != selected ||
      o.seed != seed;
}
