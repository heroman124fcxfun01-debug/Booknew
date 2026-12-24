import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';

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
  static const _dockRoom = 112.0;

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
      final media = MediaQuery.of(context).size;
      final totalH = box.hasBoundedHeight ? box.maxHeight : media.height * 0.7;
      final usable = math.max(240.0, totalH - _dockRoom - 8);
      final tierH = (usable - _tiers * _plank) / _tiers;
      final width = box.maxWidth - 24;
      final inner = width - 16;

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

      final faceH = tierH * 0.93;
      final faceW = faceH * 50 / 72;

      // Chia sách vào từng tầng cho tới khi hết chỗ.
      final tiers = <List<LibraryBook>>[for (var i = 0; i < _tiers; i++) []];
      var next = 0;
      for (var t = 0; t < _tiers; t++) {
        var room = inner - (t == 0 && recent != null ? faceW + 10 : 0);
        while (next < rest.length) {
          final w = _spineW(rest[next]) + 2;
          if (w > room) break;
          room -= w;
          tiers[t].add(rest[next]);
          next++;
        }
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(12, 4, 12, box.hasBoundedHeight ? _dockRoom : 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF1F1109), width: 2.5),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF6B4423), Color(0xFF4A2C14)],
            ),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 8,
                  offset: Offset(0, 4)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Column(
              children: [
                for (var t = 0; t < _tiers; t++)
                  _tier(context, tierH, tiers[t],
                      t == 0 ? recent : null, faceW, faceH),
              ],
            ),
          ),
        ),
      );
    });
  }

  double _spineW(LibraryBook b) => 20.0 + (_h(b.id) % 12);

  Widget _tier(BuildContext context, double tierH, List<LibraryBook> list,
      LibraryBook? face, double faceW, double faceH) {
    return Column(
      children: [
        SizedBox(
          height: tierH,
          child: Stack(
            children: [
              // Ván lưng tối của tầng, có quầng đèn hắt từ trên xuống.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -1.1),
                      radius: 1.0,
                      colors: [
                        const Color(0xFFFFD58A).withValues(alpha: 0.28),
                        const Color(0xFF2C170A),
                      ],
                    ),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in list) ...[
                    _spine(context, b, tierH),
                    const SizedBox(width: 2),
                  ],
                  const Spacer(),
                  if (face != null) _face(face, faceW, faceH),
                ],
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

  Widget _spine(BuildContext context, LibraryBook b, double tierH) {
    final h = _h(b.id);
    final pal = _palettes[h % _palettes.length];
    final accent = b.coverAccentArgb == null ? null : Color(b.coverAccentArgb!);
    final c1 = accent != null && accent.computeLuminance() < 0.7 ? accent : pal[0];
    final c2 = Color.lerp(c1, Colors.black, 0.4)!;
    final height = tierH * (0.74 + (h % 18) / 100);
    final selected = selectedBookIds.contains(b.id) || b.id == highlightedBookId;
    return GestureDetector(
      onTap: () => onTapBook(b),
      onLongPress: () => onMenu(b),
      child: Container(
        width: _spineW(b),
        height: height,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
          gradient: LinearGradient(colors: [c1, c2]),
          border: Border.all(
              color: selected
                  ? const Color(0xFFFFC53D)
                  : Colors.black.withValues(alpha: 0.55),
              width: selected ? 2 : 1),
        ),
        child: Column(
          children: [
            Container(height: 2, color: Colors.white.withValues(alpha: 0.35)),
            const SizedBox(height: 4),
            Expanded(
              child: RotatedBox(
                quarterTurns: 1,
                child: Text(
                  b.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.0,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(height: 2, color: Colors.white.withValues(alpha: 0.35)),
          ],
        ),
      ),
    );
  }

  Widget _face(LibraryBook b, double w, double h) {
    final selected = selectedBookIds.contains(b.id) || b.id == highlightedBookId;
    return GestureDetector(
      onTap: () => onTapBook(b),
      onLongPress: () => onMenu(b),
      child: Container(
        margin: const EdgeInsets.only(left: 8, right: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: selected
              ? Border.all(color: const Color(0xFFFFC53D), width: 2)
              : null,
          boxShadow: const [
            BoxShadow(
                color: Color(0xAA000000), blurRadius: 6, offset: Offset(2, 3)),
          ],
        ),
        child: LibraryBookCoverThumbnail(
          title: b.title,
          author: b.author,
          coverPath: b.coverPath,
          coverTemplateKey: b.coverTemplateKey,
          coverAccentArgb: b.coverAccentArgb,
          width: w,
          height: h,
          cornerRadius: 3,
        ),
      ),
    );
  }
}
