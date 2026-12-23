part of 'reader_overlays.dart';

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
  // Quét ảnh trong EPUB rất nặng với truyện nghìn chương: chỉ làm khi mở tab ảnh.
  Future<List<BookImage>>? imagesFuture;
  Future<List<BookImage>> images() =>
      imagesFuture ??= loadBookImages(book, chapters);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Hơi trong suốt, chỉ lấy một chút màu nền phía sau.
    backgroundColor: context.neo.solidPaper.withValues(alpha: 0.92),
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
                      final lazy = chapters is ChapterTitles;
                      final title = lazy
                          ? (chapters as ChapterTitles).titleAt(i)
                          : chapters[i].title;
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
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                active ? FontWeight.w900 : FontWeight.w600,
                            color: active ? BooknewColors.coralRed : null,
                          ),
                        ),
                        subtitle: lazy
                            ? null
                            : Text(
                                '${chapters[i].paragraphs.length} đoạn văn',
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
                  tab == 3
                      ? _BookImageGrid(
                          images: images(),
                          controller: scrollCtrl,
                          onJump: (chapter) {
                            Navigator.of(ctx).pop();
                            onJumpTo(chapter, 0);
                          },
                        )
                      : const SizedBox.shrink(),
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
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Đang tải ảnh...', style: TextStyle(fontSize: 12.5)),
              ],
            ),
          );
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
