import '../../../core/build_flags.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/neo_controls.dart';
import '../data/wde_scan_text.dart';
import '../data/wde_web_reading.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';
import '../data/wde_draft_store.dart';
import '../widgets/wde_save_form.dart';
import '../widgets/wde_browser_widgets.dart';

/// Trình duyệt trong app + nút home ảo: Quét, Quét tiếp, Lưu, Đọc web, Thoát.
/// Chữ được lấy bằng OCR trên ảnh chụp trang (không đọc HTML).
class WdeBrowserScreen extends StatefulWidget {
  const WdeBrowserScreen({
    super.key,
    required this.controller,
    required this.initialUrl,
    this.draftId,
  });

  /// Bản lưu tạm cần mở để quét tiếp.
  final String? draftId;

  final WdeController controller;
  final String initialUrl;

  /// Số trình duyệt đang mở, để chạm thông báo không mở chồng thêm.
  static int openCount = 0;

  @override
  State<WdeBrowserScreen> createState() => _WdeBrowserScreenState();
}

class _WdeBrowserScreenState extends State<WdeBrowserScreen> {
  InAppWebViewController? _web;
  late final TextEditingController _url =
      TextEditingController(text: widget.initialUrl);
  final _session = WdeOcrSession.shared;
  final _reading = WdeWebReading();
  WdeScanOptions _options = const WdeScanOptions();
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    WdeBrowserScreen.openCount++;
    _session.addListener(_refresh);
    _reading.load().then((_) {
      _syncSystemBars();
      _applyReading();
      _refresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerResume());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WdeBrowserScreen.openCount--;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _session.removeListener(_refresh);
    if (!_session.busy) {
      _session.web = null;
      // Sau khung hình này mới báo, đang đóng màn không được dựng lại.
      if (!_session.hidden) scheduleMicrotask(_session.detach);
    }
    _url.dispose();
    super.dispose();
  }

  /// Mở trình duyệt mà còn bản quét dở thì hỏi quét tiếp hay lưu.
  Future<void> _offerResume() async {
    if (_session.busy || _session.chapters.isNotEmpty) return;
    final store = WdeDraftStore.shared;
    final draft = widget.draftId != null
        ? store.find(widget.draftId)
        : store.drafts
            .where((d) => d.kind == WdeDraftKind.browser)
            .firstOrNull;
    if (draft == null) return;
    // Bấm "Quét tiếp" ở danh sách bản tạm thì mở luôn, không hỏi lại.
    if (widget.draftId != null) {
      await _session.open(draft);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Có bản quét dở'),
        content: Text('${draft.label}: đã có ${draft.count} chương.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Để sau')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Lưu')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'more'),
              child: const Text('Quét tiếp')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'save') {
      await showWdeSaveForm(context, widget.controller, draft.id);
      return;
    }
    // Mở lại chương cuối; quét tiếp sẽ tự bỏ qua chương đã có
    if (await _session.open(draft)) _open(_session.lastUrl);
  }

  bool _refuseWhileBusy() {
    if (!_session.busy) return false;
    _session.say('Đang có lượt quét chạy, tạm dừng trước đã');
    return true;
  }

  Future<void> _scan() async {
    setState(() => _menuOpen = false);
    if (_refuseWhileBusy()) return;
    final title = (await _web?.getTitle()) ?? '';
    final url = (await _web?.getUrl())?.toString() ?? _url.text;
    if (!mounted) return;
    final request =
        await showWdeScanConfig(context, pageTitle: title, last: _options);
    if (request == null || !mounted) return;
    _options = request.options;
    if (request.pickButton) {
      await _web?.evaluateJavascript(source: kPickNextButtonJs);
      _session.say('Chạm vào nút "chương sau" trên trang');
      return;
    }
    _session.viewSize = MediaQuery.of(context).size;
    _session.readingScript =
        _reading.enabled ? await _reading.script() : null;
    if (!mounted) return;
    if (!request.hidden) {
      _session.web = _web;
      await _session.run(request.options, pageUrl: url);
      return;
    }
    // Chạy ẩn: đóng trình duyệt, tab WDE hiện thanh tiến trình
    final size = MediaQuery.of(context).size;
    final script = _reading.enabled ? await _reading.script() : null;
    _session.web = null;
    _session.runHidden(request.options, url,
        size: size, readingScript: script);
    if (mounted) Navigator.pop(context);
  }

  /// Đang quét tại chỗ mà muốn thoát: chuyển phần còn lại sang chạy ẩn.
  Future<void> _goHidden() async {
    if (!_session.busy || _session.hidden) return;
    final size = MediaQuery.of(context).size;
    final options = _session.remainingOptions();
    final url = (await _web?.getUrl())?.toString() ?? _session.lastUrl;
    final script = _reading.enabled ? await _reading.script() : null;
    _session.stop();
    while (_session.busy && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted) return;
    _session.web = null;
    _session.runHidden(options, url, size: size, readingScript: script);
    Navigator.pop(context);
  }

  Future<void> _scanMore() async {
    setState(() => _menuOpen = false);
    if (_refuseWhileBusy()) return;
    if (_session.chapters.isNotEmpty) {
      _session.say(
          'Còn ${_session.chapters.length} chương chưa lưu, bấm Lưu trước');
      return;
    }
    final library = widget.controller.libraryController;
    final book = await showWdeAppendPicker(context, library.books);
    if (book == null) return;
    final existing = await library.loadBookChapters(book.id);
    await _session.startAppend(book, existing);
  }

  Future<void> _save() async {
    if (_refuseWhileBusy()) return;
    final id = _session.draftId;
    if (_session.chapters.isEmpty || id == null) {
      _session.say('Chưa quét được chương nào');
      return;
    }
    await showWdeSaveForm(context, widget.controller, id);
  }

  /// Đang quét mà bấm Lưu: dừng, đợi ghi xong phần đang đọc rồi mới lưu.
  Future<void> _stopAndSave() async {
    if (_session.busy) {
      _session.stop();
      while (_session.busy && mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    if (mounted) await _save();
  }

  /// Bảng tiến độ nằm dưới trang web, không che nội dung đang quét.
  Widget _scanPanel() {
    final busy = _session.busy;
    final count = _session.chapters.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: neoRaised(context, radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${busy ? (_session.hidden ? 'Đang quét ẩn' : 'Đang quét') : 'Đã quét'} · $count chương',
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            if (_session.status.isNotEmpty)
              Text(_session.status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: NeoBlockButton(
                    text: busy ? 'Tạm dừng' : 'Quét tiếp',
                    icon: busy
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    height: 40,
                    fill: BooknewColors.amberGold,
                    onTap: busy ? _session.stop : _scan,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NeoBlockButton(
                    text: 'Lưu',
                    icon: Icons.save_rounded,
                    height: 40,
                    fill: BooknewColors.cobaltBlue,
                    onTap: _stopAndSave,
                  ),
                ),
              ],
            ),
            if (busy && !_session.hidden) ...[
              const SizedBox(height: 8),
              NeoBlockButton(
                text: 'Chạy ẩn và thoát ra',
                icon: Icons.visibility_off_rounded,
                height: 40,
                fill: BooknewColors.emeraldGreen,
                onTap: _goHidden,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Đang "Đọc web" thì ẩn thanh đồng hồ và thanh điều hướng cho giấy phủ kín.
  void _syncSystemBars() {
    SystemChrome.setEnabledSystemUIMode(_reading.enabled
        ? SystemUiMode.immersiveSticky
        : SystemUiMode.edgeToEdge);
  }

  Future<void> _applyReading() async {
    await _web?.evaluateJavascript(source: await _reading.script());
  }

  Future<void> _openReading() async {
    setState(() => _menuOpen = false);
    if (!_reading.enabled) {
      _reading.enabled = true;
      _syncSystemBars();
      await _applyReading();
      await _reading.save();
    }
    if (!mounted) return;
    await showWdeReadingSheet(context, _reading, () {
      _reading.save();
      _applyReading();
      _syncSystemBars();
      _refresh();
    });
    _refresh();
  }

  void _open(String input) {
    var text = input.trim();
    if (text.isEmpty) return;
    if (!text.startsWith('http')) {
      text = text.contains('.') && !text.contains(' ')
          ? 'https://$text'
          : 'https://www.google.com/search?q=${Uri.encodeQueryComponent(text)}';
    }
    _web?.loadUrl(urlRequest: URLRequest(url: WebUri(text)));
  }

  Future<void> _showTabs() async {
    final c = widget.controller;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ListView(
          shrinkWrap: true,
          children: [
            const NeoSheetHeader(title: 'Các tab đang mở'),
            WdeTabWarning(count: c.tabs.length),
            for (final t in c.tabs)
              NeoTile(
                key: ValueKey(t.id),
                child: ListTile(
                  selected: t.id == c.activeTabId,
                  title: Text(t.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(t.url,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: c.tabs.length > 1
                      ? WdeTabCloseButton(onConfirm: () {
                          final wasActive = t.id == c.activeTabId;
                          set(() => c.closeTab(t.id));
                          // Đóng tab đang xem thì nạp trang của tab còn lại.
                          if (wasActive) {
                            _open(c.tabs
                                .firstWhere((x) => x.id == c.activeTabId,
                                    orElse: () => c.tabs.first)
                                .url);
                          }
                        })
                      : null,
                  onTap: () {
                    c.selectTab(t.id);
                    Navigator.pop(ctx);
                    _open(t.url);
                  },
                ),
              ),
            NeoTile(child: ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Tab mới'),
              onTap: () {
                c.addTab(title: 'Google', url: 'https://www.google.com');
                Navigator.pop(ctx);
                _open('https://www.google.com');
              },
            )),
          ],
        ),
      ),
    );
    _refresh();
  }

  Widget _round(IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: neoRaised(context, radius: 99, enabled: false),
          child: Icon(icon, size: 20),
        ),
      );

  /// Thanh địa chỉ chỉ hiện khi mở thanh công cụ bằng nút home ảo.
  Widget _addressBar() => Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        child: Row(
          children: [
            _round(Icons.chevron_left_rounded, () async {
              if (await _web?.canGoBack() ?? false) {
                await _web?.goBack();
              } else if (mounted) {
                _exit();
              }
            }),
            const SizedBox(width: 6),
            Expanded(
              child: Container(
                height: 40,
                padding: const EdgeInsets.only(left: 14, right: 4),
                decoration: neoRaised(context, radius: 99, enabled: false),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _url,
                        keyboardType: TextInputType.url,
                        onSubmitted: _open,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
enabledBorder: InputBorder.none,
focusedBorder: InputBorder.none,
filled: false,
                          hintText: 'Nhập địa chỉ hoặc tìm kiếm',
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 17),
                      onPressed: _url.clear,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            _round(Icons.refresh_rounded, () => _web?.reload()),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _showTabs,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: neoRaised(context, radius: 9, enabled: false),
                child: Text('${widget.controller.tabs.length}',
                    style: const TextStyle(fontSize: 13)),
              ),
            ),
            IconButton(
                icon: const Icon(Icons.close_rounded), onPressed: _exit),
          ],
        ),
      );

  void _exit() {
    if (_session.busy && !_session.hidden) {
      _session.say('Đang quét, bấm tạm dừng trước khi thoát');
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scanningHere = _session.busy && !_session.hidden;
    return PopScope(
      canPop: !scanningHere,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _session.say('Đang quét, bấm tạm dừng trước khi thoát');
      },
      child: Scaffold(
        backgroundColor: _reading.enabled ? _reading.theme.background : null,
        body: Container(
          // Giấy phủ cả vùng ngoài trang web (tai thỏ, chân màn hình).
          decoration: _reading.enabled && _reading.theme.textureAsset != null
              ? BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage(_reading.theme.textureAsset!),
                    repeat: ImageRepeat.repeat,
                  ),
                )
              : null,
          child: SafeArea(
          child: Column(
            children: [
              // Nút nằm ngoài vùng chụp của WebView nên không lọt vào chữ quét
              Expanded(
                child: Stack(
                  children: [
                    InAppWebView(
                      initialUrlRequest:
                          URLRequest(url: WebUri(widget.initialUrl)),
                      onWebViewCreated: (c) {
                        _web = c;
                        if (!_session.busy) _session.web = c;
                        c.addJavaScriptHandler(
                          handlerName: 'pickNext',
                          callback: (args) {
                            if (args.isNotEmpty) {
                              _session.rememberNextButton('${args.first}');
                            }
                          },
                        );
                      },
                      onLoadStop: (c, url) {
                        if (url == null) return;
                        _url.text = url.toString();
                        widget.controller.updateActiveTabUrl(url.toString());
                        if (_reading.enabled) _applyReading();
                      },
                    ),
                    // Thanh địa chỉ đè lên trang (không ép nhỏ WebView), trượt xuống.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: IgnorePointer(
                        ignoring: !_menuOpen,
                        child: AnimatedSlide(
                          offset: _menuOpen ? Offset.zero : const Offset(0, -1),
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          child: AnimatedOpacity(
                            opacity: _menuOpen ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Material(
                              color: Theme.of(context).scaffoldBackgroundColor,
                              elevation: 4,
                              child: _addressBar(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: WdeFloatingHome(
                        open: _menuOpen,
                        busy: scanningHere,
                        onTap: () {
                          if (scanningHere) {
                            _session.stop();
                          } else {
                            setState(() => _menuOpen = !_menuOpen);
                          }
                        },
                        actions: [
                          // Bản Google Play: ẩn hẳn các nút quét trong trình duyệt.
                          if (!kPlayBuild) ...[
                            WdeMenuEntry('Quét', Icons.auto_awesome_rounded,
                                BooknewColors.cobaltBlue, _scan),
                            WdeMenuEntry('Quét tiếp', Icons.library_add_rounded,
                                BooknewColors.amberGold, _scanMore),
                          ],
                          WdeMenuEntry(
                              _session.chapters.isEmpty
                                  ? 'Lưu'
                                  : 'Lưu (${_session.chapters.length})',
                              Icons.save_rounded,
                              Theme.of(context).colorScheme.onSurface, () {
                            setState(() => _menuOpen = false);
                            _save();
                          }),
                          WdeMenuEntry(
                              _reading.enabled ? 'Đọc web ✓' : 'Đọc web',
                              Icons.menu_book_rounded,
                              BooknewColors.amberGold,
                              _openReading),
                          WdeMenuEntry('Thoát', Icons.close_rounded,
                              BooknewColors.coralRed, _exit),
                        ],
                      ),
                    ),
                    if (_session.status.isNotEmpty &&
                        !scanningHere &&
                        _session.chapters.isEmpty)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: GestureDetector(
                          onTap: () => _session.say(''),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: neoRaised(context, radius: 14),
                            child: Text(_session.status,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_session.busy || _session.chapters.isNotEmpty) _scanPanel(),
            ],
          ),
          ),
        ),
      ),
    );
  }
}
