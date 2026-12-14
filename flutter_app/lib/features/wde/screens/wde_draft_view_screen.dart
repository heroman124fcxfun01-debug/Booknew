import 'package:flutter/material.dart';

import '../data/wde_draft_store.dart';
import '../models/wde_models.dart';

/// Xem lại các chương trong một bản lưu tạm trước khi lưu.
class WdeDraftViewScreen extends StatefulWidget {
  const WdeDraftViewScreen({super.key, required this.draft});

  final WdeDraft draft;

  @override
  State<WdeDraftViewScreen> createState() => _WdeDraftViewScreenState();
}

class _WdeDraftViewScreenState extends State<WdeDraftViewScreen> {
  late final Future<List<WdeScrapedChapter>> _chapters =
      WdeDraftStore.shared.chapters(widget.draft.id);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.draft.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16)),
      ),
      body: FutureBuilder<List<WdeScrapedChapter>>(
        future: _chapters,
        builder: (context, snapshot) {
          final chapters = snapshot.data;
          if (chapters == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (chapters.isEmpty) {
            return const Center(child: Text('Bản tạm này chưa có chương nào.'));
          }
          return Scrollbar(
            interactive: true,
            thickness: 7,
            child: ListView.separated(
              itemCount: chapters.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => ListTile(
                title: Text(chapters[i].title,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  chapters[i].paragraphs.isEmpty
                      ? ''
                      : chapters[i].paragraphs.first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => _ChapterText(chapter: chapters[i]),
                )),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ChapterText extends StatelessWidget {
  const _ChapterText({required this.chapter});

  final WdeScrapedChapter chapter;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(chapter.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16)),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        itemCount: chapter.paragraphs.length,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(chapter.paragraphs[i],
              style: const TextStyle(fontSize: 15, height: 1.5)),
        ),
      ),
    );
  }
}
