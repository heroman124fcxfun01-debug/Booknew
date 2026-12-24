import '../../../core/widgets/hanging_sign.dart';
import '../../../core/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import '../widgets/cleanbook_dialogs.dart';
import 'cleanbook_processing_screen.dart';
import 'manual_editor_screen.dart';
import '../../settings/widgets/reading_surface.dart';
import '../../library/data/book_converter.dart';
import '../../library/widgets/import_flow_widgets.dart';

part 'cleanbook_home_widgets.dart';

/// Full Cleanbook Home Screen ported from `MainScreen.kt`:
/// - Header: BOOKNEW brand, Info (!), Dark Mode toggle, Cleanbook Settings
/// - NeoFolderCard: một khung chung chứa chọn file, cài đặt làm sạch và danh sách file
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
    this.modeSwitch,
    this.communitySection,
  });

  final Widget? modeSwitch;

  /// Mục Cộng đồng nằm dưới danh sách file.
  final Widget? communitySection;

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
  bool _optionsOpen = false;
  bool _filesExpanded = false;
  final GlobalKey _optionsKey = GlobalKey();

  /// Chạm bất kỳ chỗ nào ngoài khối cài đặt làm sạch thì thu gọn lại.
  void _onPointerDown(PointerDownEvent e) {
    if (!_optionsOpen) return;
    final box = _optionsKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.attached) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.contains(e.position)) return;
    }
    setState(() => _optionsOpen = false);
  }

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

  Future<ImportChoice?> _askEpub(String what, bool scanned) async {
    if (!mounted) return null;
    return showImportChoice(context, what, hasScanned: scanned);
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

        Widget buildFileTile(int idx) {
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
        }

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onPointerDown,
          child: Stack(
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
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: HangingSign(
                                          text: 'Định dạng sách',
                                          trailing: SignInfoButton(
                                              onTap: _showAboutDialog),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              widget.modeSwitch ??
                                  NeoCircleIconButton(
                                    onTap: widget.onToggleDarkMode,
                                    child: Icon(
                                      widget.isDarkMode
                                          ? Icons.light_mode_rounded
                                          : Icons.dark_mode_rounded,
                                      size: 17,
                                    ),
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

                      // 2. Một khung chung: chọn file · cài đặt làm sạch · tất cả các file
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
                                      : 'Định dạng sách',
                                  enabled: !c.isLoadingMetadata,
                                  height: 44,
                                  leadingIcon: const Icon(Icons.add_rounded,
                                      size: 18, color: Colors.white),
                                  onTap: () => c.pickSingleFileForClean(_askEpub),
                                ),
                                const SizedBox(height: 10),
                                Column(
                            key: _optionsKey,
                            children: [
                              NeoSurfacePillButton(
                                text: 'Cài đặt làm sạch',
                                height: 40,
                                leadingIcon: Icon(Icons.tune_rounded,
                                    size: 16, color: cs.primary),
                                trailing: AnimatedRotation(
                                  turns: _optionsOpen ? 0.5 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 22),
                                ),
                                onTap: () =>
                                    setState(() => _optionsOpen = !_optionsOpen),
                              ),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.topCenter,
                                child: _optionsOpen
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 8),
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
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                            ],
                          ),
                                const SizedBox(height: 10),
                                Column(
                            children: [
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
                                  if (filteredFiles.length > 1) ...[
                                    NeoCircleIconButton(
                                      size: 34,
                                      onTap: () => setState(
                                          () => _filesExpanded = !_filesExpanded),
                                      child: AnimatedRotation(
                                        turns: _filesExpanded ? 0.5 : 0,
                                        duration:
                                            const Duration(milliseconds: 200),
                                        child: const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 20),
                                      ),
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
                                const SizedBox(height: 8),
                                if (filteredFiles.isEmpty)
                                  ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 130),
                              child: Padding(
                                padding: const EdgeInsets.all(20),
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
                            )
                                else
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    alignment: Alignment.topCenter,
                                    child: Column(
                                    children: [
                                      // Mặc định chỉ hiện file gần nhất; mũi tên
                                      // mới xổ ra hết (đang tìm kiếm thì hiện hết).
                                      for (var idx = 0;
                                          idx <
                                              ((_filesExpanded ||
                                                      _historyQuery
                                                          .trim()
                                                          .isNotEmpty)
                                                  ? filteredFiles.length
                                                  : 1);
                                          idx++) ...[
                                        if (idx > 0) const SizedBox(height: 8),
                                        buildFileTile(idx),
                                      ],
                                    ],
                                  ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 6. Mục Cộng đồng nằm dưới danh sách file
                      if (widget.communitySection != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 114),
                            child: widget.communitySection!,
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

            // 8. Đang chuyển đổi / nhập tệp
            if (c.convertStatus != null)
              ImportModal(
                child: ImportProgressBody(
                  status: c.convertStatus!,
                  progress: c.convertProgress,
                  onCancel: c.cancelConvert,
                ),
              ),
          ],
          ),
        );
      },
    );
  }
}
