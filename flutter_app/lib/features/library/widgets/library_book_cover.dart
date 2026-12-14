import 'dart:io';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../models/library_models.dart';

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
        color: BookTifloColors.emeraldGreen,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.4),
      ),
      child: Icon(Icons.check_rounded, size: size * 0.66, color: Colors.white),
    );
  }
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
        File(coverPath!).existsSync();

    final template = BookCoverTemplate.fromKey(coverTemplateKey) ??
        BookCoverTemplate.values[title.hashCode.abs() % BookCoverTemplate.values.length];
    final topColor = coverAccentArgb != null
        ? Color(coverAccentArgb!)
        : template.topColor;
    final bottomColor = coverAccentArgb != null
        ? Color.lerp(Color(coverAccentArgb!), Colors.black, 0.45)!
        : template.bottomColor;

    final initial = title.trim().isNotEmpty
        ? title.trim().characters.first.toUpperCase()
        : 'S';

    return Padding(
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
          gradient: hasFile
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [topColor, bottomColor],
                ),
        ),
        clipBehavior: Clip.antiAlias,
        child: hasFile
            ? Image.file(
                File(coverPath!),
                fit: BoxFit.cover,
                width: width,
                height: height,
              )
            : _TemplateCoverArt(
                title: title,
                author: author,
                initial: initial,
                compact: !showFullTypography && width < 82,
              ),
      ),
    );
  }
}

class _TemplateCoverArt extends StatelessWidget {
  const _TemplateCoverArt({
    required this.title,
    required this.author,
    required this.initial,
    required this.compact,
  });

  final String title;
  final String author;
  final String initial;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Stack(
        children: [
          Positioned(
            right: -6,
            top: -6,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
          ),
          Center(
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFF6DF9F).withValues(alpha: 0.9),
                ),
              ),
              const Spacer(),
              Container(
                width: 18,
                height: 2,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 5),
          Container(width: 26, height: 1.8, color: const Color(0xFFE6C880)),
          if (author.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
