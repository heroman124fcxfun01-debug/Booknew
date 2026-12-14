import 'package:shared_preferences/shared_preferences.dart';
import '../../studio/services/vieneu_bridge.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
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
                          return ListTile(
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
                          );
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
  required List<LibraryChapterContent> chapters,
  required int currentChapterIndex,
  required List<ReaderBookmarkItem> bookmarks,
  required List<ReaderNoteItem> notes,
  required void Function(int chapterIndex, int paragraphIndex) onJumpTo,
  required ValueChanged<String> onDeleteBookmark,
  required ValueChanged<String> onDeleteNote,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => DefaultTabController(
      length: 3,
      child: DraggableScrollableSheet(
        initialChildSize: 0.76,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade400,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            TabBar(
              tabs: [
                Tab(text: 'Mục lục (${chapters.length})'),
                Tab(text: 'Dấu trang (${bookmarks.length})'),
                Tab(text: 'Ghi chú (${notes.length})'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  // Tab 1: TOC
                  ListView.separated(
                    controller: scrollCtrl,
                    itemCount: chapters.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final ch = chapters[i];
                      final active = i == currentChapterIndex;
                      return ListTile(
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
                      );
                    },
                  ),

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
                            return ListTile(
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
                            );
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
                            return ListTile(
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
                            );
                          },
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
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

          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.45,
            maxChildSize: 0.94,
            expand: false,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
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
                const SizedBox(height: 12),
                const Text(
                  'Giao diện & Trình bày sách (Aa)',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 14),

                // 1. 11 Paper Themes + Custom Photo
                const Text(
                  'MÀU GIẤY & ẢNH NỀN (11 CHỦ ĐỀ)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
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
                          decoration: BoxDecoration(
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

                const SizedBox(height: 14),
                const Text(
                  'PHÔNG CHỮ & ĐỘ ĐẬM',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ReaderFontOption.values.map((f) {
                    return ChoiceChip(
                      label: Text(f.label,
                          style: TextStyle(fontFamily: f.fontFamily)),
                      selected: local.font == f,
                      onSelected: (_) => emit(local.copyWith(font: f)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ReaderFontWeightOption.values.map((w) {
                    return ChoiceChip(
                      label: Text(w.label,
                          style: TextStyle(fontWeight: w.weight)),
                      selected: local.fontWeight == w,
                      onSelected: (_) => emit(local.copyWith(fontWeight: w)),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),
                const Text(
                  'KÍCH THƯỚC & CĂN LỀ',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
                _LabeledSlider(
                  label: 'Cỡ chữ (${local.fontSize.toStringAsFixed(1)} pt)',
                  value: local.fontSize,
                  min: 13,
                  max: 30,
                  onChanged: (v) => emit(local.copyWith(fontSize: v)),
                ),
                _LabeledSlider(
                  label: 'Giãn dòng (${local.lineHeight.toStringAsFixed(2)}×)',
                  value: local.lineHeight,
                  min: 1.2,
                  max: 2.25,
                  onChanged: (v) => emit(local.copyWith(lineHeight: v)),
                ),
                _LabeledSlider(
                  label: 'Khoảng cách đoạn (${local.paragraphSpacing.round()} px)',
                  value: local.paragraphSpacing,
                  min: 4,
                  max: 28,
                  onChanged: (v) => emit(local.copyWith(paragraphSpacing: v)),
                ),
                _LabeledSlider(
                  label: 'Lề ngang (${local.horizontalMargin.round()} px)',
                  value: local.horizontalMargin,
                  min: 10,
                  max: 44,
                  onChanged: (v) => emit(local.copyWith(horizontalMargin: v)),
                ),

                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Căn đều hai bên (Justify)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  value: local.justifyText,
                  onChanged: (v) => emit(local.copyWith(justifyText: v)),
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Thụt đầu dòng mỗi đoạn văn',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  value: local.firstLineIndent,
                  onChanged: (v) => emit(local.copyWith(firstLineIndent: v)),
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vân giấy tự nhiên (Paper Grain)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  value: local.paperGrainEnabled,
                  onChanged: (v) => emit(local.copyWith(paperGrainEnabled: v)),
                ),

                const Divider(height: 22),
                const Text(
                  'CHẾ ĐỘ ĐỌC & HIỆU ỨNG LẬT TRANG',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Lật trang ngang'),
                        selected: local.isPaginatedMode,
                        onSelected: (_) =>
                            emit(local.copyWith(isPaginatedMode: true)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Cuộn dọc liên tục'),
                        selected: !local.isPaginatedMode,
                        onSelected: (_) =>
                            emit(local.copyWith(isPaginatedMode: false)),
                      ),
                    ),
                  ],
                ),
                if (local.isPaginatedMode) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ReaderPageEffect.values.map((e) {
                      return ChoiceChip(
                        label: Text(e.label),
                        selected: local.pageEffect == e,
                        onSelected: (_) => emit(local.copyWith(pageEffect: e)),
                      );
                    }).toList(),
                  ),
                  _LabeledSlider(
                    label: 'Tốc độ lật trang (${local.pageTurnSpeedMs} ms)',
                    value: local.pageTurnSpeedMs.toDouble(),
                    min: 150,
                    max: 650,
                    onChanged: (v) =>
                        emit(local.copyWith(pageTurnSpeedMs: v.round())),
                  ),
                ],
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

          return AnimatedBuilder(
            animation: audioController,
            builder: (_, __) => DraggableScrollableSheet(
              initialChildSize: 0.82,
              minChildSize: 0.45,
              maxChildSize: 0.95,
              expand: false,
              builder: (_, scrollCtrl) => ListView(
                controller: scrollCtrl,
                padding: EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  MediaQuery.of(ctx).viewInsets.bottom + 24,
                ),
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
                  const SizedBox(height: 12),
                  const Text(
                    'Cài đặt Đọc sách (TTS) & Âm thanh',
                    style:
                        TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),

                  // 1. Engine & Voice Profile
                  const Text('BỘ MÁY GIỌNG ĐỌC',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: ReaderTtsEngine.values.map((e) {
                      return ChoiceChip(
                        label: Text(e.label),
                        selected: local.ttsEngine == e,
                        onSelected: (_) => emit(local.copyWith(ttsEngine: e)),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  if (local.ttsEngine == ReaderTtsEngine.vieNeuTurbo)
                    const _VieNeuVoicePicker()
                  else ...[
                    const Text('GIỌNG ĐỌC MẪU',
                        style:
                            TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: kReaderVoiceProfiles.map((v) {
                        return ChoiceChip(
                          label: Text(v, style: const TextStyle(fontSize: 11.5)),
                          selected: local.ttsVoiceProfile == v,
                          onSelected: (_) =>
                              emit(local.copyWith(ttsVoiceProfile: v)),
                        );
                      }).toList(),
                    ),
                  ],

                  const SizedBox(height: 10),
                  _LabeledSlider(
                    label:
                        'Tốc độ đọc (${(local.ttsSpeechRate * 2).toStringAsFixed(2)}×)',
                    value: local.ttsSpeechRate,
                    min: 0.25,
                    max: 0.95,
                    onChanged: (v) => emit(local.copyWith(ttsSpeechRate: v)),
                  ),
                  _LabeledSlider(
                    label: 'Cao độ giọng (${local.ttsPitch.toStringAsFixed(2)})',
                    value: local.ttsPitch,
                    min: 0.70,
                    max: 1.45,
                    onChanged: (v) => emit(local.copyWith(ttsPitch: v)),
                  ),
                  _LabeledSlider(
                    label: 'Nghỉ giữa đoạn (${local.ttsParagraphPauseMs} ms)',
                    value: local.ttsParagraphPauseMs.toDouble(),
                    min: 0,
                    max: 1200,
                    onChanged: (v) =>
                        emit(local.copyWith(ttsParagraphPauseMs: v.round())),
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tô sáng từng từ khi đang đọc',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    value: local.ttsHighlightWord,
                    onChanged: (v) => emit(local.copyWith(ttsHighlightWord: v)),
                  ),

                  const Divider(height: 20),
                  // 2. Sleep Timer
                  const Text('HẸN GIỜ TẮT NGỦ',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: const [0, 15, 30, 45, 60].map((m) {
                      return ChoiceChip(
                        label: Text(m == 0 ? 'Tắt' : '$m phút'),
                        selected: local.sleepTimerMinutes == m,
                        onSelected: (_) =>
                            emit(local.copyWith(sleepTimerMinutes: m)),
                      );
                    }).toList(),
                  ),

                  const Divider(height: 20),
                  // 3. Ambient Sound
                  const Text('ÂM THANH NỀN THƯ GIÃN',
                      style:
                          TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ReaderAmbientSound.values.map((s) {
                      return ChoiceChip(
                        label: Text(s.label,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: local.ambientSound == s,
                        onSelected: (_) =>
                            emit(local.copyWith(ambientSound: s)),
                      );
                    }).toList(),
                  ),
                  if (local.ambientSound != ReaderAmbientSound.none)
                    _LabeledSlider(
                      label:
                          'Âm lượng nền (${(local.ambientVolume * 100).round()}%)',
                      value: local.ambientVolume,
                      min: 0.05,
                      max: 0.90,
                      onChanged: (v) => emit(local.copyWith(ambientVolume: v)),
                    ),

                  const Divider(height: 20),
                  // 4. Story Character Scanner & Voice Casting
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'PHÂN VAI GIỌNG NHÂN VẬT',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            audioController.scanCharacters(chapters),
                        icon: const Icon(Icons.radar_rounded, size: 16),
                        label: const Text('Quét nhân vật',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (audioController.characters.isEmpty)
                    const Text(
                      'Bấm "Quét nhân vật" để tự động nhận diện người nói trong hội thoại và gán giọng riêng.',
                      style: TextStyle(fontSize: 11.5),
                    )
                  else
                    ...audioController.characters.map((ch) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${ch.name} (${ch.dialogueCount} thoại)',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w800)),
                          trailing: DropdownButton<String>(
                            value: kReaderVoiceProfiles.contains(ch.assignedVoice)
                                ? ch.assignedVoice
                                : kReaderVoiceProfiles.first,
                            underline: const SizedBox.shrink(),
                            items: kReaderVoiceProfiles
                                .map((v) => DropdownMenuItem(
                                      value: v,
                                      child: Text(v,
                                          style:
                                              const TextStyle(fontSize: 11.5)),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                audioController.assignVoiceToCharacter(
                                    ch.name, v);
                              }
                            },
                          ),
                        )),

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
                            border: OutlineInputBorder(),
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
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      ChoiceChip(
                        label: Text(isGlobalRule ? 'Toàn ứng dụng' : 'Chỉ sách này'),
                        selected: isGlobalRule,
                        onSelected: (v) => setS(() => isGlobalRule = v),
                      ),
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
                  ...audioController.pronunciationRules.map((r) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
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
                      )),
                ],
              ),
            ),
          );
        },
      );
    },
  );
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

/// Chọn giọng VieNeu ngay trong trình đọc (áp dụng từ lần bấm phát tiếp theo).
class _VieNeuVoicePicker extends StatefulWidget {
  const _VieNeuVoicePicker();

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
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: _voices
          .map((v) => ChoiceChip(
                label: Text(v.name, style: const TextStyle(fontSize: 11.5)),
                selected: _selected == v.name,
                onSelected: (_) => _select(v.name),
              ))
          .toList(),
    );
  }
}
