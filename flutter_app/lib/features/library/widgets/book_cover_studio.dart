import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_controls.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';

/// Khối chỉnh bìa dùng chung cho Thư viện và Cleanbook: xem trước, đổi màu,
/// chọn mẫu bìa hoặc lấy ảnh từ máy.
class BookCoverStudio extends StatelessWidget {
  const BookCoverStudio({
    super.key,
    required this.title,
    required this.author,
    required this.originalCoverPath,
    required this.coverPath,
    required this.template,
    required this.accentArgb,
    required this.onChanged,
  });

  final String title;
  final String author;
  final String? originalCoverPath;
  final String? coverPath;
  final BookCoverTemplate? template;
  final int? accentArgb;
  final void Function(String? coverPath, BookCoverTemplate? template, int? accentArgb)
      onChanged;

  static const _colors = <int?>[
    null,
    0xFFD9A648,
    0xFFE86A33,
    0xFFA62639,
    0xFF2E6F5E,
    0xFF2B56C5,
    0xFF6A42A8,
    0xFF7A3E24,
    0xFF2C3643,
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LibraryBookCoverThumbnail(
          title: title,
          author: author,
          coverPath: coverPath,
          coverTemplateKey: template?.keyName,
          coverAccentArgb: accentArgb,
          width: 104,
          height: 152,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Đổi ảnh bìa')),
                  NeoBlockButton(
                    icon: Icons.palette_rounded,
                    text: 'Màu',
                    height: 34,
                    onTap: () => onChanged(
                      coverPath,
                      template,
                      _colors[(_colors.indexOf(accentArgb) + 1) % _colors.length],
                    ),
                  ),
                ],
              ),
              for (final keeps in const [true, false]) ...[
                const SizedBox(height: 10),
                Text(
                  keeps
                      ? 'Mẫu giữ nguyên ảnh bìa cũ:'
                      : 'Mẫu vẽ bìa mới (thay ảnh cũ):',
                  style: const TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 9,
                  children: [
                    for (final t in BookCoverTemplate.values)
                      if (t.keepsImage == keeps)
                        GestureDetector(
                          onTap: () => onChanged(
                            t.keepsImage ? coverPath ?? originalCoverPath : null,
                            t,
                            accentArgb,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 6),
                            decoration: neoRaised(
                              context,
                              radius: 99,
                              color: template == t ? BooknewColors.amberGold : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                    radius: 6,
                                    backgroundColor: keeps ? t.accent : t.swatch),
                                const SizedBox(width: 5),
                                Text(t.label, style: const TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              NeoBlockButton(
                icon: Icons.image_rounded,
                text: 'Chọn ảnh từ máy',
                height: 40,
                onTap: () async {
                  final res =
                      await FilePicker.platform.pickFiles(type: FileType.image);
                  final path = res?.files.single.path;
                  if (path == null) return;
                  onChanged(
                    path,
                    (template?.keepsImage ?? false) ? template : null,
                    accentArgb,
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
