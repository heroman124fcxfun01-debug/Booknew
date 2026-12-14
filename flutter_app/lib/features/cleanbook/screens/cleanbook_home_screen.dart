import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import '../widgets/cleanbook_dialogs.dart';
import 'cleanbook_processing_screen.dart';
import 'manual_editor_screen.dart';

/// Full Cleanbook Home Screen ported from `MainScreen.kt`:
/// - Header: BOOK TIFLO brand, Info (!), Dark Mode toggle, Cleanbook Settings
/// - NeoFolderCard: Single file clean (EPUB/PDF/TXT/MOBI/AZW3/FB2) + Batch auto-clean
/// - 6 Live 3D Feature Toggles wired directly to `CleanbookController.options`
/// - Quick "Thư viện sách" shortcut card
/// - "Tất cả các file" history section with search, 2-tap Clear All, and per-file actions
/// - Reactive pre-import Metadata Dialog & Batch Auto-Clean progress/save overlay
class CleanbookHomeScreen extends StatefulWidget {
  const CleanbookHomeScreen({
    super.key,
    required this.controller,
    required this.isDarkMode,
    required this.onToggleDarkMode,
    required this.onOpenLibraryTab,
    required this.onOpenLibraryBook,
  });

  final CleanbookController controller;
  final bool isDarkMode;
  final VoidCallback onToggleDarkMode;
  final VoidCallback onOpenLibraryTab;
  final void Function(String? libraryBookId) onOpenLibraryBook;

  @override
  State<CleanbookHomeScreen> createState() => _CleanbookHomeScreenState();
}

class _CleanbookHomeScreenState extends State<CleanbookHomeScreen> {
  final TextEditingController _historySearchCtrl = TextEditingController();
  String _historyQuery = '';
  bool _pendingDialogVisible = false;
  bool _confirmClearAllArmed = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _historySearchCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final c = widget.controller;

    // Show toast snackbar if statusMessage arrived
    final msg = c.statusMessage;
    if (msg != null) {
      c.clearStatusMessage();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }

    // Pop pre-import metadata dialog automatically when a file is inspected
    final pending = c.pendingImport;
    if (pending != null && !_pendingDialogVisible) {
      _pendingDialogVisible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final confirmedMeta = await showCleanbookMetadataDialog(
          context: context,
          initialMetadata: pending.metadata,
          confirmButtonLabel: 'Bắt đầu làm sạch',
          onConfirm: (_) {},
        );
        _pendingDialogVisible = false;
        if (!mounted) return;
        if (confirmedMeta == null) {
          c.dismissPendingImport();
        } else {
          // Start pipeline & push ProcessingScreen immediately
          c.confirmAndStartSingleClean(confirmedMeta);
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CleanbookProcessingScreen(
                controller: c,
                onOpenLibraryBook: widget.onOpenLibraryBook,
              ),
            ),
          );
        }
      });
    }
  }

  void _showAboutDialog() {
    showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'BOOK TIFLO · Cleanbook Offline',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Công cụ làm sạch sách điện tử EPUB / PDF / TXT / MOBI / AZW3 hoàn toàn ngoại tuyến.\n\n'
              '• Gỡ link rác, quảng cáo, watermark & chú thích chân trang\n'
              '• Sửa lỗi dấu câu, dính chữ tiếng Việt & nối đoạn bị ngắt\n'
              '• Bảo vệ tên riêng nhân vật & rà soát câu nghi ngờ Lớp 2\n'
              '• Biên tập thủ công Sepia & đóng gói EPUB sạch vào Thư viện',
              style: TextStyle(fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Đóng',
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openHistoryItemActions(CleanedFileHistory item) async {
    final c = widget.controller;
    await showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.fileName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              '${item.sourceType} · ${item.chapterCount} chương · ${item.totalFixes} điểm xử lý',
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            NeoPrimaryButton(
              text: 'Sửa tiếp (Trình biên tập Sepia)',
              leadingIcon:
                  const Icon(Icons.edit_note_rounded, size: 17, color: Colors.white),
              onTap: () async {
                Navigator.of(ctx).pop();
                final draft = await c.loadHistoryDraft(item);
                if (!mounted) return;
                if (draft == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Không tìm thấy dữ liệu bản nháp để sửa tiếp'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ManualEditorScreen(
                      cleanbookController: c,
                      initialMetadata: draft.metadata,
                      initialChapters: draft.chapters,
                      sourceType: item.sourceType,
                      sourceFilePath: item.sourceFilePath,
                      libraryBookId: item.libraryBookId,
                      onSavedToLibrary: widget.onOpenLibraryBook,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: item.libraryBookId != null
                  ? 'Mở đọc trong Thư viện sách'
                  : 'Nhập vào Thư viện & Mở đọc',
              leadingIcon: const Icon(Icons.auto_stories_rounded, size: 16),
              onTap: () async {
                Navigator.of(ctx).pop();
                if (item.libraryBookId != null) {
                  widget.onOpenLibraryBook(item.libraryBookId);
                  return;
                }
                final draft = await c.loadHistoryDraft(item);
                if (draft == null) return;
                final saved = await c.saveChaptersOutput(
                  chapters: draft.chapters,
                  metadata: draft.metadata,
                  mode: CleanbookSaveMode.importToLibrary,
                  sourceFilePath: item.sourceFilePath,
                  sourceType: item.sourceType,
                );
                if (saved != null && mounted) {
                  widget.onOpenLibraryBook(saved.libraryBookId);
                }
              },
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Ghi nhớ lỗi từ file này',
              leadingIcon: const Icon(Icons.psychology_rounded, size: 16),
              onTap: () async {
                Navigator.of(ctx).pop();
                await c.learnErrorsFromHistory(item);
              },
            ),
            if (item.sourceFilePath.isNotEmpty) ...[
              const SizedBox(height: 8),
              NeoSurfacePillButton(
                text: 'Quét lại file gốc',
                leadingIcon: const Icon(Icons.refresh_rounded, size: 16),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await c.inspectFileForClean(
                      item.sourceFilePath, item.fileName);
                },
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await c.deleteHistoryItem(item.id);
              },
              icon: const Icon(Icons.delete_outline_rounded,
                  size: 16, color: BookTifloColors.coralRed),
              label: const Text(
                'Xóa khỏi danh sách',
                style: TextStyle(
                    color: BookTifloColors.coralRed,
                    fontWeight: FontWeight.w800),
              ),
            ),
          ],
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
        final opt = c.options;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;
        final batch = c.batchState;

        final filteredFiles = c.recentFiles.where((f) {
          if (_historyQuery.trim().isEmpty) return true;
          return f.fileName
              .toLowerCase()
              .contains(_historyQuery.trim().toLowerCase());
        }).toList();

        return Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: CustomScrollView(
                    slivers: [
                      // 1. Header
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'BOOK TIFLO',
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    Text(
                                      'Cleanbook · Làm sạch sách ngoại tuyến',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              NeoCircleIconButton(
                                onTap: _showAboutDialog,
                                child: const Icon(Icons.priority_high_rounded,
                                    size: 17),
                              ),
                              const SizedBox(width: 8),
                              NeoCircleIconButton(
                                onTap: widget.onToggleDarkMode,
                                child: Icon(
                                  widget.isDarkMode
                                      ? Icons.light_mode_rounded
                                      : Icons.dark_mode_rounded,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 8),
                              NeoCircleIconButton(
                                onTap: () => showCleanbookSettingsDialog(
                                  context: context,
                                  controller: c,
                                ),
                                child: const Icon(Icons.settings_rounded,
                                    size: 18),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Error Banner if any
                      if (c.errorBanner != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: NeoCard(
                              backgroundColor: BookTifloColors.coralRedSoft,
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                      color: BookTifloColors.coralRed,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      c.errorBanner!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: BookTifloColors.coralRed,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded,
                                        size: 16),
                                    onPressed: c.clearErrorBanner,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // 2. Hero NeoFolderCard (Single File + Batch Auto-Clean)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                          child: NeoFolderCard(
                            tabWidth: 96,
                            tabHeight: 12,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Chọn sách cần làm sạch',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Hỗ trợ EPUB, PDF, TXT, MOBI, AZW3, FB2 — 100% xử lý cục bộ trên máy.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                NeoPrimaryButton(
                                  text: c.isLoadingMetadata
                                      ? 'Đang đọc metadata…'
                                      : '+ Chọn file EPUB / PDF',
                                  enabled: !c.isLoadingMetadata,
                                  height: 46,
                                  leadingIcon: const Icon(
                                    Icons.upload_file_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                  onTap: c.pickSingleFileForClean,
                                ),
                                const SizedBox(height: 9),
                                NeoSurfacePillButton(
                                  text: 'Quét hàng loạt sách tự động (Nhiều file)',
                                  height: 42,
                                  leadingIcon: Icon(
                                    Icons.auto_fix_high_rounded,
                                    size: 17,
                                    color: cs.primary,
                                  ),
                                  onTap: c.startBatchAutoClean,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 3. 6 Live 3D Feature Toggles
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: NeoCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'TÙY CHỌN LÀM SẠCH 5 BƯỚC',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${c.errorMemoryRules.length} lỗi đã học',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _CleanToggleRow(
                                  title: 'Xóa rác, link web & quảng cáo',
                                  subtitle:
                                      'Gỡ tên miền truyện, watermark, tiêu đề đầu/chân trang',
                                  value: opt.cleanJunkLinks,
                                  onChanged: (v) => c.updateOptions(
                                      opt.copyWith(cleanJunkLinks: v)),
                                ),
                                _CleanToggleRow(
                                  title: 'Xóa chú thích & số trang thừa',
                                  subtitle: 'Gỡ [1], (1), footnote lạc dòng',
                                  value: opt.removeFootnotes,
                                  onChanged: (v) => c.updateOptions(
                                      opt.copyWith(removeFootnotes: v)),
                                ),
                                _CleanToggleRow(
                                  title: 'Chuẩn hóa dấu câu & dính chữ',
                                  subtitle:
                                      'Sửa khoảng trắng trước/sau dấu câu & tách dính từ',
                                  value: opt.fixWhitespaceAndPunctuation,
                                  onChanged: (v) => c.updateOptions(opt.copyWith(
                                      fixWhitespaceAndPunctuation: v)),
                                ),
                                _CleanToggleRow(
                                  title: 'Ghép nối đoạn văn bị ngắt dòng',
                                  subtitle:
                                      'Nối liền câu vỡ dòng khi chuyển từ PDF/OCR',
                                  value: opt.mergeBrokenParagraphs,
                                  onChanged: (v) => c.updateOptions(
                                      opt.copyWith(mergeBrokenParagraphs: v)),
                                ),
                                _CleanToggleRow(
                                  title: 'Chuẩn hóa hội thoại (— / “ ”)',
                                  subtitle: 'Đưa lời thoại về dấu gạch ngang chuẩn',
                                  value: opt.normalizeDialogue,
                                  onChanged: (v) => c.updateOptions(
                                      opt.copyWith(normalizeDialogue: v)),
                                ),
                                _CleanToggleRow(
                                  title: 'Rà soát chính tả & câu Lớp 2',
                                  subtitle:
                                      'Tự sửa lỗi OCR tiếng Việt, bảo vệ tên riêng nhân vật',
                                  value: opt.proofreadVietnamese,
                                  showDivider: false,
                                  onChanged: (v) => c.updateOptions(
                                      opt.copyWith(proofreadVietnamese: v)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 4. Library Shortcut Card
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          child: GestureDetector(
                            onTap: widget.onOpenLibraryTab,
                            child: NeoCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: BookTifloColors.amberGoldSoft,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: neo.inkBorder, width: 1.4),
                                    ),
                                    child: const Icon(
                                      Icons.local_library_rounded,
                                      size: 20,
                                      color: BookTifloColors.neoInkLight,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Thư viện sách của bạn',
                                          style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w900),
                                        ),
                                        Text(
                                          '${c.libraryController.books.length} cuốn sách sẵn sàng đọc & nghe TTS',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: cs.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_forward_ios_rounded,
                                      size: 14),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // 5. History Section Header + Search + Clear All
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'TẤT CẢ CÁC FILE (${c.recentFiles.length})',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  if (c.recentFiles.isNotEmpty)
                                    TextButton(
                                      onPressed: () {
                                        if (!_confirmClearAllArmed) {
                                          setState(() =>
                                              _confirmClearAllArmed = true);
                                          Future<void>.delayed(
                                            const Duration(seconds: 3),
                                            () {
                                              if (mounted) {
                                                setState(() =>
                                                    _confirmClearAllArmed =
                                                        false);
                                              }
                                            },
                                          );
                                        } else {
                                          setState(() =>
                                              _confirmClearAllArmed = false);
                                          c.clearAllHistory();
                                        }
                                      },
                                      child: Text(
                                        _confirmClearAllArmed
                                            ? 'Chạm lại để xóa hết!'
                                            : 'Xóa tất cả',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: _confirmClearAllArmed
                                              ? BookTifloColors.coralRed
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (c.recentFiles.length > 2)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: TextField(
                                    controller: _historySearchCtrl,
                                    onChanged: (v) =>
                                        setState(() => _historyQuery = v),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      prefixIcon: const Icon(
                                          Icons.search_rounded,
                                          size: 18),
                                      hintText: 'Tìm file đã xử lý…',
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),

                      // 6. History List or Empty Card
                      if (filteredFiles.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                            child: NeoCard(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                children: [
                                  Icon(Icons.cleaning_services_rounded,
                                      size: 32, color: cs.onSurfaceVariant),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Chưa có file nào được xử lý',
                                    style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Chọn một file EPUB/PDF/TXT ở phía trên để bắt đầu làm sạch ngoại tuyến.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
                          sliver: SliverList.separated(
                            itemCount: filteredFiles.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = filteredFiles[idx];
                              final isDraft =
                                  item.status == FileRecordStatus.draft;
                              return GestureDetector(
                                onTap: () => _openHistoryItemActions(item),
                                child: NeoCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: isDraft
                                              ? BookTifloColors.amberGoldSoft
                                              : BookTifloColors.emeraldGreenSoft,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                              color: neo.inkBorder, width: 1.3),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          item.sourceType,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: BookTifloColors.neoInkLight,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.fileName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${isDraft ? "Bản nháp" : "Đã làm sạch"} · ${item.chapterCount} chương · ${item.totalFixes} điểm sửa',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.more_horiz_rounded,
                                          size: 20),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 7. Batch Auto-Clean Modal Overlay
            if (batch.phase != BatchCleanPhase.idle)
              _BatchAutoCleanOverlay(
                state: batch,
                onCancel: c.cancelBatchClean,
                onSaveToLibrary: () => c.commitBatchSave(importToLibrary: true),
                onSaveEpubOnly: () => c.commitBatchSave(importToLibrary: false),
                onDismiss: c.dismissBatchState,
              ),
          ],
        );
      },
    );
  }
}

class _CleanToggleRow extends StatelessWidget {
  const _CleanToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.showDivider = true,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800)),
                    Text(
                      subtitle,
                      style: TextStyle(
                          fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(value: value, onChanged: onChanged),
            ],
          ),
        ),
        if (showDivider) const Divider(height: 8),
      ],
    );
  }
}

class _BatchAutoCleanOverlay extends StatelessWidget {
  const _BatchAutoCleanOverlay({
    required this.state,
    required this.onCancel,
    required this.onSaveToLibrary,
    required this.onSaveEpubOnly,
    required this.onDismiss,
  });

  final BatchCleanUiState state;
  final VoidCallback onCancel;
  final VoidCallback onSaveToLibrary;
  final VoidCallback onSaveEpubOnly;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: NeoCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      state.phase == BatchCleanPhase.running
                          ? 'Đang quét hàng loạt (${state.currentIndex + 1}/${state.totalCount})'
                          : state.phase == BatchCleanPhase.readyToSave
                              ? 'Hoàn tất quét hàng loạt!'
                              : 'Kết quả quét hàng loạt',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    if (state.phase == BatchCleanPhase.running) ...[
                      Text(
                        state.currentBookName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.statusDetail,
                        style: TextStyle(
                            fontSize: 11.5, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: state.currentBookProgress.clamp(0.0, 1.0),
                        ),
                      ),
                      const SizedBox(height: 14),
                      NeoSurfacePillButton(
                        text: 'Dừng quét',
                        onTap: onCancel,
                      ),
                    ] else if (state.phase == BatchCleanPhase.readyToSave) ...[
                      Text(
                        'Đã làm sạch ${state.completedCount}/${state.totalCount} cuốn sách (${state.totalFixes} điểm xử lý).',
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (state.failedFileNames.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Bỏ qua ${state.failedFileNames.length} tệp lỗi: ${state.failedFileNames.join(", ")}',
                          style: const TextStyle(
                              fontSize: 11.5, color: BookTifloColors.coralRed),
                        ),
                      ],
                      const SizedBox(height: 14),
                      NeoPrimaryButton(
                        text: 'Lưu & Nhập tất cả vào Thư viện sách',
                        onTap: onSaveToLibrary,
                      ),
                      const SizedBox(height: 8),
                      NeoSurfacePillButton(
                        text: 'Chỉ lưu danh sách file EPUB sạch',
                        onTap: onSaveEpubOnly,
                      ),
                      TextButton(
                        onPressed: onDismiss,
                        child: const Text('Hủy bỏ'),
                      ),
                    ] else ...[
                      Text(
                        state.summaryMessage,
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      NeoPrimaryButton(
                        text: 'Hoàn tất',
                        onTap: onDismiss,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
