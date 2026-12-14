import '../../../ui/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import '../widgets/cleanbook_dialogs.dart';
import 'cleanbook_processing_screen.dart';
import 'manual_editor_screen.dart';
import '../../settings/widgets/reading_surface.dart';

/// Full Cleanbook Home Screen ported from `MainScreen.kt`:
/// - Header: BOOKNEW brand, Info (!), Dark Mode toggle, Cleanbook Settings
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
  bool _searchOpen = false;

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
        showCleanbookMetadataDialog(
          context: context,
          initialMetadata: pending.metadata,
          confirmButtonLabel: 'Bắt đầu làm sạch',
          onCancel: () {
            _pendingDialogVisible = false;
            c.dismissPendingImport();
          },
          onConfirm: (confirmedMeta) {
            _pendingDialogVisible = false;
            if (!mounted) return;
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
          },
        );
      });
    }
  }

  Future<bool?> _askEpub(String what) async {
    if (!mounted) return null;
    return showNeoFloatingDialog<bool>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Định dạng không phải EPUB',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('$what chưa phải EPUB. Bạn muốn làm gì?',
                style: const TextStyle(fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Đọc bằng EPUB & nhập',
              onTap: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Quét làm sạch',
              onTap: () => Navigator.of(ctx).pop(false),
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
              'BOOKNEW · Cleanbook Offline',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              'Công cụ làm sạch sách điện tử EPUB / PDF / TXT hoàn toàn ngoại tuyến.\n\n'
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
                  ReadingPageRoute<void>(
                    builder: (_) => ManualEditorScreen(
                      cleanbookController: c,
                      initialMetadata: draft.metadata,
                      initialChapters: draft.chapters,
                      initialChapterIndex: draft.chapterIndex,
                      draftId: item.id,
                      sourceType: item.sourceType,
                      sourceFilePath: item.sourceFilePath ?? '',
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
                  historyId: item.id,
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
            if (item.sourceFilePath?.isNotEmpty ?? false) ...[
              const SizedBox(height: 8),
              NeoSurfacePillButton(
                text: 'Quét lại file gốc',
                leadingIcon: const Icon(Icons.refresh_rounded, size: 16),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await c.inspectFileForClean(
                      item.sourceFilePath!, item.fileName);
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
                  size: 16, color: BooknewColors.coralRed),
              label: const Text(
                'Xóa khỏi danh sách',
                style: TextStyle(
                    color: BooknewColors.coralRed,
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
                              // Tên app được trọn phần trống, hẹp quá thì thu chữ
                              // lại chứ không bị cắt dưới nút chấm than.
                              Expanded(
                                child: Row(
                                  children: [
                                    const Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          'BOOKNEW',
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    NeoCircleIconButton(
                                      size: 28,
                                      onTap: _showAboutDialog,
                                      child: const Icon(
                                          Icons.priority_high_rounded,
                                          size: 15),
                                    ),
                                  ],
                                ),
                              ),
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
                              backgroundColor: BooknewColors.coralRedSoft,
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                      color: BooknewColors.coralRed,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      c.errorBanner!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: BooknewColors.coralRed,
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

                      // 2. Thẻ chọn file
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: NeoFolderCard(
                            tabWidth: 72,
                            tabHeight: 10,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                NeoPrimaryButton(
                                  text: c.isLoadingMetadata
                                      ? 'Đang đọc thông tin sách…'
                                      : 'Chọn file EPUB / PDF',
                                  enabled: !c.isLoadingMetadata,
                                  height: 44,
                                  leadingIcon: const Icon(Icons.add_rounded,
                                      size: 18, color: Colors.white),
                                  onTap: () => c.pickSingleFileForClean(_askEpub),
                                ),
                                const SizedBox(height: 8),
                                NeoSurfacePillButton(
                                  text: 'Quét hàng loạt sách tự động',
                                  height: 40,
                                  recessed: true,
                                  leadingIcon: Icon(Icons.library_add_rounded,
                                      size: 16, color: cs.primary),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(boxShadow: neoDrop(context),
                                      color: BooknewColors.amberGold,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(color: neo.inkBorder),
                                    ),
                                    child: const Text(
                                      'Nhiều file',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: BooknewColors.neoInkLight,
                                      ),
                                    ),
                                  ),
                                  onTap: () => c.startBatchAutoClean(_askEpub),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 3. Sáu nút tính năng dạng thẻ nổi
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _FeaturePill(
                                      title: 'Dọn link',
                                      icon: Icons.link_off_rounded,
                                      color: const Color(0xFFD97706),
                                      soft: BooknewColors.amberGoldSoft,
                                      enabled: opt.cleanLinks,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(cleanLinks: !opt.cleanLinks)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _FeaturePill(
                                      title: 'Sửa phông',
                                      icon: Icons.format_color_text_rounded,
                                      color: BooknewColors.cobaltBlue,
                                      soft: BooknewColors.cobaltBlueSoft,
                                      enabled: opt.fixFonts,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(fixFonts: !opt.fixFonts)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  Expanded(
                                    child: _FeaturePill(
                                      title: 'Sửa chính tả',
                                      icon: Icons.spellcheck_rounded,
                                      color: BooknewColors.emeraldGreen,
                                      soft: BooknewColors.emeraldGreenSoft,
                                      enabled: opt.fixSpelling,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(fixSpelling: !opt.fixSpelling)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _FeaturePill(
                                      title: 'Sửa khoảng trắng',
                                      icon: Icons.space_bar_rounded,
                                      color: BooknewColors.cobaltBlue,
                                      soft: BooknewColors.cobaltBlueSoft,
                                      enabled: opt.fixWhitespace,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(fixWhitespace: !opt.fixWhitespace)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              _FeaturePill(
                                      title: 'Tối ưu lại nội dung',
                                      icon: Icons.auto_fix_high_rounded,
                                      color: BooknewColors.emeraldGreen,
                                      soft: BooknewColors.emeraldGreenSoft,
                                      enabled: opt.optimizeContent,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(optimizeContent: !opt.optimizeContent)),
                                    ),
                              const SizedBox(height: 7),
                              _FeaturePill(
                                      title: 'Quét ngữ cảnh câu (Lớp 2)',
                                      icon: Icons.psychology_rounded,
                                      color: BooknewColors.cobaltBlue,
                                      soft: BooknewColors.cobaltBlueSoft,
                                      note: '(Hạn chế bật, quét lỗi và sửa thủ công)',
                                      enabled: opt.enableSemanticLayer2,
                                      onTap: () => c.updateOptions(
                                          opt.copyWith(enableSemanticLayer2: !opt.enableSemanticLayer2)),
                                    ),
                            ],
                          ),
                        ),
                      ),

                      // 4. Nút Thư viện sách + tiêu đề danh sách file
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Column(
                            children: [
                              NeoSurfacePillButton(
                                text: 'Thư viện sách',
                                height: 38,
                                leadingIcon: Icon(Icons.auto_stories_rounded,
                                    size: 16, color: cs.primary),
                                onTap: widget.onOpenLibraryTab,
                              ),
                              const SizedBox(height: 10),
                              const Divider(height: 1, thickness: 0.6),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Tất cả các file',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  if (c.recentFiles.isNotEmpty) ...[
                                    TwoTapDeletePillButton(
                                      label: 'Xóa tất cả',
                                      armedLabel: 'Bấm lại để xóa',
                                      onConfirmedDelete: c.clearAllHistory,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  NeoCircleIconButton(
                                    size: 34,
                                    onTap: () => setState(() {
                                      _searchOpen = !_searchOpen;
                                      if (!_searchOpen) {
                                        _historyQuery = '';
                                        _historySearchCtrl.clear();
                                      }
                                    }),
                                    child: Icon(
                                        _searchOpen
                                            ? Icons.close_rounded
                                            : Icons.search_rounded,
                                        size: 17),
                                  ),
                                ],
                              ),
                              if (_searchOpen)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: TextField(
                                    controller: _historySearchCtrl,
                                    autofocus: true,
                                    onChanged: (v) =>
                                        setState(() => _historyQuery = v),
                                    decoration: InputDecoration(
                                      isDense: true,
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

                      // 5. Danh sách file, hoặc chồng giấy khi chưa có gì
                      if (filteredFiles.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 130),
                              child: NeoPaperStackContainer(
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.history_rounded,
                                          size: 20, color: cs.onSurfaceVariant),
                                      const SizedBox(height: 8),
                                      Text(
                                        _historyQuery.isEmpty
                                            ? 'Chưa có file nào được xử lý'
                                            : 'Không tìm thấy file phù hợp',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
                                        decoration: BoxDecoration(boxShadow: neoDrop(context),
                                          color: isDraft
                                              ? BooknewColors.amberGoldSoft
                                              : BooknewColors.emeraldGreenSoft,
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
                                            color: BooknewColors.neoInkLight,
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

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({
    required this.title,
    required this.icon,
    required this.color,
    required this.soft,
    required this.enabled,
    required this.onTap,
    this.note,
  });

  final String title;
  final IconData icon;
  final Color color;
  final Color soft;
  final bool enabled;
  final VoidCallback onTap;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    final cs = Theme.of(context).colorScheme;
    Widget dot(double size, Color fill, Widget? child) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(boxShadow: neoDrop(context),
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: neo.inkBorder, width: 1.1),
          ),
          child: child,
        );
    return Opacity(
      opacity: enabled ? 1 : 0.62,
      child: NeoBrutalistPressBox(
        onTap: onTap,
        cornerRadius: 12,
        height: note == null ? 44 : 50,
        width: double.infinity,
        shadowOffset: enabled ? 3 : 2,
        shadowColor:
            enabled && !neo.isDark ? const Color(0xFF0B4F24) : null,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            dot(22, enabled ? soft : cs.surfaceContainerHighest,
                Icon(icon, size: 12, color: color)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  if (note != null)
                    Text(
                      note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10, color: BooknewColors.coralRed),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            dot(
              18,
              enabled
                  ? BooknewColors.emeraldGreen
                  : cs.surfaceContainerHighest,
              enabled
                  ? const Icon(Icons.check_rounded,
                      size: 11, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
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
                              fontSize: 11.5, color: BooknewColors.coralRed),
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
