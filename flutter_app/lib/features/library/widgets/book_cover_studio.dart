import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_controls.dart';
import '../models/library_models.dart';
import 'library_book_cover.dart';

/// Khối chỉnh bìa dùng chung cho Thư viện và Cleanbook: xem trước, đổi màu,
/// chọn mẫu bìa hoặc lấy ảnh từ máy.
class BookCoverStudio extends StatefulWidget {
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
  State<BookCoverStudio> createState() => _BookCoverStudioState();
}

class _BookCoverStudioState extends State<BookCoverStudio> {
  static const _itemW = 74.0;
  static final _count = BookCoverTemplate.values.length;
  // Bắt đầu ở giữa dải để vuốt được cả hai chiều (vô hạn).
  late final ScrollController _strip = ScrollController(
    initialScrollOffset: _itemW * _count * 40,
  );

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final all = BookCoverTemplate.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LibraryBookCoverThumbnail(
              title: w.title,
              author: w.author,
              coverPath: w.coverPath,
              coverTemplateKey: w.template?.keyName,
              coverAccentArgb: w.accentArgb,
              width: 104,
              height: 152,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Đổi ảnh bìa'),
                  const SizedBox(height: 8),
                  NeoBlockButton(
                    icon: Icons.palette_rounded,
                    text: 'Đổi màu',
                    height: 38,
                    onTap: () => w.onChanged(
                      w.coverPath,
                      w.template,
                      BookCoverStudio._colors[
                          (BookCoverStudio._colors.indexOf(w.accentArgb) + 1) %
                              BookCoverStudio._colors.length],
                    ),
                  ),
                  const SizedBox(height: 8),
                  NeoBlockButton(
                    icon: Icons.image_rounded,
                    text: 'Chọn ảnh từ máy',
                    height: 38,
                    onTap: () async {
                      final res = await FilePicker.platform
                          .pickFiles(type: FileType.image);
                      final path = res?.files.single.path;
                      if (path == null) return;
                      w.onChanged(
                        path,
                        (w.template?.keepsImage ?? false) ? w.template : null,
                        w.accentArgb,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Mẫu bìa (vuốt ngang để xem tiếp) — chấm vàng: giữ ảnh cũ',
          style: const TextStyle(fontSize: 11.5),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 132,
          child: ListView.builder(
            controller: _strip,
            itemExtent: _itemW,
            scrollDirection: Axis.horizontal,
            itemBuilder: (ctx, i) {
              final t = all[i % _count];
              final chosen = w.template == t;
              final image = w.coverPath ?? w.originalCoverPath;
              return GestureDetector(
                onTap: () => w.onChanged(
                  t.keepsImage ? image : null,
                  t,
                  w.accentArgb,
                ),
                child: Container(
                  width: _itemW,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: chosen
                                ? BooknewColors.amberGold
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: LibraryBookCoverThumbnail(
                          title: w.title,
                          author: w.author,
                          coverPath: t.keepsImage ? image : null,
                          coverTemplateKey: t.keyName,
                          coverAccentArgb: w.accentArgb,
                          width: 62,
                          height: 90,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (t.keepsImage)
                            const Padding(
                              padding: EdgeInsets.only(right: 3),
                              child: CircleAvatar(
                                  radius: 3,
                                  backgroundColor: BooknewColors.amberGold),
                            ),
                          Flexible(
                            child: Text(t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: chosen
                                        ? FontWeight.w800
                                        : FontWeight.w500)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
