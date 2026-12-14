import '../../../ui/widgets/fast_scrollbar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'reader_cast_section.dart';
import '../../studio/widgets/vieneu_voice_library.dart';
import '../../studio/services/vieneu_bridge.dart';
import '../../studio/models/studio_models.dart';
import '../../studio/state/studio_controller.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../../../ui/widgets/neo_droplet_segmented.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../data/book_images.dart';
import '../models/reader_models.dart';
import '../state/reader_audio_controller.dart';
import 'translation_packs_dialog.dart';

/// Quick Translate Popover (Off / Bilingual / Replace + Target Language).
Future<void> showReaderQuickTranslateDialog({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ValueChanged<AdvancedReaderSettings> onChanged,
}) {
  return showNeoFloatingDialog<void>(
    context: context,
    builder: (ctx) {
      var local = settings;
      return StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Dịch nhanh trong sách',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              const Text(
                'Hiển thị bản dịch song ngữ bên dưới từng đoạn hoặc thay thế trực tiếp văn bản.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ReaderTranslationMode.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: local.translationMode == m,
                    onSelected: (_) {
                      setS(() => local = local.copyWith(translationMode: m));
                      onChanged(local);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              const Text('Ngôn ngữ đích',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: const [
                  ('vi', 'Tiếng Việt'),
                  ('en', 'English'),
                  ('zh', '中文'),
                  ('ja', '日本語'),
                ].map((pair) {
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: local.targetLanguage == pair.$1,
                    onSelected: (_) {
                      setS(() =>
                          local = local.copyWith(targetLanguage: pair.$1));
                      onChanged(local);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              NeoSurfacePillButton(
                text: 'Tải gói dịch ngoại tuyến',
                leadingIcon: const Icon(Icons.download_rounded, size: 16),
                onTap: () => showTranslationPacksDialog(ctx),
              ),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: 'Xong',
                onTap: () {
                  // Cập nhật lại để thử dịch những đoạn trước đó bị lỗi.
                  onChanged(local);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// In-Book Search Sheet (Current chapter or Whole book, Vietnamese diacritic-insensitive).
Future<void> showReaderSearchSheet({
  required BuildContext context,
  required List<LibraryChapterContent> chapters,
  required int currentChapterIndex,
  required void Function(int chapterIndex, int paragraphIndex) onJumpTo,
}) {
  final queryCtrl = TextEditingController();
  bool wholeBook = true;
  List<ReaderSearchMatch> results = const [];

  List<ReaderSearchMatch> runSearch(String q, bool searchAll) {
    final trimmed = q.trim();
    if (trimmed.isEmpty) return const [];
    final normQ = stripVietnameseDiacritics(trimmed);
    final matches = <ReaderSearchMatch>[];
    final start = searchAll ? 0 : currentChapterIndex;
    final end = searchAll ? chapters.length - 1 : currentChapterIndex;
    for (var ci = start; ci <= end; ci++) {
      final ch = chapters[ci];
      for (var pi = 0; pi < ch.paragraphs.length; pi++) {
        final raw = ch.paragraphs[pi];
        final normRaw = stripVietnameseDiacritics(raw);
        final idx = normRaw.indexOf(normQ);
        if (idx >= 0) {
          final from = (idx - 28).clamp(0, raw.length);
          final to = (idx + trimmed.length + 52).clamp(0, raw.length);
          matches.add(ReaderSearchMatch(
            chapterIndex: ci,
            chapterTitle: ch.title,
            paragraphIndex: pi,
            snippet: raw.substring(from, to),
            matchStart: idx - from,
            matchLength: trimmed.length,
          ));
          if (matches.length >= 160) return matches;
        }
      }
    }
    return matches;
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Tìm kiếm trong sách (Hỗ trợ không dấu)',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: queryCtrl,
                      autofocus: true,
                      onChanged: (v) =>
                          setS(() => results = runSearch(v, wholeBook)),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        hintText: 'Nhập từ khóa, tên nhân vật…',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(wholeBook ? 'Toàn sách' : 'Chương này'),
                    selected: wholeBook,
                    onSelected: (_) => setS(() {
                      wholeBook = !wholeBook;
                      results = runSearch(queryCtrl.text, wholeBook);
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Tìm thấy ${results.length} kết quả',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(
                          queryCtrl.text.trim().isEmpty
                              ? 'Nhập từ khóa để tìm kiếm nhanh trong sách.'
                              : 'Không tìm thấy kết quả phù hợp.',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: results.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final m = results[i];
                          return NeoTile(child: ListTile(
                            dense: true,
                            title: Text(
                              '${m.chapterTitle} · Đoạn #${m.paragraphIndex + 1}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              '…${m.snippet}…',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              onJumpTo(m.chapterIndex, m.paragraphIndex);
                            },
                          ));
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 3-Tab TOC / Bookmarks / Notes Sheet.
Future<void> showReaderTocBookmarksNotesSheet({
  required BuildContext context,
  required LibraryBook book,
  required List<LibraryChapterContent> chapters,
  required int currentChapterIndex,
  required List<ReaderBookmarkItem> bookmarks,
  required List<ReaderNoteItem> notes,
  required void Function(int chapterIndex, int paragraphIndex) onJumpTo,
  required ValueChanged<String> onDeleteBookmark,
  required ValueChanged<String> onDeleteNote,
}) {
  var tab = 0;
  final images = loadBookImages(book, chapters);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.76,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (_, scrollCtrl) => StatefulBuilder(
        builder: (ctx, setS) {
          final pages = <Widget>[
                  // Tab 1: TOC
                  FastScrollbar(controller: scrollCtrl, child: ListView.separated(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.only(right: 14),
                    itemCount: chapters.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final ch = chapters[i];
                      final active = i == currentChapterIndex;
                      return NeoTile(child: ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 13,
                          backgroundColor: active
                              ? BooknewColors.coralRed
                              : Colors.grey.withValues(alpha: 0.2),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : null,
                            ),
                          ),
                        ),
                        title: Text(
                          ch.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                active ? FontWeight.w900 : FontWeight.w600,
                            color: active ? BooknewColors.coralRed : null,
                          ),
                        ),
                        subtitle: Text(
                          '${ch.paragraphs.length} đoạn văn',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onJumpTo(i, 0);
                        },
                      ));
                    },
                  )),

                  // Tab 2: Bookmarks
                  bookmarks.isEmpty
                      ? const Center(
                          child: Text(
                            'Chưa có dấu trang nào.\nNhấn biểu tượng dấu trang hoặc nhấn giữ đoạn văn để thêm.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5),
                          ),
                        )
                      : ListView.separated(
                          itemCount: bookmarks.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final bm = bookmarks[i];
                            return NeoTile(child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.bookmark_rounded,
                                  color: BooknewColors.amberGold),
                              title: Text(
                                '${bm.chapterTitle} · Đoạn #${bm.paragraphIndex + 1}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                bm.excerpt,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18),
                                onPressed: () {
                                  onDeleteBookmark(bm.id);
                                  Navigator.of(ctx).pop();
                                },
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                onJumpTo(bm.chapterIndex, bm.paragraphIndex);
                              },
                            ));
                          },
                        ),

                  // Tab 3: Notes
                  notes.isEmpty
                      ? const Center(
                          child: Text(
                            'Chưa có ghi chú nào.\nNhấn giữ vào đoạn văn bất kỳ để thêm ghi chú.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5),
                          ),
                        )
                      : ListView.separated(
                          itemCount: notes.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final n = notes[i];
                            return NeoTile(child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.sticky_note_2_rounded,
                                  color: BooknewColors.emeraldGreen),
                              title: Text(
                                n.noteText,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                '${n.chapterTitle} · "${n.excerpt}"',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18),
                                onPressed: () {
                                  onDeleteNote(n.id);
                                  Navigator.of(ctx).pop();
                                },
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                onJumpTo(n.chapterIndex, n.paragraphIndex);
                              },
                            ));
                          },
                        ),
                  _BookImageGrid(
                    images: images,
                    controller: scrollCtrl,
                    onJump: (chapter) {
                      Navigator.of(ctx).pop();
                      onJumpTo(chapter, 0);
                    },
                  ),
          ];
          final labels = [
            'Mục lục',
            'Dấu trang ${bookmarks.length}',
            'Ghi chú ${notes.length}',
          ];
          return Column(
            children: [
              NeoSheetHeader(title: book.title),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 18, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: NeoDropletSegmented<int>(
                        values: const [0, 1, 2],
                        selected: tab,
                        labelOf: (i) => labels[i],
                        onChanged: (i) => setS(() => tab = i),
                      ),
                    ),
                    const SizedBox(width: 12),
                    NeoCircleIconButton(
                      size: 44,
                      highlighted: true,
                      highlightBg: tab == 3
                          ? BooknewColors.coralRed
                          : BooknewColors.amberGold,
                      onTap: () => setS(() => tab = 3),
                      child: Icon(Icons.photo_library_rounded,
                          size: 20,
                          color: tab == 3 ? Colors.white : Colors.black87),
                    ),
                  ],
                ),
              ),
              Expanded(child: pages[tab]),
            ],
          );
        },
      ),
    ),
  );
}

/// Lưới 2 cột mọi ảnh trong sách; chạm ảnh để tới chương, nút kính lúp để phóng to.
class _BookImageGrid extends StatelessWidget {
  const _BookImageGrid({
    required this.images,
    required this.controller,
    required this.onJump,
  });

  final Future<List<BookImage>> images;
  final ScrollController controller;
  final ValueChanged<int> onJump;

  void _zoom(BuildContext context, BookImage image) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 6,
                child: Image.memory(image.bytes, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 40,
              right: 16,
              child: NeoCircleIconButton(
                size: 40,
                onTap: () => Navigator.of(ctx).pop(),
                child: const Icon(Icons.close_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BookImage>>(
      future: images,
      builder: (context, snap) {
        final list = snap.data;
        if (list == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (list.isEmpty) {
          return const Center(child: Text('Sách này không có ảnh.'));
        }
        return GridView.builder(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 4, 18, 24),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.82,
          ),
          itemCount: list.length,
          itemBuilder: (context, i) {
            final image = list[i];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => onJump(image.chapterIndex),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: neoRaised(context, radius: 14),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.memory(
                              image.bytes,
                              fit: BoxFit.contain,
                              cacheWidth: 480,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.broken_image_rounded),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            right: 0,
                            child: NeoCircleIconButton(
                              size: 32,
                              onTap: () => _zoom(context, image),
                              child:
                                  const Icon(Icons.zoom_in_rounded, size: 17),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(image.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5)),
              ],
            );
          },
        );
      },
    );
  }
}

/// Complete Appearance (`Aa`) Sheet: 11 Paper Themes + Custom Photo Background,
/// Font/Weight, Typography/Margins, Vertical vs Paginated + 6 Page Turn Effects.
Future<void> showReaderAppearanceSheet({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ValueChanged<AdvancedReaderSettings> onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      var local = settings;
      return StatefulBuilder(
        builder: (ctx, setS) {
          void emit(AdvancedReaderSettings next) {
            setS(() => local = next);
            onChanged(next);
          }

          Widget line(String label, Widget control) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(label,
                            style: const TextStyle(fontSize: 13.5))),
                    control,
                  ],
                ),
              );

          return DraggableScrollableSheet(
            initialChildSize: 0.5,
            minChildSize: 0.3,
            maxChildSize: 0.5,
            expand: false,
            builder: (_, scrollCtrl) => Column(
              children: [
                const NeoSheetHeader(title: 'Cài đặt hiển thị'),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(18, 8, 20, 28),
                    children: [
                      line(
                        'Font chữ',
                        NeoDropdown<ReaderFontOption>(
                          title: 'Font chữ',
                          values: ReaderFontOption.values,
                          selected: local.font,
                          labelOf: (f) => f.label,
                          styleOf: (f) =>
                              TextStyle(fontFamily: f.fontFamily, fontSize: 14),
                          onChanged: (f) => emit(local.copyWith(font: f)),
                        ),
                      ),
                      const Text('Độ đậm chữ', style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                      NeoDropletSegmented<ReaderFontWeightOption>(
                        values: const [
                          ReaderFontWeightOption.light,
                          ReaderFontWeightOption.regular,
                          ReaderFontWeightOption.semiBold,
                        ],
                        selected: local.fontWeight,
                        labelOf: (w) => switch (w) {
                          ReaderFontWeightOption.light => 'Mảnh',
                          ReaderFontWeightOption.regular => 'Đậm vừa',
                          _ => 'Đậm',
                        },
                        onChanged: (w) => emit(local.copyWith(fontWeight: w)),
                      ),
                      const Divider(height: 22),
                      line(
                        'Dịch',
                        NeoDropdown<ReaderTranslationMode>(
                          title: 'Dịch',
                          values: ReaderTranslationMode.values,
                          selected: local.translationMode,
                          labelOf: (m) => m.label,
                          onChanged: (m) =>
                              emit(local.copyWith(translationMode: m)),
                        ),
                      ),
                      NeoStepper(
                        label: 'Cỡ chữ',
                        value: local.fontSize,
                        min: 13,
                        max: 48,
                        step: 1,
                        format: (v) => '${v.round()} sp',
                        onChanged: (v) => emit(local.copyWith(fontSize: v)),
                      ),
                      const SizedBox(height: 6),
                      const Text('Kiểu lật trang',
                          style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                      NeoDropletSegmented<bool>(
                        values: const [false, true],
                        selected: local.isPaginatedMode,
                        labelOf: (v) => v ? 'Chạm lật trang' : 'Cuộn dọc',
                        onChanged: (v) =>
                            emit(local.copyWith(isPaginatedMode: v)),
                      ),
                      if (local.isPaginatedMode) ...[
                        line(
                          'Hiệu ứng lật',
                          NeoDropdown<ReaderPageEffect>(
                            title: 'Hiệu ứng lật',
                            values: ReaderPageEffect.values,
                            selected: local.pageEffect,
                            labelOf: (e) => e.label,
                            onChanged: (e) =>
                                emit(local.copyWith(pageEffect: e)),
                          ),
                        ),
                        NeoStepper(
                          label: 'Tốc độ lật',
                          value: local.pageTurnSpeedMs.toDouble(),
                          min: 150,
                          max: 650,
                          step: 50,
                          format: (v) => '${v.round()} ms',
                          onChanged: (v) => emit(
                              local.copyWith(pageTurnSpeedMs: v.round())),
                        ),
                      ],
                      const Divider(height: 22),
                      NeoStepper(
                        label: 'Lề trái / phải',
                        value: local.horizontalMargin,
                        min: 10,
                        max: 44,
                        step: 2,
                        format: (v) => '${v.round()} dp',
                        onChanged: (v) =>
                            emit(local.copyWith(horizontalMargin: v)),
                      ),
                      NeoStepper(
                        label: 'Giãn dòng',
                        value: local.lineHeight,
                        min: 1.2,
                        max: 2.25,
                        step: 0.1,
                        format: (v) => '${v.toStringAsFixed(2)}x',
                        onChanged: (v) => emit(local.copyWith(lineHeight: v)),
                      ),
                      NeoStepper(
                        label: 'Cách đoạn',
                        value: local.paragraphSpacing,
                        min: 4,
                        max: 48,
                        step: 2,
                        format: (v) => '${v.round()} dp',
                        onChanged: (v) =>
                            emit(local.copyWith(paragraphSpacing: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Căn đều hai bên',
                        value: local.justifyText,
                        onChanged: (v) =>
                            emit(local.copyWith(justifyText: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Thụt đầu dòng',
                        value: local.firstLineIndent,
                        onChanged: (v) =>
                            emit(local.copyWith(firstLineIndent: v)),
                      ),
                      NeoSwitchRow(
                        title: 'Vân giấy thật',
                        value: local.paperGrainEnabled,
                        onChanged: (v) =>
                            emit(local.copyWith(paperGrainEnabled: v)),
                      ),
                      const Divider(height: 22),
                      const Text('Màu giấy', style: TextStyle(fontSize: 13.5)),
                      const SizedBox(height: 8),
                SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AdvancedReaderTheme.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final t = AdvancedReaderTheme.values[i];
                      final selected = local.theme == t;
                      return GestureDetector(
                        onTap: () async {
                          if (t == AdvancedReaderTheme.customImage &&
                              local.customBgImagePath.isEmpty) {
                            final picked = await FilePicker.platform.pickFiles(
                              type: FileType.image,
                            );
                            if (picked != null &&
                                picked.files.single.path != null) {
                              emit(local.copyWith(
                                theme: t,
                                customBgImagePath: picked.files.single.path!,
                              ));
                              return;
                            }
                          }
                          emit(local.copyWith(theme: t));
                        },
                        child: Container(
                          width: 72,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(boxShadow: neoDrop(context),
                            color: t.background,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? BooknewColors.coralRed
                                  : Colors.grey.withValues(alpha: 0.4),
                              width: selected ? 2.4 : 1.2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (t == AdvancedReaderTheme.customImage)
                                Icon(Icons.image_rounded,
                                    size: 20, color: t.textColor)
                              else
                                Text(
                                  'Aa',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: t.textColor,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Text(
                                t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                if (local.theme == AdvancedReaderTheme.customImage) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: NeoSurfacePillButton(
                          text: 'Chọn ảnh nền khác',
                          height: 36,
                          onTap: () async {
                            final picked = await FilePicker.platform
                                .pickFiles(type: FileType.image);
                            if (picked != null &&
                                picked.files.single.path != null) {
                              emit(local.copyWith(
                                  customBgImagePath: picked.files.single.path!));
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(
                            local.customBgDarkText ? 'Chữ tối' : 'Chữ sáng'),
                        selected: local.customBgDarkText,
                        onSelected: (v) =>
                            emit(local.copyWith(customBgDarkText: v)),
                      ),
                    ],
                  ),
                  _LabeledSlider(
                    label:
                        'Độ phủ mờ ảnh nền (${(local.customBgOverlayAlpha * 100).round()}%)',
                    value: local.customBgOverlayAlpha,
                    min: 0.1,
                    max: 0.9,
                    onChanged: (v) =>
                        emit(local.copyWith(customBgOverlayAlpha: v)),
                  ),
                ],

                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Complete Audio, TTS, Character Voice Casting & Pronunciation Dictionary Sheet.
Future<void> showReaderAudioSettingsSheet({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ReaderAudioController audioController,
  required List<LibraryChapterContent> chapters,
  required ValueChanged<AdvancedReaderSettings> onChanged,
}) {
  final wordCtrl = TextEditingController();
  final spokenCtrl = TextEditingController();
  bool isGlobalRule = true;
  bool showAdvanced = false;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      var local = settings;
      return StatefulBuilder(
        builder: (ctx, setS) {
          void emit(AdvancedReaderSettings next) {
            setS(() => local = next);
            onChanged(next);
          }

          final basePitch = voiceProfilePitch(local.ttsVoiceProfile);
          final advanced = local.ttsSpeechRate != 0.5 ||
              (local.ttsPitch - basePitch).abs() > 0.001 ||
              showAdvanced;
          final vieNeu = local.ttsEngine == ReaderTtsEngine.vieNeuTurbo;

          return AnimatedBuilder(
            animation: audioController,
            builder: (_, __) => Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: DraggableScrollableSheet(
              initialChildSize: 0.5,
              minChildSize: 0.3,
              maxChildSize: 0.5,
              expand: false,
              builder: (_, scrollCtrl) => Column(
                children: [
                  const NeoSheetHeader(
                    title: 'Cài đặt nghe sách',
                    subtitle: 'Giọng dẫn truyện, tinh chỉnh TTS & âm thanh nền',
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(18, 14, 20, 24),
                      children: [
                  NeoDropletSegmented<ReaderTtsEngine>(
                    height: 52,
                    values: ReaderTtsEngine.values,
                    selected: local.ttsEngine,
                    labelOf: (e) => e == ReaderTtsEngine.vieNeuTurbo
                        ? 'VieNeu V3 Turbo'
                        : 'TTS hệ thống',
                    onChanged: (e) => emit(local.copyWith(ttsEngine: e)),
                  ),
                  const SizedBox(height: 14),
                  if (vieNeu)
                    _VieNeuVoicePicker(onPicked: (name) async {
                      await StudioController.current?.adoptVieNeuVoice(name);
                      await audioController.applyVoiceChange();
                    })
                  else
                    NeoDropdown<String>(
                      expand: true,
                      title: 'Giọng hệ thống',
                      values: kReaderVoiceProfiles,
                      selected: local.ttsVoiceProfile,
                      labelOf: (v) => v,
                      onChanged: (v) => emit(withVoiceProfile(local, v)),
                    ),
                  const SizedBox(height: 14),
                  if (!vieNeu) Container(
                    padding: const EdgeInsets.all(12),
                    decoration: neoRaised(context),
                    child: Column(
                      children: [
                        NeoSwitchRow(
                          icon: Icons.tune_rounded,
                          title: 'Tùy chỉnh nâng cao',
                          value: advanced,
                          onChanged: (v) {
                            showAdvanced = v;
                            emit(v
                                ? local.copyWith()
                                : local.copyWith(
                                    ttsSpeechRate: 0.5, ttsPitch: basePitch));
                          },
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Độ cao',
                          value: local.ttsPitch,
                          min: 0.7,
                          max: 1.45,
                          step: 0.05,
                          format: (v) => '${v.toStringAsFixed(2)}x',
                          onChanged: (v) => emit(local.copyWith(ttsPitch: v)),
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Tốc độ',
                          value: local.ttsSpeechRate,
                          min: 0.25,
                          max: 0.95,
                          step: 0.05,
                          format: (v) => '${(v * 2).toStringAsFixed(2)}x',
                          onChanged: (v) =>
                              emit(local.copyWith(ttsSpeechRate: v)),
                        ),
                        NeoStepper(
                          enabled: advanced,
                          label: 'Ngắt câu',
                          value: local.ttsParagraphPauseMs.toDouble(),
                          min: 0,
                          max: 1200,
                          step: 50,
                          format: (v) => '${v.round()}ms',
                          onChanged: (v) => emit(local.copyWith(
                              ttsParagraphPauseMs: v.round())),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  NeoSwitchRow(
                    title: 'Tô sáng từng từ khi đang đọc',
                    value: local.ttsHighlightWord,
                    onChanged: (v) => emit(local.copyWith(ttsHighlightWord: v)),
                  ),
                  const Text('Hẹn giờ tắt', style: TextStyle(fontSize: 13.5)),
                  const SizedBox(height: 8),
                  NeoDropletSegmented<int>(
                    values: const [0, 15, 30, 45, 60],
                    selected: local.sleepTimerMinutes,
                    labelOf: (m) => m == 0 ? 'Tắt' : "$m'",
                    onChanged: (m) =>
                        emit(local.copyWith(sleepTimerMinutes: m)),
                  ),
                  const SizedBox(height: 12),
                  NeoSwitchRow(
                    icon: Icons.music_note_rounded,
                    title: 'Âm thanh nền',
                    value: local.ambientSound != ReaderAmbientSound.none,
                    onChanged: (v) => emit(local.copyWith(
                        ambientSound: v
                            ? ReaderAmbientSound.eveningPiano
                            : ReaderAmbientSound.none)),
                  ),
                  _AmbientPicker(
                    settings: local,
                    onChanged: emit,
                  ),
                  if (local.ambientSound != ReaderAmbientSound.none)
                    NeoStepper(
                      label: 'Âm lượng nền',
                      value: local.ambientVolume,
                      min: 0.05,
                      max: 0.9,
                      step: 0.05,
                      format: (v) => '${(v * 100).round()}%',
                      onChanged: (v) => emit(local.copyWith(ambientVolume: v)),
                    ),
                  const Divider(height: 26),
                  // 4. Chế độ giọng nhân vật
                  ReaderCastSection(
                      controller: audioController, chapters: chapters),

                  const Divider(height: 20),
                  // 5. Pronunciation Dictionary
                  const Text('TỪ ĐIỂN PHÁT ÂM RIÊNG',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: wordCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Từ gốc (vd: Harry)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: spokenCtrl,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Đọc là (vd: Ha-ri)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      NeoDropletSwitch(
                        value: isGlobalRule,
                        onChanged: (v) => setS(() => isGlobalRule = v),
                      ),
                      const SizedBox(width: 8),
                      Text(isGlobalRule ? 'Toàn ứng dụng' : 'Chỉ sách này',
                          style: const TextStyle(fontSize: 12)),
                      const Spacer(),
                      SizedBox(
                        width: 148,
                        child: NeoPrimaryButton(
                          text: '+ Thêm phát âm',
                          height: 36,
                          onTap: () async {
                            await audioController.addPronunciationRule(
                              sourceWord: wordCtrl.text,
                              spokenAs: spokenCtrl.text,
                              isGlobal: isGlobalRule,
                            );
                            wordCtrl.clear();
                            spokenCtrl.clear();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...audioController.pronunciationRules.map((r) => NeoTile(child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        title: Text(
                          '${r.sourceWord}  →  ${r.spokenAs}',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          r.isGlobal ? 'Áp dụng mọi sách' : 'Chỉ sách hiện tại',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18),
                          onPressed: () =>
                              audioController.deletePronunciationRule(r.id),
                        ),
                      ))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ),
          );
        },
      );
    },
  );
}

/// Một danh sách duy nhất: nhạc nền có sẵn rồi tới nhạc tự nhập.
class _AmbientPicker extends StatelessWidget {
  const _AmbientPicker({required this.settings, required this.onChanged});

  final AdvancedReaderSettings settings;
  final ValueChanged<AdvancedReaderSettings> onChanged;

  static const _file = 'file:';

  @override
  Widget build(BuildContext context) {
    final studio = StudioController.current;
    if (studio == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: studio,
      builder: (context, _) {
        final tracks = {
          for (final t in studio.customAmbientTracks)
            '$_file${t.filePath}': t.title,
        };
        final builtin = {
          for (final v in ReaderAmbientSound.values)
            if (v != ReaderAmbientSound.custom) v.name: v,
        };
        var selected = settings.ambientSound.name;
        if (settings.ambientSound == ReaderAmbientSound.custom) {
          final key = '$_file${settings.ambientCustomPath}';
          selected = tracks.containsKey(key) ? key : ReaderAmbientSound.none.name;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NeoDropdown<String>(
              expand: true,
              title: 'Âm thanh nền',
              values: [...builtin.keys, ...tracks.keys],
              selected: selected,
              labelOf: (k) => tracks[k] ?? builtin[k]?.label ?? '',
              onChanged: (k) => onChanged(k.startsWith(_file)
                  ? settings.copyWith(
                      ambientSound: ReaderAmbientSound.custom,
                      ambientCustomPath: k.substring(_file.length),
                    )
                  : settings.copyWith(ambientSound: builtin[k])),
            ),
            const SizedBox(height: 10),
            NeoBlockButton(
              text: 'Nhập nhạc nền từ máy',
              icon: Icons.upload_file_rounded,
              height: 40,
              enabled: !studio.isImportingAmbient,
              onTap: () async {
                final before = studio.customAmbientTracks.length;
                await studio.importCustomAmbientTrack();
                if (studio.customAmbientTracks.length == before) return;
                onChanged(settings.copyWith(
                  ambientSound: ReaderAmbientSound.custom,
                  ambientCustomPath: studio.customAmbientTracks.first.filePath,
                ));
              },
            ),
          ],
        );
      },
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Text(label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// Cao độ gốc của từng giọng hệ thống (cùng bảng với Studio).
double voiceProfilePitch(String name) {
  for (final p in StudioVoicePreset.values) {
    if (p.displayName == name) return p.defaultPitch;
  }
  return 1.0;
}

/// Chọn giọng hệ thống là đổi cả cao độ, nếu không nghe sẽ y hệt nhau.
AdvancedReaderSettings withVoiceProfile(
        AdvancedReaderSettings settings, String name) =>
    settings.copyWith(
        ttsVoiceProfile: name, ttsPitch: voiceProfilePitch(name));

/// Chọn giọng VieNeu ngay trong trình đọc (đổi là đọc bằng giọng mới ngay).
class _VieNeuVoicePicker extends StatefulWidget {
  const _VieNeuVoicePicker({required this.onPicked});

  final Future<void> Function(String name) onPicked;

  @override
  State<_VieNeuVoicePicker> createState() => _VieNeuVoicePickerState();
}

class _VieNeuVoicePickerState extends State<_VieNeuVoicePicker> {
  List<VieNeuVoiceInfo> _voices = const [];
  String _selected = VieNeuBridge.defaultVoice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final voices = await VieNeuBridge.voices();
      if (!mounted) return;
      setState(() {
        _voices = voices;
        _selected = prefs.getString(VieNeuBridge.prefVoiceKey) ?? _selected;
      });
    } catch (_) {}
  }

  Future<void> _select(String name) async {
    setState(() => _selected = name);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(VieNeuBridge.prefVoiceKey, name);
    await widget.onPicked(name);
  }

  @override
  Widget build(BuildContext context) {
    if (_voices.isEmpty) {
      return const Text('Chưa có danh sách giọng (tải gói VieNeu trong Studio)',
          style: TextStyle(fontSize: 12));
    }
    VieNeuVoiceInfo? current;
    for (final v in _voices) {
      if (v.name == _selected) current = v;
    }
    return VieNeuVoiceBox(
      voice: current ?? _voices.first,
      onTap: () async {
        final name =
            await showVieNeuVoiceLibrary(context, selected: _selected);
        if (name != null) await _select(name);
      },
    );
  }
}
