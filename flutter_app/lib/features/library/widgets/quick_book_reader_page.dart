part of 'library_dialogs.dart';

/// 6. Quick Preview Reader Screen so tapping any book in the Library opens
/// the chapter content immediately and persists reading progress.
class QuickBookReaderPage extends StatefulWidget {
  const QuickBookReaderPage({
    super.key,
    required this.book,
    required this.controller,
  });

  final LibraryBook book;
  final LibraryController controller;

  @override
  State<QuickBookReaderPage> createState() => _QuickBookReaderPageState();
}

class _QuickBookReaderPageState extends State<QuickBookReaderPage> {
  List<LibraryChapterContent> _chapters = [];
  int _chapterIndex = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _chapterIndex = widget.book.lastChapterIndex;
    _load();
  }

  Future<void> _load() async {
    final loaded = await widget.controller.loadBookChapters(widget.book.id);
    if (!mounted) return;
    setState(() {
      _chapters = loaded;
      _chapterIndex = _chapterIndex.clamp(0, loaded.isEmpty ? 0 : loaded.length - 1);
      _loading = false;
    });
    widget.controller.markBookOpened(
      widget.book.id,
      chapterIndex: _chapterIndex,
    );
  }

  void _goToChapter(int idx) {
    if (idx < 0 || idx >= _chapters.length) return;
    setState(() => _chapterIndex = idx);
    final isLast = idx == _chapters.length - 1;
    widget.controller.markBookOpened(
      widget.book.id,
      chapterIndex: idx,
      status: isLast ? BookReadingStatus.completed : BookReadingStatus.reading,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final rp = widget.controller.readerPrefs;
        final paper = rp.paperTheme;
        final chapter = _chapters.isNotEmpty ? _chapters[_chapterIndex] : null;

        return Scaffold(
          backgroundColor: paper.backgroundColor,
          appBar: AppBar(
            backgroundColor: paper.backgroundColor,
            foregroundColor: paper.textColor,
            elevation: 0,
            title: Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => showReaderGeneralSettingsSheet(
                  context: context,
                  controller: widget.controller,
                ),
              ),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : chapter == null
                  ? Center(
                      child: Text(
                        'Chưa có nội dung chương',
                        style: TextStyle(color: paper.textColor),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: rp.pageMargin,
                        vertical: 14,
                      ),
                      children: [
                        Text(
                          chapter.title,
                          style: TextStyle(
                            fontSize: rp.fontSize + 3,
                            fontWeight: FontWeight.w900,
                            color: paper.textColor,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...chapter.paragraphs.map(
                          (p) => Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(
                              p,
                              textAlign:
                                  rp.justifyText ? TextAlign.justify : TextAlign.left,
                              style: TextStyle(
                                fontSize: rp.fontSize,
                                height: rp.lineHeight,
                                color: paper.textColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _chapterIndex > 0
                                  ? () => _goToChapter(_chapterIndex - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                              label: const Text('Chương trước'),
                            ),
                            Text(
                              '${_chapterIndex + 1}/${_chapters.length}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: paper.textColor,
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _chapterIndex < _chapters.length - 1
                                  ? () => _goToChapter(_chapterIndex + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
                              label: const Text('Chương sau'),
                            ),
                          ],
                        ),
                      ],
                    ),
        );
      },
    );
  }
}
