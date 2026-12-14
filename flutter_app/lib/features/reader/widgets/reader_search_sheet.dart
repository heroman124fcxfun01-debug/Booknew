part of 'reader_overlays.dart';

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
