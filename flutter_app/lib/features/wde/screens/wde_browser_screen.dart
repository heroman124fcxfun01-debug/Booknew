import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../../../services/background_keeper.dart';
import '../../../theme/app_theme.dart';
import '../data/wde_scan_text.dart';
import '../models/wde_models.dart';
import '../state/wde_controller.dart';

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
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  final List<WdeScrapedChapter> _chapters = [];
  String _bookTitle = '';
  bool _menuOpen = false;
  bool _busy = false;
  bool _stop = false;
  bool _readerMode = false;
  String _status = '';

  @override
  void dispose() {
    _stop = true;
    _recognizer.close();
    _url.dispose();
    super.dispose();
  }

  void _say(String message) {
    if (mounted) setState(() => _status = message);
  }

  Future<int> _js(String source) async {
    final value = await _web?.evaluateJavascript(source: source);
    return value is num ? value.round() : 0;
  }

  Future<List<String>> _ocrScreen() async {
    final bytes = await _web?.takeScreenshot();
    if (bytes == null) return const [];
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/wde_ocr.png');
    await file.writeAsBytes(bytes, flush: true);
    final result =
        await _recognizer.processImage(InputImage.fromFilePath(file.path));
    final lines = [for (final b in result.blocks) ...b.lines]
      ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));
    return [for (final l in lines) l.text];
  }

  /// Cuộn từ đầu đến cuối trang, mỗi màn hình quét một lần.
  Future<bool> _scanPage() async {
    final lines = <String>[];
    await _js('window.scrollTo(0,0); 0');
    for (var i = 0; i < 80 && !_stop && mounted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 450));
      appendScreen(lines, await _ocrScreen());
      _say('Đang quét chương ${_chapters.length + 1} · màn ${i + 1}');
      final before = await _js('window.scrollY');
      // Cuộn 75% màn hình để còn phần chồng, không sót dòng
      await _js('window.scrollBy(0, window.innerHeight * 0.75); 0');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (await _js('window.scrollY') <= before + 2) break;
    }
    final paragraphs = linesToParagraphs(lines);
    if (paragraphs.isEmpty) return false;
    final title = (await _web?.getTitle())?.trim() ?? '';
    if (_bookTitle.isEmpty) _bookTitle = title.split(RegExp(r'[-–|]')).first.trim();
    _chapters.add(WdeScrapedChapter(
      index: _chapters.length,
      title: paragraphs.first.length < 90
          ? paragraphs.first
          : 'Chương ${_chapters.length + 1}',
      paragraphs: paragraphs,
    ));
    return true;
  }

  Future<void> _scan({required bool continuous}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _stop = false;
      _menuOpen = false;
    });
    await BackgroundKeeper.set('wde_ocr', true);
    try {
      while (!_stop && mounted) {
        if (!await _scanPage()) {
          _say('Không đọc được chữ trên trang này');
          break;
        }
        _say('Đã quét ${_chapters.length} chương');
        if (!continuous || _stop) break;
        final before = (await _web?.getUrl())?.toString();
        final found = await _web?.evaluateJavascript(source: kClickNextChapterJs);
        if (found != true) {
          _say('Đã quét ${_chapters.length} chương · không thấy nút sang chương');
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        for (var i = 0; i < 30 && (await _web?.isLoading() ?? false); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        if ((await _web?.getUrl())?.toString() == before) {
          _say('Đã quét ${_chapters.length} chương · trang không đổi');
          break;
        }
      }
    } catch (e) {
      _say('Lỗi quét: $e');
    } finally {
      await BackgroundKeeper.set('wde_ocr', false);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_chapters.isEmpty) {
      _say('Chưa quét được chương nào');
      return;
    }
    final name = TextEditingController(text: _bookTitle);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Lưu ${_chapters.length} chương'),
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
      _url.text,
      List.of(_chapters),
    );
    if (ok) {
      _chapters.clear();
      _bookTitle = '';
    }
    _say(ok ? 'Đã lưu vào Thư viện' : 'Lưu thất bại');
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
    return Scaffold(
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
            if (_status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Text(_status, style: const TextStyle(fontSize: 12)),
              ),
            // Nút nằm ngoài vùng chụp của WebView nên không lọt vào chữ quét
            Expanded(
              child: Stack(
                children: [
                  InAppWebView(
                    initialUrlRequest:
                        URLRequest(url: WebUri(widget.initialUrl)),
                    onWebViewCreated: (c) => _web = c,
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
                              Colors.blue, () => _scan(continuous: false)),
                          _action('Quét tiếp', Icons.library_add_rounded,
                              Colors.amber, () => _scan(continuous: true)),
                          _action('Lưu (${_chapters.length})',
                              Icons.save_rounded, Colors.black87, () {
                            setState(() => _menuOpen = false);
                            _save();
                          }),
                          _action('Đọc web', Icons.menu_book_rounded,
                              Colors.blue, _toggleReaderMode),
                          _action('Thoát', Icons.close_rounded, Colors.red,
                              () => Navigator.pop(context)),
                        ],
                        FloatingActionButton(
                          onPressed: () {
                            if (_busy) {
                              _stop = true;
                              _say('Đang dừng…');
                            } else {
                              setState(() => _menuOpen = !_menuOpen);
                            }
                          },
                          child: Icon(_busy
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
    );
  }
}
