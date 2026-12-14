import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../../theme/app_theme.dart';
import '../data/wde_scan_text.dart';
import '../../../ui/widgets/neo_droplet_segmented.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';

/// Trình duyệt trong app + nút home ảo: Quét, Quét tiếp, Lưu, Đọc web, Thoát.
/// Chữ được lấy bằng OCR trên ảnh chụp trang (không đọc HTML).
class WdeBrowserScreen extends StatefulWidget {
  const WdeBrowserScreen({
    super.key,
    required this.controller,
    required this.initialUrl,
  });

  final WdeController controller;
  final String initialUrl;

  @override
  State<WdeBrowserScreen> createState() => _WdeBrowserScreenState();
}

class _WdeBrowserScreenState extends State<WdeBrowserScreen> {
  InAppWebViewController? _web;
  late final TextEditingController _url =
      TextEditingController(text: widget.initialUrl);
  final _session = WdeOcrSession();
  WdeScanOptions _options = const WdeScanOptions();
  bool _menuOpen = false;
  bool _readerMode = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerResume());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_refresh);
    _session.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _offerResume() async {
    await _session.loadCheckpoint();
    if (!mounted || _session.chapters.isEmpty) return;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Có bản quét dở'),
        content: Text(
            '${_session.bookTitle}: đã có ${_session.chapters.length} chương.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'drop'),
              child: const Text('Bỏ')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Lưu luôn')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, 'more'),
              child: const Text('Quét tiếp')),
        ],
      ),
    );
    if (choice == 'drop') await _session.clear();
    if (choice == 'save') await _save();
    // Mở lại chương cuối; bấm "Quét tiếp" sẽ tự bỏ qua chương đã có
    if (choice == 'more') _open(_session.lastUrl);
  }

  Future<void> _startScan({required bool continuous}) async {
    setState(() => _menuOpen = false);
    final chosen = await _askOptions(continuous);
    if (chosen == null || !mounted) return;
    _options = chosen;
    await _session.run(chosen, continuous: continuous);
  }

  Future<WdeScanOptions?> _askOptions(bool continuous) {
    var mode = _options.mode;
    var count = _options.chapters;
    var minutes = _options.maxMinutes;
    var delay = _options.delayMs;
    Widget row<T>(String title, List<T> values, T selected,
            String Function(T) label, ValueChanged<T> onChanged) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              NeoDropletSegmented<T>(
                values: values,
                selected: selected,
                labelOf: label,
                onChanged: onChanged,
              ),
            ],
          ),
        );
    return showModalBottomSheet<WdeScanOptions>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row<WdeTurnMode>('Kiểu trang', WdeTurnMode.values, mode,
                  (v) => v.label, (v) => set(() => mode = v)),
              if (continuous) ...[
                row<int>('Số chương', const [10, 50, 200, 0], count,
                    (v) => v == 0 ? 'Hết' : '$v', (v) => set(() => count = v)),
                row<int>('Hẹn giờ dừng', const [10, 20, 30, 60, 0], minutes,
                    (v) => v == 0 ? 'Không' : "$v'",
                    (v) => set(() => minutes = v)),
              ],
              row<int>('Nghỉ giữa mỗi màn', const [300, 500, 1000, 2000],
                  delay, (v) => '${v / 1000}s', (v) => set(() => delay = v)),
              FilledButton(
                onPressed: () => Navigator.pop(
                    ctx,
                    WdeScanOptions(
                        mode: mode,
                        chapters: count,
                        maxMinutes: minutes,
                        delayMs: delay)),
                child: const Text('Bắt đầu quét'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickNextButton() async {
    setState(() => _menuOpen = false);
    await _web?.evaluateJavascript(source: kPickNextButtonJs);
    _session.say('Chạm vào nút "chương sau" trên trang');
  }

  Future<void> _save() async {
    if (_session.chapters.isEmpty) {
      _session.say('Chưa quét được chương nào');
      return;
    }
    final name = TextEditingController(text: _session.bookTitle);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Lưu ${_session.chapters.length} chương'),
        content: TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Tên sách'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, name.text.trim()),
              child: const Text('Lưu')),
        ],
      ),
    );
    if (title == null) return;
    final ok = await widget.controller.saveScannedBook(
      title.isEmpty ? 'Truyện quét web' : title,
      _session.lastUrl,
      List.of(_session.chapters),
    );
    if (ok) await _session.clear();
    _session.say(ok ? 'Đã lưu vào Thư viện' : 'Lưu thất bại');
  }

  /// Ẩn menu, quảng cáo và phóng chữ để đọc / quét dễ hơn.
  Future<void> _toggleReaderMode() async {
    _readerMode = !_readerMode;
    if (!_readerMode) {
      await _web?.reload();
    } else {
      await _web?.injectCSSCode(
          source: 'header,footer,nav,aside,iframe,ins{display:none!important}'
              'body{background:#f4ecd8!important;color:#222!important}'
              'p,.chapter-c,#chapter-content{font-size:20px!important;'
              'line-height:1.7!important}');
    }
    setState(() => _menuOpen = false);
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

  Widget _action(String label, IconData icon, Color color, VoidCallback onTap) {
    final neo = context.neo;
    final surface = Theme.of(context).colorScheme.surface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: neo.inkBorder),
              ),
              child: Text(label, style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 8),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: surface,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
                boxShadow: [
                  BoxShadow(color: neo.hardShadow, offset: const Offset(2, 2)),
                ],
              ),
              child: Icon(icon, color: color, size: 22),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_session.busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _session.say('Đang quét, bấm tạm dừng trước khi thoát');
      },
      child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () async {
                    if (await _web?.canGoBack() ?? false) {
                      await _web?.goBack();
                    } else if (context.mounted) {
                      Navigator.pop(context);
                    }
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    onSubmitted: _open,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => _web?.reload(),
                ),
              ],
            ),
            if (_session.status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(_session.status,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12)),
              ),
            // Nút nằm ngoài vùng chụp của WebView nên không lọt vào chữ quét
            Expanded(
              child: Stack(
                children: [
                  InAppWebView(
                    initialUrlRequest:
                        URLRequest(url: WebUri(widget.initialUrl)),
                    onWebViewCreated: (c) {
                      _web = c;
                      _session.web = c;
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
                    },
                  ),
                  Positioned(
                    right: 12,
                    bottom: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (_menuOpen) ...[
                          _action('Quét', Icons.auto_awesome_rounded,
                              Colors.blue,
                              () => _startScan(continuous: false)),
                          _action('Quét tiếp', Icons.library_add_rounded,
                              Colors.amber,
                              () => _startScan(continuous: true)),
                          _action('Lưu (${_session.chapters.length})',
                              Icons.save_rounded, Colors.black87, () {
                            setState(() => _menuOpen = false);
                            _save();
                          }),
                          _action('Chọn nút', Icons.ads_click_rounded,
                              Colors.green, _pickNextButton),
                          _action('Đọc web', Icons.menu_book_rounded,
                              Colors.blue, _toggleReaderMode),
                          _action('Thoát', Icons.close_rounded, Colors.red,
                              () => Navigator.pop(context)),
                        ],
                        FloatingActionButton(
                          onPressed: () {
                            if (_session.busy) {
                              _session.stop();
                            } else {
                              setState(() => _menuOpen = !_menuOpen);
                            }
                          },
                          child: Icon(_session.busy
                              ? Icons.pause_rounded
                              : Icons.adjust_rounded),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
