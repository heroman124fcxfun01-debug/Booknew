import '../../../ui/widgets/neo_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../ui/widgets/neo_components.dart';
import '../models/wde_models.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';
import '../widgets/wde_hidden_banner.dart';
import '../widgets/wde_browser_widgets.dart';
import 'wde_browser_screen.dart';

/// Complete Tab 4: Cộng đồng & WDE (Web Download EPUB) ported from `WdeScreen.kt`.
class WdeScreen extends StatefulWidget {
  const WdeScreen({
    super.key,
    required this.controller,
    required this.onOpenLibraryBook,
  });

  final WdeController controller;
  final void Function(String? libraryBookId) onOpenLibraryBook;

  @override
  State<WdeScreen> createState() => _WdeScreenState();
}

class _WdeScreenState extends State<WdeScreen> {
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _fromChapCtrl = TextEditingController(text: '1');
  final TextEditingController _toChapCtrl = TextEditingController(text: '50');
  bool _showCommunityView = false;
  bool _showExtendedView = false;
  String _selectedCommunityGenre = 'Tất cả';

  @override
  void initState() {
    super.initState();
    // Mở lại bản quét dở (nếu có) để thẻ Lưu hiện ngay.
    final scan = WdeOcrSession.shared;
    if (!scan.busy && scan.chapters.isEmpty) scan.loadCheckpoint();
    widget.controller.addListener(_onControllerEvent);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerEvent);
    _urlCtrl.dispose();
    _fromChapCtrl.dispose();
    _toChapCtrl.dispose();
    super.dispose();
  }

  void _onControllerEvent() {
    if (!mounted) return;
    final msg = widget.controller.toastMessage;
    if (msg != null) {
      widget.controller.clearToast();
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
    final toc = widget.controller.scannedToc;
    if (toc != null &&
        widget.controller.phase == WdeScrapePhase.selectingRange) {
      _fromChapCtrl.text = '1';
      _toChapCtrl.text = toc.chain
          ? '0'
          : '${toc.chapters.length > 50 ? 50 : toc.chapters.length}';
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _urlCtrl.text = text;
    }
  }

  /// Thanh dán link truyện để quét thẳng bằng HTML, không cần mở trình duyệt.
  Widget _buildHtmlLinkBar(BuildContext context, WdeController c) {
    final neo = context.neo;
    final busy = c.phase == WdeScrapePhase.scanningToc ||
        c.phase == WdeScrapePhase.scrapingChapters;
    return Container(
            padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
            decoration: BoxDecoration(
              color: neo.secondaryPaper,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: neo.inkBorder, width: 1.5),
            ),
            child: Row(
              children: [
                const Icon(Icons.code_rounded,
                    size: 17, color: BooknewColors.emeraldGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _urlCtrl,
                    keyboardType: TextInputType.url,
                    onSubmitted: c.scanTocFromUrl,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'Dán link truyện để tự quét HTML…',
                    ),
                  ),
                ),
                NeoCircleIconButton(
                  size: 30,
                  onTap: _pasteFromClipboard,
                  child: const Icon(Icons.content_paste_rounded, size: 15),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: busy ? null : () => c.scanTocFromUrl(_urlCtrl.text),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: neoRaised(context,
                        radius: 99, color: BooknewColors.emeraldGreen),
                    child: Text(busy ? 'Đang quét' : 'Quét',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          );
  }

  void _openBrowser(WdeController c, {String? url}) {
    final tab = c.tabs.firstWhere((t) => t.id == c.activeTabId,
        orElse: () => c.tabs.first);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WdeBrowserScreen(
        controller: c,
        initialUrl: url ?? tab.url,
      ),
    ));
  }

  /// Thẻ "Trình duyệt Web gốc" như bản cũ.
  Widget _buildBrowserCard(BuildContext context, WdeController c, ColorScheme cs) {
    final neo = context.neo;
    Widget chip(String text, VoidCallback onTap,
            {bool active = false, IconData? icon, Widget? trailing}) =>
        GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            decoration: BoxDecoration(
              color: active
                  ? BooknewColors.cobaltBlue.withValues(alpha: 0.16)
                  : neo.secondaryPaper,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                  color: active ? BooknewColors.cobaltBlue : neo.inkBorder,
                  width: 1.3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: BooknewColors.cobaltBlue),
                  const SizedBox(width: 4),
                ],
                Text(text,
                    style: TextStyle(
                        fontSize: 12,
                        color: active ? BooknewColors.cobaltBlue : cs.onSurface)),
                if (trailing != null) ...[
                  const SizedBox(width: 2),
                  trailing,
                ],
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: neoRaised(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: neoRaised(context,
                    radius: 99,
                    color: BooknewColors.cobaltBlue.withValues(alpha: 0.14)),
                child: const Icon(Icons.public_rounded,
                    size: 19, color: BooknewColors.cobaltBlue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Trình duyệt Web gốc',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(
                        'Tự nhận diện truyện & danh sách chương, gom nguyên bản nhanh và chọn bìa lưu vào Thư viện.',
                        style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => _openBrowser(c),
            child: Container(
              height: 58,
              decoration: neoRaised(context,
                  radius: 99, color: BooknewColors.cobaltBlue),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.open_in_browser_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Duyệt web',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      Text('(công cụ nút home ảo)',
                          style: TextStyle(color: Color(0xFF7A1212), fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.tab_rounded, size: 16, color: BooknewColors.cobaltBlue),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Tab đang mở (${c.tabs.length})',
                    style: const TextStyle(fontSize: 12.5)),
              ),
              chip('Tab mới', () => c.addTab(), active: true, icon: Icons.add_rounded),
            ],
          ),
          WdeTabWarning(count: c.tabs.length),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tab in c.tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: chip(
                      tab.title,
                      () {
                        c.selectTab(tab.id);
                        _openBrowser(c, url: tab.url);
                      },
                      active: tab.id == c.activeTabId,
                      trailing: c.tabs.length > 1
                          ? WdeTabCloseButton(
                              key: ValueKey(tab.id),
                              onConfirm: () => c.closeTab(tab.id),
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip('Google', () => _openBrowser(c, url: 'https://www.google.com')),
              for (final site in kWdeQuickNovelSites)
                chip(site.label, () => _openBrowser(c, url: site.url)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityEntry(BuildContext context, ColorScheme cs) {
    return GestureDetector(
      onTap: () => setState(() => _showCommunityView = true),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: neoRaised(context, radius: 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Thư viện cộng đồng',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('Tìm, lọc thể loại và tải sách được chia sẻ',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildExtendedEntry(BuildContext context, ColorScheme cs) {
    return GestureDetector(
      onTap: () => setState(() => _showExtendedView = true),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: neoRaised(context, radius: 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Thư viện mở rộng',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('Đang phát triển',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildExtendedLibraryView(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 114),
            children: [
              Row(
                children: [
                  NeoCircleIconButton(
                    size: 36,
                    onTap: () => setState(() => _showExtendedView = false),
                    child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Thư viện mở rộng',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const NeoCard(
                padding: EdgeInsets.all(18),
                child: Text('Mục này đang được phát triển.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showWdeGuideDialog() {
    showNeoFloatingDialog<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'WDE · Tải Truyện Web & Cộng đồng',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            const Text(
              '1. Bấm Duyệt web (hoặc chọn trang truyện nhanh), mở truyện rồi dùng nút home ảo để Quét.\n'
              '2. Chọn khoảng chương cần tải (Tất cả / Từ chương X đến Y / 50–100 chương đầu).\n'
              '3. Hệ thống tự lọc quảng cáo, lưu điểm dừng an toàn mỗi 5 chương và đóng gói thẳng thành EPUB vào Thư viện sách.',
              style: TextStyle(fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 14),
            NeoPrimaryButton(
              text: 'Đã hiểu',
              onTap: () => Navigator.of(ctx).pop(),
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
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;

        if (_showExtendedView) {
          return _buildExtendedLibraryView(context);
        }

        if (_showCommunityView) {
          return _buildCommunityLibraryView(context, c, neo, cs);
        }

        final cp = c.pendingCheckpoint;

        return SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 114),
                children: [
                  // 1. Header
                  Row(
                    children: [
                      const Text(
                        'Cộng đồng',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 8),
                      NeoCircleIconButton(
                        size: 30,
                        onTap: _showWdeGuideDialog,
                        child: const Icon(Icons.priority_high_rounded, size: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 2. Active Scrape Session Card
                  if (c.phase != WdeScrapePhase.idle) ...[
                    _buildActiveSessionCard(context, c, cs),
                    const SizedBox(height: 12),
                  ] else if (cp != null) ...[
                    // Pending Checkpoint Recovery Banner
                    NeoCard(
                      backgroundColor: BooknewColors.amberGoldSoft,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Điểm dừng chưa hoàn tất: ${cp.bookTitle}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: BooknewColors.neoInkLight,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Đã tải ${cp.scrapedChapters.length} chương · Còn ${cp.remainingLinks.length} chương chờ.',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: BooknewColors.neoInkLight,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: NeoPrimaryButton(
                                  text: 'Quét tiếp',
                                  height: 36,
                                  onTap: c.resumeCheckpoint,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: NeoSurfacePillButton(
                                  text: 'Lưu ngay',
                                  height: 36,
                                  onTap: c.saveCheckpointNow,
                                ),
                              ),
                              const SizedBox(width: 6),
                              TwoTapDeletePillButton(
                                label: 'Bỏ',
                                armedLabel: 'Xóa',
                                onConfirmedDelete: c.discardCheckpoint,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  WdeHiddenScanBanner(controller: c),

                  _buildBrowserCard(context, c, cs),
                  const SizedBox(height: 12),
                  _buildHtmlLinkBar(context, c),
                  const SizedBox(height: 14),
                  _buildCommunityEntry(context, cs),
                  const SizedBox(height: 12),
                  _buildExtendedEntry(context, cs),
                  const SizedBox(height: 14),

                  // 5. Truyện đã tải gần đây
                  if (c.recentBooks.isNotEmpty) ...[
                    Text(
                      'TRUYỆN ĐÃ TẢI GẦN ĐÂY (${c.recentBooks.length})',
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                  ],
                                    ...c.recentBooks.map((rec) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: NeoCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(boxShadow: neoDrop(context),
                                    color: BooknewColors.cobaltBlueSoft,
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                        color: neo.inkBorder, width: 1.3),
                                  ),
                                  child: const Icon(Icons.menu_book_rounded,
                                      size: 20,
                                      color: BooknewColors.cobaltBlue),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        rec.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800),
                                      ),
                                      Text(
                                        '${rec.author} · ${rec.chapterCount} chương',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Mở đọc',
                                  icon: const Icon(Icons.play_arrow_rounded,
                                      color: BooknewColors.cobaltBlue),
                                  onPressed: () =>
                                      widget.onOpenLibraryBook(rec.libraryBookId),
                                ),
                                IconButton(
                                  tooltip: 'Xóa lịch sử',
                                  icon: const Icon(Icons.delete_outline_rounded,
                                      size: 19),
                                  onPressed: () => c.deleteRecentBook(rec.id),
                                ),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildActiveSessionCard(
    BuildContext context,
    WdeController c,
    ColorScheme cs,
  ) {
    final toc = c.scannedToc;
    return NeoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (c.phase == WdeScrapePhase.scanningToc ||
              c.phase == WdeScrapePhase.buildingEpub) ...[
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    c.statusDetail,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ] else if (c.phase == WdeScrapePhase.selectingRange && toc != null) ...[
            Text(
              toc.title,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
            Text(
              toc.chain
                  ? 'Không thấy mục lục: sẽ đi từ link đã dán, theo nút “Chương sau” đến hết.'
                  : '${toc.author} · Phát hiện ${toc.chapters.length} chương',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
            if (toc.chain) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _toChapCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Số chương tối đa (0 = đến hết)',
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _fromChapCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Từ chương',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _toChapCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Đến chương',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: Text('Tất cả (${toc.chapters.length})',
                        style: const TextStyle(fontSize: 11)),
                    onPressed: () {
                      _fromChapCtrl.text = '1';
                      _toChapCtrl.text = '${toc.chapters.length}';
                    },
                  ),
                  if (toc.chapters.length > 50)
                    ActionChip(
                      label: const Text('50 chương đầu',
                          style: TextStyle(fontSize: 11)),
                      onPressed: () {
                        _fromChapCtrl.text = '1';
                        _toChapCtrl.text = '50';
                      },
                    ),
                  if (toc.chapters.length > 100)
                    ActionChip(
                      label: const Text('100 chương đầu',
                          style: TextStyle(fontSize: 11)),
                      onPressed: () {
                        _fromChapCtrl.text = '1';
                        _toChapCtrl.text = '100';
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy',
                    height: 40,
                    onTap: c.dismissSession,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Bắt đầu Gom & Lưu',
                    height: 40,
                    onTap: () {
                      final from =
                          (int.tryParse(_fromChapCtrl.text) ?? 1) - 1;
                      final to =
                          (int.tryParse(_toChapCtrl.text) ?? toc.chapters.length) -
                              1;
                      if (toc.chain) {
                        c.startScrapingRange(
                          startIndex: 0,
                          endIndex: 0,
                          chainLimit: int.tryParse(_toChapCtrl.text) ?? 0,
                        );
                      } else {
                        c.startScrapingRange(startIndex: from, endIndex: to);
                      }
                    },
                  ),
                ),
              ],
            ),
          ] else if (c.phase == WdeScrapePhase.scrapingChapters) ...[
            Text(
              'Đang gom: ${c.activeBookTitle}',
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              c.statusDetail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: c.totalTargetCount > 0
                    ? (c.scrapedCount / c.totalTargetCount).clamp(0.0, 1.0)
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Dừng & Lưu EPUB',
                    height: 38,
                    color: BooknewColors.emeraldGreen,
                    onTap: c.requestStopAndSave,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Hủy bỏ',
                    height: 38,
                    onTap: c.requestCancel,
                  ),
                ),
              ],
            ),
          ] else if (c.phase == WdeScrapePhase.completed) ...[
            Row(
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: BooknewColors.emeraldGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.statusDetail,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: NeoPrimaryButton(
                    text: 'Mở đọc ngay',
                    height: 40,
                    onTap: () {
                      final id = c.lastImportedBookId;
                      c.dismissSession();
                      widget.onOpenLibraryBook(id);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: NeoSurfacePillButton(
                    text: 'Đóng',
                    height: 40,
                    onTap: c.dismissSession,
                  ),
                ),
              ],
            ),
          ] else if (c.phase == WdeScrapePhase.error) ...[
            Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: BooknewColors.coralRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.errorMessage ?? 'Đã xảy ra lỗi quét trang web.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: BooknewColors.coralRed,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            NeoSurfacePillButton(
              text: 'Đóng',
              height: 36,
              onTap: c.dismissSession,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCommunityLibraryView(
    BuildContext context,
    WdeController c,
    NeoBrutalistTokens neo,
    ColorScheme cs,
  ) {
    final genres = [
      'Tất cả',
      ...{for (final b in kCuratedCommunityBooks) b.genre},
    ];
    final items = kCuratedCommunityBooks.where((b) {
      if (_selectedCommunityGenre == 'Tất cả') return true;
      return b.genre == _selectedCommunityGenre;
    }).toList();

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 114),
            children: [
              Row(
                children: [
                  NeoCircleIconButton(
                    size: 36,
                    onTap: () => setState(() => _showCommunityView = false),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 15),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Thư viện cộng đồng',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: genres
                    .map((g) => ChoiceChip(
                          label: Text(g, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedCommunityGenre == g,
                          onSelected: (_) =>
                              setState(() => _selectedCommunityGenre = g),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 10),
              ...items.map((book) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: NeoCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  book.title,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: BooknewColors.amberGoldSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  book.genre,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: BooknewColors.neoInkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${book.author} · ${book.chapters.length} chương',
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            book.summary,
                            style: const TextStyle(fontSize: 12.5, height: 1.4),
                          ),
                          const SizedBox(height: 10),
                          NeoPrimaryButton(
                            text: 'Tải về Thư viện & Đọc ngay',
                            height: 40,
                            onTap: () async {
                              final id = await c.importCommunityBook(book);
                              if (id != null && mounted) {
                                setState(() => _showCommunityView = false);
                                widget.onOpenLibraryBook(id);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }
}
