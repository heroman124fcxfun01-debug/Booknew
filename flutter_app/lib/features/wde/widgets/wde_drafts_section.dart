import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../settings/widgets/reading_surface.dart';
import '../data/wde_draft_store.dart';
import '../screens/wde_browser_screen.dart';
import '../screens/wde_draft_view_screen.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';
import 'wde_save_form.dart';

/// Mục "Bản lưu tạm": mọi lượt quét chưa lưu, để quét tiếp, lưu, xem, xóa.
class WdeDraftsSection extends StatelessWidget {
  const WdeDraftsSection({super.key, required this.controller});

  final WdeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(
          [WdeDraftStore.shared, WdeOcrSession.shared, controller]),
      builder: (context, _) {
        final drafts = WdeDraftStore.shared.drafts;
        if (drafts.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('BẢN LƯU TẠM (${drafts.length})',
                style: const TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            for (final draft in drafts)
              _DraftCard(
                key: ValueKey(draft.id),
                controller: controller,
                draft: draft,
              ),
            const SizedBox(height: 6),
          ],
        );
      },
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({
    super.key,
    required this.controller,
    required this.draft,
  });

  final WdeController controller;
  final WdeDraft draft;

  String _subtitle(bool busy) {
    final time = DateTime.fromMillisecondsSinceEpoch(draft.updatedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    final left = draft.remaining.length;
    return [
      busy ? 'Đang quét' : null,
      draft.kind == WdeDraftKind.html ? 'HTML' : 'Trình duyệt',
      '${draft.count} chương',
      if (left > 0 && !draft.chain) 'còn $left',
      if (draft.bookId != null) 'nối vào sách cũ',
      '${two(time.day)}/${two(time.month)} ${two(time.hour)}:${two(time.minute)}',
    ].whereType<String>().join(' · ');
  }

  void _resume(BuildContext context) {
    if (draft.kind == WdeDraftKind.html) {
      controller.resumeDraft(draft);
      return;
    }
    final session = WdeOcrSession.shared;
    if (session.busy && session.draftId != draft.id) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đang quét truyện khác, tạm dừng trước đã')));
      return;
    }
    if (!session.busy) session.detach();
    Navigator.of(context).push(ReadingPageRoute<void>(
      builder: (_) => WdeBrowserScreen(
        controller: controller,
        initialUrl: draft.lastUrl.isEmpty ? draft.sourceUrl : draft.lastUrl,
        draftId: draft.id,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final busy = wdeDraftBusy(controller, draft.id);
    Widget action(String text, VoidCallback onTap) => Expanded(
          child: NeoSurfacePillButton(text: text, height: 34, onTap: onTap),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: neoRaised(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(draft.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text(_subtitle(busy), style: const TextStyle(fontSize: 11)),
            const SizedBox(height: 10),
            Row(
              children: [
                if (!busy) ...[
                  action('Quét tiếp', () => _resume(context)),
                  const SizedBox(width: 6),
                  action('Lưu',
                      () => showWdeSaveForm(context, controller, draft.id)),
                  const SizedBox(width: 6),
                ],
                action(
                  'Xem',
                  () => Navigator.of(context).push(ReadingPageRoute<void>(
                    builder: (_) => WdeDraftViewScreen(draft: draft),
                  )),
                ),
                if (!busy) ...[
                  const SizedBox(width: 6),
                  TwoTapDeletePillButton(
                    label: 'Xóa',
                    armedLabel: 'Chắc?',
                    onConfirmedDelete: () {
                      if (WdeOcrSession.shared.draftId == draft.id) {
                        WdeOcrSession.shared.detach();
                      }
                      WdeDraftStore.shared.delete(draft.id);
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
