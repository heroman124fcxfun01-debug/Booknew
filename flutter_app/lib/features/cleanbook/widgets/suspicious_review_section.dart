import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';

/// Mục "Câu cần kiểm tra" (Lớp 2): gom theo từ nghi lỗi, chạm để xổ xuống,
/// tích đề xuất rồi áp dụng — theo `SuspiciousSentencesReviewSection.kt`.
class SuspiciousReviewSection extends StatefulWidget {
  const SuspiciousReviewSection({
    super.key,
    required this.controller,
    required this.entries,
    required this.onEdit,
  });

  final CleanbookController controller;
  final List<SuspiciousSentenceEntry> entries;
  final void Function(SuspiciousSentenceEntry entry) onEdit;

  @override
  State<SuspiciousReviewSection> createState() =>
      _SuspiciousReviewSectionState();
}

class _SuspiciousReviewSectionState extends State<SuspiciousReviewSection> {
  final Set<String> _open = {};

  static bool _canTick(SuspiciousSentenceEntry e) =>
      !e.resolved && e.suggestedSentence != null;

  void _tick(Iterable<SuspiciousSentenceEntry> list, bool value) {
    for (final e in list.toList()) {
      if (_canTick(e) && e.suggestionAccepted != value) {
        widget.controller.toggleSuspiciousSuggestion(e.id);
      }
    }
  }

  Widget _box(bool value, VoidCallback onTap) => NeoCircleIconButton(
        size: 30,
        onTap: onTap,
        highlighted: value,
        child: Icon(Icons.check_rounded,
            size: 16, color: value ? Colors.black87 : Colors.transparent),
      );

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 11, color: cs.onSurfaceVariant);
    final groups = <String, List<SuspiciousSentenceEntry>>{};
    for (final e in entries) {
      (groups[e.flaggedToken.toLowerCase()] ??= []).add(e);
    }
    final sorted = groups.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final unresolved = entries.where((e) => !e.resolved).length;
    final tickable = entries.where(_canTick).toList();
    final ticked = tickable.where((e) => e.suggestionAccepted).length;
    final allTicked = tickable.isNotEmpty && ticked == tickable.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('CÂU CẦN KIỂM TRA ($unresolved/${entries.length})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(
          entries.isEmpty
              ? 'Đã quét xong: không phát hiện câu nào nghi lỗi.'
              : 'Gom thành ${groups.length} nhóm từ nghi lỗi • chạm thẻ để xổ xuống',
          style: muted,
        ),
        if (tickable.isNotEmpty) ...[
          const SizedBox(height: 8),
          NeoBlockButton(
            text: allTicked ? 'Bỏ tích đề xuất' : 'Tích tất cả đề xuất',
            height: 38,
            onTap: () => _tick(tickable, !allTicked),
          ),
        ],
        if (ticked > 0) ...[
          const SizedBox(height: 8),
          NeoBlockButton(
            text: 'Áp dụng $ticked đề xuất đã tích vào sách',
            fill: BooknewColors.cobaltBlue,
            height: 42,
            onTap: widget.controller.applyCheckedSuspiciousSuggestions,
          ),
        ],
        const SizedBox(height: 8),
        for (final g in sorted.take(80)) _groupCard(g.key, g.value, muted),
      ],
    );
  }

  Widget _groupCard(
      String key, List<SuspiciousSentenceEntry> list, TextStyle muted) {
    final open = _open.contains(key);
    final tickable = list.where(_canTick).toList();
    final allTicked =
        tickable.isNotEmpty && tickable.every((e) => e.suggestionAccepted);
    final left = list.where((e) => !e.resolved).length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: NeoCard(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(
                  () => open ? _open.remove(key) : _open.add(key)),
              child: Row(
                children: [
                  Icon(
                      open
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('"${list.first.flaggedToken}" • ${list.length} lần',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w900)),
                        Text(
                          left == 0
                              ? 'Đã xử lý toàn bộ'
                              : tickable.isEmpty
                                  ? '$left câu cần xem thủ công'
                                  : '${tickable.length} đề xuất tự động',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  if (tickable.isNotEmpty)
                    _box(allTicked, () => _tick(tickable, !allTicked)),
                ],
              ),
            ),
            if (open)
              for (final e in list.take(60)) _row(e, muted),
          ],
        ),
      ),
    );
  }

  Widget _row(SuspiciousSentenceEntry e, TextStyle muted) => Container(
        margin: const EdgeInsets.only(top: 9),
        padding: const EdgeInsets.all(9),
        decoration: neoRaised(context,
            radius: 12,
            color: e.resolved && !context.neo.isDark
                ? BooknewColors.emeraldGreenSoft
                : context.neo.paperSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(e.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted),
                ),
                if (!e.resolved)
                  NeoCircleIconButton(
                    size: 30,
                    onTap: () => widget.onEdit(e),
                    child: const Icon(Icons.edit_rounded, size: 14),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(e.originalSentence, style: const TextStyle(fontSize: 12)),
            if (_canTick(e)) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _box(
                      e.suggestionAccepted,
                      () => widget.controller
                          .toggleSuspiciousSuggestion(e.id)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('→ ${e.suggestedSentence}',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
}
