import 'package:flutter/material.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import '../widgets/cleanbook_dialogs.dart';
import 'manual_editor_screen.dart';

enum _ReviewTab { all, spelling, suspicious, diffs }

/// Full Cleanbook Review Screen ported from `ReviewScreen.kt`:
/// - Top bar with Back, Title, Metadata quick pill
/// - Topmost "Làm lại mục lục" toggle pill
/// - Summary stats card + expandable protected proper nouns
/// - 4 filter tabs: Tất cả | Sửa chính tả | Cần kiểm tra (Lớp 2) | Đối chiếu
/// - Grouped spelling fixes with "Ghi nhớ lỗi"
/// - Suspicious sentences with inline edit & apply checked suggestions
/// - Diff comparison cards with per-item & select-all toggles
/// - Pinned bottom bar: "Lưu" & "Sửa tiếp" (launching Sepia ManualEditorScreen)
class CleanbookReviewScreen extends StatefulWidget {
  const CleanbookReviewScreen({
    super.key,
    required this.controller,
    required this.onOpenLibraryBook,
  });

  final CleanbookController controller;
  final void Function(String? libraryBookId) onOpenLibraryBook;

  @override
  State<CleanbookReviewScreen> createState() => _CleanbookReviewScreenState();
}

class _CleanbookReviewScreenState extends State<CleanbookReviewScreen> {
  _ReviewTab _activeTab = _ReviewTab.all;
  bool _expandProperNouns = false;

  void _openEditSuspiciousDialog(SuspiciousSentenceEntry entry) {
    final ctrl = TextEditingController(text: entry.originalSentence);
    showNeoFloatingDialog(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sửa câu nghi ngờ (${entry.flaggedToken})',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              maxLines: 4,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Cập nhật',
                    onTap: () {
                      widget.controller
                          .editSuspiciousSentence(entry, ctrl.text.trim());
                      Navigator.of(ctx).pop();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showContinueEditModeChoice() {
    showNeoFloatingDialog(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Mở trình biên tập Sepia',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'Chọn nguồn văn bản để mở vào trình đọc & chỉnh sửa thủ công:',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: ManualEditorMode.keepCleaned.label,
              onTap: () {
                Navigator.of(ctx).pop();
                _launchManualEditor(ManualEditorMode.keepCleaned);
              },
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: ManualEditorMode.startFromOriginal.label,
              onTap: () {
                Navigator.of(ctx).pop();
                _launchManualEditor(ManualEditorMode.startFromOriginal);
              },
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
          ],
        ),
      ),
    );
  }

  void _launchManualEditor(ManualEditorMode mode) {
    final c = widget.controller;
    final chapters = c.buildEffectiveChapters(mode: mode);
    final meta = c.snapshot.metadata ??
        CleanbookMetadata(
          title: c.snapshot.sourceFileName,
          author: 'Chưa rõ tác giả',
        );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ManualEditorScreen(
          cleanbookController: c,
          initialMetadata: meta,
          initialChapters: chapters,
          sourceType: c.snapshot.sourceType,
          sourceFilePath: c.snapshot.sourceFilePath,
          onSavedToLibrary: widget.onOpenLibraryBook,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final snap = c.snapshot;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;

        final acceptedDiffs = snap.diffs.where((d) => d.accepted).length;
        final allDiffsSelected =
            snap.diffs.isNotEmpty && acceptedDiffs == snap.diffs.length;

        final spelling = snap.groupedSpellingFixes;
        final selectedSpelling = spelling.where((f) => f.selected).length;
        final allSpellingSelected =
            spelling.isNotEmpty && selectedSpelling == spelling.length;

        final suspicious = snap.suspiciousSentences;
        final unresolvedSuspicious = suspicious.where((s) => !s.resolved).length;
        final checkedSuspicious = suspicious
            .where((s) =>
                !s.resolved && s.suggestionAccepted && s.suggestedSentence != null)
            .length;

        final meta = snap.metadata ??
            CleanbookMetadata(
              title: snap.sourceFileName,
              author: 'Chưa rõ tác giả',
            );

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  children: [
                    // Top Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                      child: Row(
                        children: [
                          NeoCircleIconButton(
                            onTap: () {
                              c.resetSnapshotToIdle();
                              Navigator.of(context).pop();
                            },
                            size: 36,
                            child: const Icon(Icons.arrow_back_ios_new_rounded,
                                size: 15),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Kiểm tra & Lưu',
                                  style: TextStyle(
                                      fontSize: 18, fontWeight: FontWeight.w900),
                                ),
                                Text(
                                  meta.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          NeoBlockButton(
                            text: 'Metadata',
                            icon: Icons.edit_rounded,
                            fill: BooknewColors.cobaltBlue,
                            height: 38,
                            onTap: () => showCleanbookMetadataDialog(
                              context: context,
                              initialMetadata: meta,
                              confirmButtonLabel: 'Cập nhật',
                              onConfirm: c.updateReviewMetadata,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Scrollable Review Body
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                        children: [
                          // 1. Regenerate TOC Toggle Card
                          NeoCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: SwitchListTile.adaptive(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Làm lại mục lục (EPUB TOC)',
                                style: TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w800),
                              ),
                              subtitle: Text(
                                snap.tocMissingWarning
                                    ? 'Sách thiếu mục lục chuẩn — khuyên bật'
                                    : 'Tự động dựng lại mục lục sạch theo từng chương',
                                style: TextStyle(
                                    fontSize: 11, color: cs.onSurfaceVariant),
                              ),
                              value: snap.regenerateToc,
                              onChanged: c.toggleRegenerateToc,
                            ),
                          ),
                          const SizedBox(height: 10),

                          // 2. Summary Stats + Expandable Protected Proper Nouns
                          NeoCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceAround,
                                  children: [
                                    _ReviewStat(
                                      label: 'Rác & Link',
                                      value: snap.stats.junkLinksRemoved,
                                      color: cs.tertiary,
                                    ),
                                    _ReviewStat(
                                      label: 'Trắng & Dấu',
                                      value: snap.stats.whitespaceFixes,
                                      color: cs.primary,
                                    ),
                                    _ReviewStat(
                                      label: 'Chính tả',
                                      value: snap.stats.spellingFixes,
                                      color: cs.secondary,
                                    ),
                                    _ReviewStat(
                                      label: 'Nối đoạn',
                                      value: snap.stats.mergedParagraphs,
                                      color: BooknewColors.cloudAccent,
                                    ),
                                  ],
                                ),
                                if (snap.bookContext != null &&
                                    snap.bookContext!.properNouns.isNotEmpty) ...[
                                  const Divider(height: 18),
                                  InkWell(
                                    onTap: () => setState(
                                        () => _expandProperNouns = !_expandProperNouns),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${snap.bookContext!.genre} · ${snap.bookContext!.properNouns.length} tên riêng được bảo vệ',
                                            style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: cs.onSurfaceVariant),
                                          ),
                                        ),
                                        Icon(
                                          _expandProperNouns
                                              ? Icons.expand_less_rounded
                                              : Icons.expand_more_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_expandProperNouns) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: snap.bookContext!.properNouns
                                          .map((n) => Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: neo.secondaryPaper,
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                ),
                                                child: Text(n,
                                                    style: const TextStyle(
                                                        fontSize: 11)),
                                              ))
                                          .toList(),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // 3. Filter Pills (Tất cả | Sửa chính tả | Cần kiểm tra | Đối chiếu)
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _ReviewFilterChip(
                                label: 'Tất cả',
                                selected: _activeTab == _ReviewTab.all,
                                onTap: () => setState(() => _activeTab = _ReviewTab.all),
                              ),
                              if (spelling.isNotEmpty)
                                _ReviewFilterChip(
                                  label: 'Sửa chính tả (${spelling.length})',
                                  selected: _activeTab == _ReviewTab.spelling,
                                  onTap: () =>
                                      setState(() => _activeTab = _ReviewTab.spelling),
                                ),
                              if (suspicious.isNotEmpty)
                                _ReviewFilterChip(
                                  label: 'Cần kiểm tra ($unresolvedSuspicious)',
                                  selected: _activeTab == _ReviewTab.suspicious,
                                  onTap: () => setState(
                                      () => _activeTab = _ReviewTab.suspicious),
                                ),
                              _ReviewFilterChip(
                                label: 'Đối chiếu (${snap.diffs.length})',
                                selected: _activeTab == _ReviewTab.diffs,
                                onTap: () =>
                                    setState(() => _activeTab = _ReviewTab.diffs),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 4. Grouped Spelling Mode Section
                          if (spelling.isNotEmpty &&
                              (_activeTab == _ReviewTab.all ||
                                  _activeTab == _ReviewTab.spelling)) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'SỬA CHÍNH TẢ GOM NHÓM ($selectedSpelling/${spelling.length})',
                                    style: const TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      c.setAllGroupedSpelling(!allSpellingSelected),
                                  child: Text(
                                    allSpellingSelected ? 'Bỏ chọn' : 'Chọn hết',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                                TextButton(
                                  onPressed: c.memorizeSelectedSpellingFixes,
                                  child: const Text(
                                    'Ghi nhớ lỗi',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                            ...spelling.map((fix) => Padding(
                                  key: ValueKey(fix.id),
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _SpellingCard(
                                    wrong: fix.wrongWord,
                                    right: fix.correctWord,
                                    count: fix.occurrenceCount,
                                    detail:
                                        '${fix.sourceLabel} · ${fix.sampleContext}',
                                    selected: fix.selected,
                                    onToggle: () =>
                                        c.toggleGroupedSpelling(fix.id),
                                  ),
                                )),
                            const SizedBox(height: 8),
                          ],

                          // 5. Layer 2 Suspicious Sentences Section
                          if (suspicious.isNotEmpty &&
                              (_activeTab == _ReviewTab.all ||
                                  _activeTab == _ReviewTab.suspicious)) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'CÂU CẦN KIỂM TRA LỚP 2 ($unresolvedSuspicious)',
                                    style: const TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                if (checkedSuspicious > 0)
                                  TextButton(
                                    onPressed: c.applyCheckedSuspiciousSuggestions,
                                    child: Text(
                                      'Áp dụng ($checkedSuspicious)',
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                              ],
                            ),
                            ...suspicious.map((entry) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: NeoCard(
                                    backgroundColor: entry.resolved
                                        ? BooknewColors.emeraldGreenSoft
                                        : neo.paperSurface,
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: BooknewColors.amberGoldSoft,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                entry.flaggedToken,
                                                style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w900,
                                                    color: BooknewColors.neoInkLight),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                '${entry.chapterTitle} · ${entry.reason}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 10.5,
                                                    color: cs.onSurfaceVariant),
                                              ),
                                            ),
                                            IconButton(
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.edit_rounded,
                                                  size: 16),
                                              onPressed: () =>
                                                  _openEditSuspiciousDialog(entry),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(entry.originalSentence,
                                            style: const TextStyle(fontSize: 12)),
                                        if (entry.suggestedSentence != null &&
                                            !entry.resolved)
                                          CheckboxListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            value: entry.suggestionAccepted,
                                            onChanged: (_) => c
                                                .toggleSuspiciousSuggestion(
                                                    entry.id),
                                            title: Text(
                                              'Đề xuất: ${entry.suggestedSentence}',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: cs.primary),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                )),
                            const SizedBox(height: 8),
                          ],

                          // 6. Diff Comparison Cards
                          if (_activeTab == _ReviewTab.all ||
                              _activeTab == _ReviewTab.diffs) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'ĐỐI CHIẾU TỪNG ĐOẠN ($acceptedDiffs/${snap.diffs.length})',
                                    style: const TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                if (snap.diffs.isNotEmpty)
                                  TextButton(
                                    onPressed: () =>
                                        c.setAllDiffs(!allDiffsSelected),
                                    child: Text(
                                      allDiffsSelected
                                          ? 'Bỏ chọn tất cả'
                                          : 'Chọn tất cả',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                              ],
                            ),
                            if (snap.diffs.isEmpty)
                              NeoCard(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  children: [
                                    const Icon(Icons.check_circle_rounded,
                                        size: 30,
                                        color: BooknewColors.emeraldGreen),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Văn bản đã rất sạch!',
                                      style: TextStyle(
                                          fontSize: 14, fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Bạn có thể lưu ngay hoặc bấm "Sửa tiếp" để mở trình biên tập Sepia.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ...snap.diffs.take(120).map((diff) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: NeoCard(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${diff.chapterTitle} · Đoạn #${diff.paragraphIndex + 1}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: cs.onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                              Switch.adaptive(
                                                value: diff.accepted,
                                                onChanged: (_) =>
                                                    c.toggleDiff(diff.id),
                                              ),
                                            ],
                                          ),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: BooknewColors.coralRedSoft,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              diff.originalText,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: BooknewColors.coralRed,
                                                decoration:
                                                    TextDecoration.lineThrough,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color:
                                                  BooknewColors.emeraldGreenSoft,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              diff.cleanedText.isEmpty
                                                  ? '(Đã xóa dòng rác / nối vào đoạn trước)'
                                                  : diff.cleanedText,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    BooknewColors.neoInkLight,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )),
                          ],
                        ],
                      ),
                    ),

                    // Pinned Bottom Bar: "Lưu" | "Sửa tiếp"
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      decoration: BoxDecoration(
                        color: neo.paperSurface,
                        border: Border(
                          top: BorderSide(color: cs.outlineVariant, width: 1),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: NeoBlockButton(
                              text: c.isSaving ? 'Đang lưu…' : 'Lưu',
                              enabled: !c.isSaving,
                              fill: BooknewColors.cobaltBlue,
                              icon: Icons.save_rounded,
                              onTap: () => showCleanbookSaveModeDialog(
                                context: context,
                                onSelectMode: (mode) async {
                                  final chapters = c.buildEffectiveChapters();
                                  final entry = await c.saveChaptersOutput(
                                    chapters: chapters,
                                    metadata: meta,
                                    mode: mode,
                                    sourceType: snap.sourceType,
                                  );
                                  if (entry != null &&
                                      mode == CleanbookSaveMode.importToLibrary &&
                                      context.mounted) {
                                    Navigator.of(context).pop();
                                    widget.onOpenLibraryBook(entry.libraryBookId);
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: NeoBlockButton(
                              text: 'Sửa tiếp',
                              icon: Icons.edit_note_rounded,
                              onTap: _showContinueEditModeChoice,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReviewStat extends StatelessWidget {
  const _ReviewStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w900, color: color),
        ),
        Text(
          label,
          style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ReviewFilterChip extends StatelessWidget {
  const _ReviewFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return NeoBrutalistPressBox(
      onTap: onTap,
      isPill: true,
      height: 32,
      shadowOffset: 2,
      containerColor: selected ? BooknewColors.amberGold : neo.paperSurface,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: selected
              ? BooknewColors.neoInkLight
              : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _SpellingCard extends StatefulWidget {
  const _SpellingCard({
    required this.wrong,
    required this.right,
    required this.count,
    required this.detail,
    required this.selected,
    required this.onToggle,
  });

  final String wrong;
  final String right;
  final int count;
  final String detail;
  final bool selected;
  final VoidCallback onToggle;

  @override
  State<_SpellingCard> createState() => _SpellingCardState();
}

class _SpellingCardState extends State<_SpellingCard> {
  bool _open = false;

  Widget _chip(String text, Color fill, Color ink) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: neoRaised(context, color: fill, radius: 99),
        child: Text(text, style: TextStyle(fontSize: 12.5, color: ink)),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: neoRaised(context, radius: 18),
      child: Row(
        children: [
          NeoDropletButton(
            icon: _open
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            size: 34,
            iconColor: BooknewColors.amberGold,
            onTap: () => setState(() => _open = !_open),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _chip(widget.wrong, BooknewColors.coralRedSoft,
                          BooknewColors.coralRed),
                      _chip('${widget.count} lần', context.neo.secondaryPaper,
                          Theme.of(context).colorScheme.onSurfaceVariant),
                      Text('→ ${widget.right}',
                          style: const TextStyle(
                              fontSize: 14,
                              color: BooknewColors.cobaltBlue)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    widget.detail,
                    maxLines: _open ? 8 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          Checkbox(
            value: widget.selected,
            shape: const CircleBorder(),
            activeColor: BooknewColors.coralRed,
            onChanged: (_) => widget.onToggle(),
          ),
        ],
      ),
    );
  }
}
