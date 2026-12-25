import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../models/library_models.dart';
import 'book_cover_ornate.dart';

/// Green check badge shown on completed books.
class BookCompletedCheckBadge extends StatelessWidget {
  const BookCompletedCheckBadge({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: BooknewColors.emeraldGreen,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.4),
      ),
      child: Icon(Icons.check_rounded, size: size * 0.66, color: Colors.white),
    );
  }
}

/// Kiểm tra tệp bìa có tồn tại, nhớ kết quả vài giây: danh sách dài không
/// phải đọc ổ đĩa mỗi lần vẽ lại từng ô.
final Map<String, (bool, int)> _coverExists = {};

bool _coverFileExists(String path) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final hit = _coverExists[path];
  if (hit != null && now - hit.$2 < 20000) return hit.$1;
  final ok = File(path).existsSync();
  if (_coverExists.length > 600) _coverExists.clear();
  _coverExists[path] = (ok, now);
  return ok;
}

/// Swiss Neo-Brutalist Book Cover Thumbnail with crisp `1.5px` ink border,
/// hard `2px` offset shadow, local image decoding, or styled template artwork.
class LibraryBookCoverThumbnail extends StatelessWidget {
  const LibraryBookCoverThumbnail({
    super.key,
    required this.title,
    this.author = '',
    this.coverPath,
    this.coverTemplateKey,
    this.coverAccentArgb,
    this.width = 50,
    this.height = 72,
    this.cornerRadius = 8,
    this.showFullTypography = false,
  });

  final String title;
  final String author;
  final String? coverPath;
  final String? coverTemplateKey;
  final int? coverAccentArgb;
  final double width;
  final double height;
  final double cornerRadius;
  final bool showFullTypography;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final hasFile = coverPath != null &&
        coverPath!.isNotEmpty &&
        _coverFileExists(coverPath!);

    final chosen = BookCoverTemplate.fromKey(coverTemplateKey);
    final framed = chosen != null && chosen.keepsImage;
    final drawn =
        chosen != null && !framed ? chosen : BookCoverTemplate.forTitle(title);
    final tint = coverAccentArgb != null ? Color(coverAccentArgb!) : null;
    final Widget base = hasFile
        ? Image.file(
            File(coverPath!),
            fit: BoxFit.cover,
            // Giải mã đúng cỡ hiển thị, ảnh bìa lớn không làm khựng máy.
            cacheWidth: width.isFinite ? (width * 3).round() : null,
          )
        : BookCoverArt(
            template: drawn, title: title, author: author, tint: tint);

    return RepaintBoundary(
      child: Padding(
      padding: const EdgeInsets.only(right: 2, bottom: 2),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(cornerRadius),
          border: Border.all(color: neo.inkBorder, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: neo.hardShadow,
              offset: const Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: framed
            ? BookCoverArt(
                template: chosen!,
                title: title,
                author: author,
                tint: tint,
                // Khung bìa cổ mà sách không có ảnh thì vẽ bìa đầy đủ.
                image: chosen.image != null && !hasFile ? null : base)
            : base,
      ),
      ),
    );
  }
}

/// Vẽ bìa trên khung chuẩn 200x290 rồi co giãn theo chỗ hiển thị.
class BookCoverArt extends StatelessWidget {
  const BookCoverArt({
    super.key,
    required this.template,
    required this.title,
    required this.author,
    this.tint,
    this.image,
  });

  final BookCoverTemplate template;
  final String title;
  final String author;
  final Color? tint;
  final Widget? image;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(width: 200, height: 290, child: _art()),
    );
  }

  Widget _title(Color color,
          {double size = 22, TextAlign align = TextAlign.center}) =>
      Text(title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
              fontFamily: 'Literata',
              fontSize: size,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: color));

  Widget _author(Color color) => Text(author,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontFamily: 'Literata', fontSize: 12, color: color));

  /// Ô đặt tên sách trên từng bìa ảnh (khung 200x290) và màu chữ.
  static const _plates = <String, (Rect, int)>{
    'khong_tuoc': (Rect.fromLTWH(30, 201, 140, 60), 0xFFF3D58C),
    'vai_do': (Rect.fromLTWH(36, 102, 128, 88), 0xFFF3D58C),
    'hoa_hong': (Rect.fromLTWH(48, 90, 104, 110), 0xFFF3D58C),
    'vuon_hoa': (Rect.fromLTWH(36, 98, 128, 94), 0xFF1F3B2D),
    'ba_tu': (Rect.fromLTWH(44, 119, 112, 54), 0xFFF3D58C),
    'dinh_ngoc': (Rect.fromLTWH(39, 192, 122, 60), 0xFFF3D58C),
    'cam_thach': (Rect.fromLTWH(58, 64, 120, 84), 0xFF3A1E14),
    'mat_troi': (Rect.fromLTWH(36, 80, 128, 80), 0xFFF3D58C),
    'hac_vang': (Rect.fromLTWH(33, 152, 134, 60), 0xFFF3D58C),
    'thien_van': (Rect.fromLTWH(40, 172, 120, 56), 0xFFF3D58C),
  };

  /// Ô dán ảnh bìa gốc trên từng bìa cổ, chừa lại phần hoa văn đẹp nhất.
  static const _windows = <String, Rect>{
    'khong_tuoc': Rect.fromLTWH(48, 118, 104, 154),
    'vai_do': Rect.fromLTWH(37, 62, 126, 182),
    'hoa_hong': Rect.fromLTWH(44, 58, 112, 172),
    'vuon_hoa': Rect.fromLTWH(30, 42, 140, 206),
    'ba_tu': Rect.fromLTWH(34, 46, 132, 198),
    'dinh_ngoc': Rect.fromLTWH(33, 42, 134, 206),
    'cam_thach': Rect.fromLTWH(49, 42, 136, 206),
    'mat_troi': Rect.fromLTWH(42, 34, 116, 172),
    'hac_vang': Rect.fromLTWH(42, 108, 116, 164),
    'thien_van': Rect.fromLTWH(45, 126, 110, 150),
  };

  Widget _framedPhoto(String name, Widget photo) => Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/covers/${name}_khung.jpg',
              fit: BoxFit.cover, filterQuality: FilterQuality.medium),
          Positioned.fromRect(
            rect: _windows[name]!,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFFFEDB8),
                    Color(0xFFC8963C),
                    Color(0xFFF3D58C),
                  ],
                ),
                borderRadius: BorderRadius.circular(3),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black54,
                      blurRadius: 7,
                      offset: Offset(3, 4)),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: SizedBox.expand(child: photo),
              ),
            ),
          ),
        ],
      );

  Widget _bound(String name) {
    final (plate, ink) = _plates[name]!;
    final color = tint == null ? Color(ink) : Color.lerp(tint, Color(ink), 0.4)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/covers/$name.jpg',
            fit: BoxFit.cover, filterQuality: FilterQuality.medium),
        Positioned.fromRect(
          rect: plate,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: plate.width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontFamily: 'EBGaramond',
                            fontSize: 18,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: color)),
                    if (author.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'EBGaramond',
                              fontSize: 10.5,
                              color: color.withValues(alpha: 0.85))),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _art() {
    final bound = template.image;
    if (bound != null) {
      final photo = image;
      return template.keepsImage && photo != null
          ? _framedPhoto(bound, photo)
          : _bound(bound);
    }
    final accent = tint ?? template.accent;
    final back = template.swatch;
    final light = back.computeLuminance() > 0.5;
    final ink = light ? const Color(0xFF2A211B) : const Color(0xFFF6EBD6);
    Widget framedImage(EdgeInsets pad, {Color? border, double turn = 0}) =>
        Padding(
          padding: pad,
          child: Transform.rotate(
            angle: turn,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: border ?? accent, width: 2),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black54,
                      blurRadius: 10,
                      offset: Offset(5, 7)),
                ],
              ),
              child: SizedBox.expand(child: image),
            ),
          ),
        );
    Widget caption(Color color) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(color, size: 17),
            const SizedBox(height: 3),
            _author(color),
          ],
        );
    Widget boxed(Widget image, {Color? fill, bool top = false}) => Stack(
          fit: StackFit.expand,
          children: [
            image,
            Positioned(
              left: top ? 0 : 12,
              right: top ? 0 : 12,
              top: top ? 0 : null,
              bottom: top ? null : 12,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (fill ?? back).withValues(alpha: 0.92),
                  border: Border(left: BorderSide(color: accent, width: 5)),
                ),
                child: caption(ink),
              ),
            ),
          ],
        );
    Widget mounted(double imageHeight, EdgeInsets pad, {double turn = 0}) =>
        ColoredBox(
          color: back,
          child: Column(
            children: [
              SizedBox(
                  height: imageHeight,
                  child: framedImage(pad, turn: turn)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(child: caption(ink)),
                ),
              ),
            ],
          ),
        );
    Widget drawn({
      required List<Color> colors,
      required Color text,
      IconData? emblem,
      bool border = true,
      bool spine = false,
      CrossAxisAlignment align = CrossAxisAlignment.center,
    }) =>
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (spine)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 18,
                  child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.35)),
                ),
              if (border)
                Container(
                  margin: EdgeInsets.fromLTRB(spine ? 26 : 12, 12, 12, 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: accent, width: 1.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(spine ? 34 : 22, 26, 22, 24),
                child: Column(
                  crossAxisAlignment: align,
                  children: [
                    if (emblem != null)
                      Icon(emblem, color: accent, size: 34),
                    const SizedBox(height: 18),
                    _title(text,
                        align: align == CrossAxisAlignment.start
                            ? TextAlign.left
                            : TextAlign.center),
                    const Spacer(),
                    Container(width: 60, height: 2.5, color: accent),
                    const SizedBox(height: 8),
                    _author(text),
                  ],
                ),
              ),
            ],
          ),
        );
    final deep = Color.lerp(tint ?? back, Colors.black, 0.45)!;
    final base = tint == null ? back : Color.lerp(tint, Colors.black, 0.2)!;

    return switch (template) {
      BookCoverTemplate.frame => ColoredBox(
          color: back, child: framedImage(const EdgeInsets.all(14))),
      BookCoverTemplate.bottomBand => Column(
          children: [
            Expanded(child: SizedBox.expand(child: image)),
            Container(height: 4, color: accent),
            Container(
                width: double.infinity,
                color: back,
                padding: const EdgeInsets.all(10),
                child: caption(ink)),
          ],
        ),
      BookCoverTemplate.plaque => boxed(image!),
      BookCoverTemplate.magazine => boxed(image!, top: true),
      BookCoverTemplate.hardcover3d => ColoredBox(
          color: back,
          child: Row(
            children: [
              Container(width: 18, color: accent.withValues(alpha: 0.85)),
              Expanded(
                  child: framedImage(const EdgeInsets.fromLTRB(8, 10, 12, 14))),
            ],
          ),
        ),
      BookCoverTemplate.floating3d =>
        mounted(188, const EdgeInsets.fromLTRB(22, 16, 22, 8)),
      BookCoverTemplate.poster => Stack(
          fit: StackFit.expand,
          children: [
            image!,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.center,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xF214161D)],
                ),
              ),
            ),
            Positioned(
                left: 12, right: 12, bottom: 14, child: caption(accent)),
          ],
        ),
      BookCoverTemplate.royal => Stack(
          fit: StackFit.expand,
          children: [
            image!,
            for (final inset in const [6.0, 13.0])
              Padding(
                padding: EdgeInsets.all(inset),
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        border: Border.all(color: accent, width: 3))),
              ),
          ],
        ),
      BookCoverTemplate.gallery =>
        mounted(210, const EdgeInsets.fromLTRB(16, 16, 16, 4)),
      BookCoverTemplate.crystal3d => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent.withValues(alpha: 0.75), back]),
          ),
          child: framedImage(const EdgeInsets.all(20),
              border: Colors.white70),
        ),
      BookCoverTemplate.ribbon => Stack(
          fit: StackFit.expand,
          children: [
            image!,
            Positioned(
              left: 0,
              right: 0,
              bottom: 44,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: accent.withValues(alpha: 0.95),
                child: _title(Colors.white, size: 16),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: Center(child: _author(Colors.white)),
            ),
          ],
        ),
      BookCoverTemplate.classicPaper => drawn(
          colors: [base, Color.lerp(base, const Color(0xFFB89A6A), 0.35)!],
          text: const Color(0xFF3A2A1C),
          emblem: Icons.local_florist_outlined),
      BookCoverTemplate.minimal => drawn(
          colors: [base, deep],
          text: Colors.white,
          border: false,
          align: CrossAxisAlignment.start),
      BookCoverTemplate.mystic => drawn(
          colors: [base, deep],
          text: ink,
          emblem: Icons.auto_awesome_rounded),
      BookCoverTemplate.literary => drawn(
          colors: [base, base],
          text: const Color(0xFF203A30),
          emblem: Icons.menu_book_rounded,
          border: false),
      BookCoverTemplate.leather => drawn(
          colors: [base, deep], text: ink, spine: true),
      BookCoverTemplate.tome3d => drawn(
          colors: [base, deep],
          text: accent,
          spine: true,
          emblem: Icons.diamond_outlined),
      BookCoverTemplate.relief3d => drawn(
          colors: [Color.lerp(base, Colors.white, 0.18)!, deep],
          text: ink,
          emblem: Icons.stars_rounded),
      // 15 mẫu hoa văn nằm ở book_cover_ornate.dart.
      _ => OrnateCover(
          template: template,
          title: title,
          author: author,
          accent: accent,
          image: image),
    };
  }
}
