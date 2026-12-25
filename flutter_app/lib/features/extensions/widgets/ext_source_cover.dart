import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../library/models/library_models.dart';
import '../../library/widgets/library_book_cover.dart';
import '../state/ext_store.dart';

/// 10 bìa nguồn có sẵn, ghép từ mẫu bìa sách và hình nền đi kèm app.
const List<(BookCoverTemplate, String?)> kSourceCoverPresets = [
  (BookCoverTemplate.frame, 'thuy_mac_truc'),
  (BookCoverTemplate.royal, 'thuy_mac_nui'),
  (BookCoverTemplate.poster, 'bien_hoang_hon'),
  (BookCoverTemplate.gallery, 'thuy_mac_song'),
  (BookCoverTemplate.bottomBand, 'binh_minh_nui'),
  (BookCoverTemplate.vignette, 'rung_thong_suong'),
  (BookCoverTemplate.leather, null),
  (BookCoverTemplate.tome3d, null),
  (BookCoverTemplate.mystic, null),
  (BookCoverTemplate.classicPaper, null),
];

/// Nguồn chưa chọn bìa thì lấy một mẫu cố định theo mã nguồn.
int defaultSourcePreset(String id) =>
    id.codeUnits.fold<int>(0, (a, b) => a + b) % kSourceCoverPresets.length;

/// Một mẫu bìa có sẵn, co giãn theo khung chứa nó.
class SourcePresetCover extends StatelessWidget {
  const SourcePresetCover({super.key, required this.index, required this.ext});

  final int index;
  final ExtInfo ext;

  @override
  Widget build(BuildContext context) {
    final (template, background) =
        kSourceCoverPresets[index % kSourceCoverPresets.length];
    return BookCoverArt(
      template: template,
      title: ext.name,
      author: Uri.tryParse(ext.source)?.host ?? '',
      image: background == null
          ? null
          : Image.asset('assets/backgrounds/$background.jpg',
              fit: BoxFit.cover, cacheWidth: 400),
    );
  }
}

/// Bìa của một nguồn: ảnh tự nhập, mẫu đã chọn hoặc mẫu mặc định.
class ExtSourceCover extends StatelessWidget {
  const ExtSourceCover(this.ext, {super.key, this.width, this.height, this.radius = 10});

  final ExtInfo ext;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final store = ExtStore.instance;
    final chosen = store.sourceCovers[ext.id] ?? '';
    final preset = chosen.startsWith('preset:')
        ? int.tryParse(chosen.substring(7)) ?? defaultSourcePreset(ext.id)
        : defaultSourcePreset(ext.id);
    final file = store.sourceCoverPath(ext.id);
    final art = SourcePresetCover(index: preset, ext: ext);
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.neo.inkBorder, width: 1.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: file == null
            ? art
            : Image.file(File(file),
                fit: BoxFit.cover,
                cacheWidth: 400,
                errorBuilder: (_, __, ___) => art),
      ),
    );
  }
}
