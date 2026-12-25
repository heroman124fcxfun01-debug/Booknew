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

  /// Màu gáy kiểu bìa vải trầm ấm, xen vài cuốn sáng màu (kem, vàng mù tạt).
  static const _colors = <Color>[
    Color(0xFF8E2430), // đỏ rượu
    Color(0xFFEDE4CF), // kem
    Color(0xFF26345E), // xanh than
    Color(0xFFD2AE45), // vàng mù tạt
    Color(0xFF23513F), // xanh rêu
    Color(0xFFB0593A), // gạch nung
    Color(0xFF1F5964), // xanh cổ vịt
    Color(0xFF4A2650), // tím mận
    Color(0xFF26211F), // đen than
    Color(0xFF93A68C), // xanh xám nhạt
    Color(0xFF4C5272), // xanh khói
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

      // Cao bằng cuốn gáy cao nhất trên kệ, không để bìa lọt thỏm.
      final faceH = tierH * 0.91;
      final faceW = faceH * 50 / 72;
      final potW = tierH * 0.3;

      // Chia sách vào từng tầng cho tới khi hết chỗ. Có cuốn đứng, cuốn nghiêng
      // tựa vào cuốn bên cạnh, và chồng sách nằm ngang.
      final tiers = <List<_Item>>[for (var i = 0; i < _tiers; i++) []];
      var next = 0;
      for (var t = 0; t < _tiers; t++) {
        var room =
            inner - (t == 0 && recent != null ? faceW + 22 + potW : 0);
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
        child: CustomPaint(
          painter: const _WoodPainter(Color(0xFF4A2C19), shadow: true),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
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
    // Chừa khoảng trống phía trên cho ánh đèn rọi xuống.
    final height = tierH * (0.67 + (h % 40) * 0.006);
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
            final selected =
                selectedBookIds.contains(b.id) || b.id == highlightedBookId;
            return GestureDetector(
              onTap: () => onTapBook(b),
              onLongPress: () => onMenu(b),
              child: Transform.translate(
                offset: Offset(((h % 9) - 4).toDouble(), 0),
                child: _flatBook(
                  b,
                  _spineColor(b),
                  84.0 + (h % 26),
                  26.0 + (h % 9),
                  selected,
                  shadeTop: i > 0,
                ),
              ),
            );
          }),
      ],
    );
  }

  /// Cuốn sách nằm ngang: nhìn từ ngoài kệ chỉ thấy GÁY, một dải thẳng liền
  /// mạch từ đầu tới chân sách (không lộ trang giấy). Mỗi đầu một vạch ép kim,
  /// tên in thẳng lên gáy, giống cuốn đứng được đặt nằm xuống.
  Widget _flatBook(
      LibraryBook b, Color c1, double w, double h, bool selected,
      {required bool shadeTop}) {
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FlatSpinePainter(
                color: c1,
                shadeTop: shadeTop,
                selected: selected,
              ),
            ),
          ),
          Positioned(
            left: _FlatSpinePainter.labelInset,
            right: _FlatSpinePainter.labelInset,
            top: 2,
            bottom: 2,
            child: Center(
              child: Text(
                b.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _titleStyle(c1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _spineColor(LibraryBook b) => _colors[_h(b.id) % _colors.length];

  static bool _isLight(Color c) => c.computeLuminance() > 0.3;

  /// Chữ trên gáy: chữ sẫm trên gáy sáng, chữ kem trên gáy tối.
  static TextStyle _titleStyle(Color spine) => TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: _isLight(spine)
            ? const Color(0xFF3A2A14)
            : const Color(0xFFF6EBD2),
        height: 1.05,
      );

  static Color _foil(Color spine) =>
      _isLight(spine) ? const Color(0xB38A6A24) : const Color(0xE6E3C07A);

  Widget _tier(BuildContext context, double tierH, List<_Item> list,
      LibraryBook? face, double faceW, double faceH) {
    return Column(
      children: [
        SizedBox(
          height: tierH,
          child: Stack(
            children: [
              // Ván lưng gỗ của tầng, ba đèn âm trần hắt ánh sáng ấm xuống.
              Positioned.fill(
                child: RepaintBoundary(
                  child: const CustomPaint(painter: _TierLightPainter()),
                ),
              ),
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Cuốn đang đọc đứng giữa hàng, sách tản ra hai bên.
                    for (var i = 0; i < list.length; i++) ...[
                      if (face != null && i == (list.length + 1) ~/ 2)
                        ..._faceWithPot(face, faceW, faceH, tierH),
                      list[i].build(context),
                    ],
                    if (face != null && list.length <= (list.length + 1) ~/ 2)
                      ..._faceWithPot(face, faceW, faceH, tierH),
                    const Spacer(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(
          height: _plank,
          width: double.infinity,
          child: CustomPaint(
              painter: _WoodPainter(Color(0xFF78492A), plank: true)),
        ),
      ],
    );
  }

  Widget _spine(BuildContext context, LibraryBook b, double w, double height,
      {double lean = 0}) {
    final h = _h(b.id);
    final c1 = _spineColor(b);
    final c2 = Color.lerp(c1, Colors.black, 0.22)!;
    final selected = selectedBookIds.contains(b.id) || b.id == highlightedBookId;
    final foil = _foil(c1);
    // Gáy trơn hoặc có vạch ép kim; vài cuốn in tên bằng chữ hoa giãn cách.
    final banded = h % 4 != 3;
    final caps = h % 3 == 0;
    final style = _titleStyle(c1);
    Widget band() => SizedBox(
        height: 1.3,
        width: double.infinity,
        child: ColoredBox(color: banded ? foil : Colors.transparent));
    Widget book = Container(
      width: w,
      height: height,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        gradient: LinearGradient(colors: [c1, c2]),
        boxShadow: const [
          BoxShadow(
              color: Color(0x73000000), blurRadius: 4, offset: Offset(2, 0)),
        ],
        border: selected
            ? Border.all(color: const Color(0xFFFFC53D), width: 2)
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 9),
            child: Column(
              children: [
                band(),
                const SizedBox(height: 2.5),
                band(),
                Expanded(
                  child: RotatedBox(
                    quarterTurns: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Center(
                        child: Text(
                          caps ? b.title.toUpperCase() : b.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: caps
                              ? style.copyWith(fontSize: 7.5, letterSpacing: 0.8)
                              : style,
                        ),
                      ),
                    ),
                  ),
                ),
                band(),
              ],
            ),
          ),
          const Positioned.fill(child: BookSpineShading(pageEdge: false)),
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

  /// Cuốn mới đọc và ống bút lông đặt ngay bên cạnh.
  List<Widget> _faceWithPot(
          LibraryBook b, double w, double h, double tierH) =>
      [
        _face(b, w, h),
        SizedBox(
          width: tierH * 0.3,
          height: tierH * 0.78,
          child: const CustomPaint(painter: _BrushPotPainter()),
        ),
      ];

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
  const _TierLightPainter();

  static const _warm = Color(0xFFFFD597);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final all = Offset.zero & size;
    const _WoodPainter(Color(0xFF4E2F1B)).paint(canvas, size);
    canvas.save();
    canvas.clipRect(all);
    // Trần ô kệ và hai vách bên chìm trong bóng tối.
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x8C000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0x8C000000),
          ],
          stops: [0.0, 0.09, 0.91, 1.0],
        ).createShader(all),
    );
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x1A000000), Color(0x66000000)],
        ).createShader(all),
    );
    for (final fx in const [0.19, 0.5, 0.81]) {
      final cx = size.width * fx;
      final top = size.width * 0.028, bottom = size.width * 0.15;
      // Chùm sáng mềm loe dần xuống.
      final cone = Path()
        ..moveTo(cx - top, 0)
        ..lineTo(cx + top, 0)
        ..lineTo(cx + bottom, size.height)
        ..lineTo(cx - bottom, size.height)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _warm.withValues(alpha: 0.42),
              _warm.withValues(alpha: 0.04),
            ],
          ).createShader(all)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
      // Quầng sáng quanh đèn và bóng đèn âm trần.
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 2), width: 46, height: 20),
        Paint()
          ..color = _warm.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 2), width: 24, height: 5),
        Paint()
          ..color = const Color(0xFFFFF6DC)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TierLightPainter o) => false;
}

/// Mặt gỗ có vân. [plank]: thanh kệ, vân nằm ngang, mép trên bắt sáng;
/// ngược lại là ván lưng/khung tủ, vân chạy dọc.
class _WoodPainter extends CustomPainter {
  const _WoodPainter(this.base, {this.plank = false, this.shadow = false});

  final Color base;
  final bool plank;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final all = Offset.zero & size;
    if (shadow) {
      canvas.drawRect(
        all.shift(const Offset(0, 4)),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.save();
    canvas.clipRect(all);
    canvas.drawRect(all, Paint()..color = base);
    // Hạt giống cố định để vân không đổi giữa các lần vẽ.
    final rnd = math.Random(7);
    final length = plank ? size.width : size.height;
    final across = plank ? size.height : size.width;
    final grain = Paint()..style = PaintingStyle.stroke;
    for (var at = 0.0; at < across; at += 1.4 + rnd.nextDouble() * 2.6) {
      grain
        ..color = (rnd.nextInt(4) == 0 ? const Color(0xFFD9A066) : Colors.black)
            .withValues(alpha: 0.05 + rnd.nextDouble() * 0.17)
        ..strokeWidth = 0.6 + rnd.nextDouble() * 1.8;
      final wave = rnd.nextDouble() * 3 - 1.5;
      final path = Path();
      if (plank) {
        path
          ..moveTo(0, at)
          ..cubicTo(length * 0.33, at + wave, length * 0.66, at - wave,
              length, at);
      } else {
        path
          ..moveTo(at, 0)
          ..cubicTo(at + wave, length * 0.33, at - wave, length * 0.66, at,
              length);
      }
      canvas.drawPath(path, grain);
    }
    if (plank) {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 1.6),
          Paint()..color = const Color(0x80FFD9A0));
      canvas.drawRect(Rect.fromLTWH(0, size.height - 2.5, size.width, 2.5),
          Paint()..color = const Color(0x66000000));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WoodPainter o) =>
      o.base != base || o.plank != plank || o.shadow != shadow;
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

/// Vẽ gáy cuốn sách nằm ngang (không gồm nhãn tên): một dải thẳng liền mạch,
/// mặt trụ cong sáng ở trên tối dần xuống dưới, hai cụm vạch vàng ở hai đầu.
/// Cùng kiểu với gáy cuốn đứng, chỉ xoay nằm ngang.
class _FlatSpinePainter extends CustomPainter {
  const _FlatSpinePainter({
    required this.color,
    required this.shadeTop,
    required this.selected,
  });

  final Color color;

  /// true: có cuốn khác nằm ngay trên, đổ bóng xuống mép trên cuốn này.
  final bool shadeTop;
  final bool selected;

  /// Khoảng từ mép cuốn tới nhãn tên (chừa chỗ cho hai cụm vạch vàng).
  static const labelInset = 11.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    final dark = Color.lerp(color, Colors.black, 0.22)!;
    final body = RRect.fromRectAndRadius(all, const Radius.circular(3));

    // Bóng đổ xuống kệ.
    canvas.drawRRect(
      body.shift(const Offset(1, 2)),
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
    );

    canvas.save();
    canvas.clipRRect(body);

    // Nền gáy bìa vải: sáng ở trên, tối dần xuống dưới.
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color, dark],
        ).createShader(all),
    );
    // Mặt trụ cong: mép trên tối, vùng sáng lệch lên trên, mép dưới tối đậm.
    canvas.drawRect(
      all,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x66000000),
            Color(0x1AFFFFFF),
            Color(0x38FFFFFF),
            Color(0x00000000),
            Color(0x73000000),
          ],
          stops: [0.0, 0.16, 0.34, 0.68, 1.0],
        ).createShader(all),
    );
    // Vạch ép kim ở hai đầu, chạy suốt bề dày gáy.
    final gold = Paint()
      ..color = LibraryTieredShelf._foil(color)
      ..strokeWidth = 1.5;
    for (final x in [8.0, w - 8]) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gold);
    }
    // Cuốn nằm trên đổ bóng xuống mép trên cuốn này.
    if (shadeTop) {
      final r = Rect.fromLTWH(0, 0, w, 4);
      canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x66000000), Color(0x00000000)],
          ).createShader(r),
      );
    }
    canvas.restore();

    // Viền ngoài (vàng khi đang chọn).
    final bw = selected ? 2.0 : 1.0;
    canvas.drawRRect(
      body.deflate(bw / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bw
        ..color = selected ? const Color(0xFFFFC53D) : const Color(0x8C000000),
    );
  }

  @override
  bool shouldRepaint(_FlatSpinePainter o) =>
      o.color != color || o.shadeTop != shadeTop || o.selected != selected;
}

/// Ống tre cắm mấy cây bút lông.
class _BrushPotPainter extends CustomPainter {
  const _BrushPotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final potTop = h * 0.56, rim = w * 0.16;
    final left = w * 0.09, right = w * 0.91;
    final mouth = Rect.fromLTRB(left, potTop - rim / 2, right, potTop + rim / 2);

    // Bóng dưới đáy ống.
    canvas.drawOval(
      Rect.fromLTRB(left - 2, h - rim * 0.6, right + 5, h + 1),
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    // Lòng ống tối.
    canvas.drawOval(mouth, Paint()..color = const Color(0xFF2A1A0C));

    // Các cây bút: (chân, ngọn, màu cán, màu lông).
    void brush(double from, double to, double top, Color stick, Color hair) {
      final a = Offset(w * from, potTop + rim * 0.3);
      final b = Offset(w * to, h * top);
      final dir = (b - a) / (b - a).distance;
      final side = Offset(-dir.dy, dir.dx);
      final neck = b - dir * (h * 0.13);
      canvas.drawLine(
          a,
          neck,
          Paint()
            ..color = stick
            ..strokeWidth = w * 0.075
            ..strokeCap = StrokeCap.round);
      canvas.drawLine(
          neck - dir * 3,
          neck + dir * 1.5,
          Paint()
            ..color = const Color(0xFFCFA54E)
            ..strokeWidth = w * 0.1);
      final belly = w * 0.1;
      final mid = neck + dir * (h * 0.05);
      canvas.drawPath(
        Path()
          ..moveTo(neck.dx + side.dx * belly * 0.55,
              neck.dy + side.dy * belly * 0.55)
          ..quadraticBezierTo(mid.dx + side.dx * belly,
              mid.dy + side.dy * belly, b.dx, b.dy)
          ..quadraticBezierTo(
              mid.dx - side.dx * belly,
              mid.dy - side.dy * belly,
              neck.dx - side.dx * belly * 0.55,
              neck.dy - side.dy * belly * 0.55)
          ..close(),
        Paint()..color = hair,
      );
    }

    brush(0.36, 0.14, 0.10, const Color(0xFF7A4A22), const Color(0xFFE8DCC0));
    brush(0.64, 0.86, 0.14, const Color(0xFF5A2A1C), const Color(0xFF2B2420));
    brush(0.45, 0.40, 0.01, const Color(0xFFB98A4A), const Color(0xFF6B4A34));
    brush(0.56, 0.65, 0.07, const Color(0xFF33221A), const Color(0xFFD9CBA8));

    // Thân ống tre, che phần chân bút.
    final body = Path()
      ..moveTo(left, potTop)
      ..arcTo(mouth, math.pi, -math.pi, false)
      ..lineTo(right, h - rim / 2)
      ..arcTo(
          Rect.fromLTRB(left, h - rim, right, h), 0, math.pi, false)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xFF6E4A1E),
            Color(0xFFD9AE62),
            Color(0xFFA9782F),
            Color(0xFF4F3212),
          ],
          stops: [0.0, 0.32, 0.64, 1.0],
        ).createShader(Rect.fromLTRB(left, potTop, right, h)),
    );
    // Hai đốt tre.
    final joint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0x993A2408);
    for (final y in [potTop + (h - potTop) * 0.18, h - (h - potTop) * 0.18]) {
      canvas.drawArc(Rect.fromLTRB(left, y - rim / 2, right, y + rim / 2), 0,
          math.pi, false, joint);
    }
    // Miệng ống bắt sáng.
    canvas.drawArc(
        mouth,
        0,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFFF0D49A));
  }

  @override
  bool shouldRepaint(_BrushPotPainter o) => false;
}
