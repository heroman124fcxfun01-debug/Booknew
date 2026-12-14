import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Đọc truyện tranh CBZ (và CBR thực chất là ZIP): lật từng trang ảnh.
class ComicReaderView extends StatefulWidget {
  const ComicReaderView({
    super.key,
    required this.path,
    required this.title,
    required this.bookId,
  });

  final String path;
  final String title;
  final String bookId;

  @override
  State<ComicReaderView> createState() => _ComicReaderViewState();
}

class _ComicReaderViewState extends State<ComicReaderView> {
  List<ArchiveFile> _pages = const [];
  PageController? _controller;
  String? _error;
  int _index = 0;

  String get _prefKey => 'comic_page_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Sắp xếp "trang2" đứng trước "trang10".
  static String _naturalKey(String name) => name.toLowerCase().replaceAllMapped(
      RegExp(r'\d+'), (m) => m[0]!.padLeft(8, '0'));

  Future<void> _load() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      if (bytes.length > 4 && String.fromCharCodes(bytes.take(4)) == 'Rar!') {
        throw const FormatException(
            'Tệp CBR nén kiểu RAR chưa đọc được. Hãy đổi sang CBZ (ZIP).');
      }
      final pages = ZipDecoder()
          .decodeBytes(bytes)
          .where((f) =>
              f.isFile &&
              RegExp(r'\.(jpe?g|png|webp|gif|bmp)$', caseSensitive: false)
                  .hasMatch(f.name) &&
              !f.name.contains('__MACOSX'))
          .toList()
        ..sort((a, b) => _naturalKey(a.name).compareTo(_naturalKey(b.name)));
      if (pages.isEmpty) {
        throw const FormatException('Không thấy trang ảnh nào trong tệp.');
      }
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _index = (prefs.getInt(_prefKey) ?? 0).clamp(0, pages.length - 1);
        _controller = PageController(initialPage: _index);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            e is FormatException ? e.message : 'Không mở được truyện: $e');
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _pages.isEmpty
              ? widget.title
              : '${widget.title} · ${_index + 1}/${_pages.length}',
          style: const TextStyle(fontSize: 13),
        ),
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ),
            )
          : _controller == null
              ? const Center(child: CircularProgressIndicator())
              : PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) async {
                    setState(() => _index = i);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt(_prefKey, i);
                  },
                  itemBuilder: (_, i) => InteractiveViewer(
                    maxScale: 4,
                    child: Center(
                      child: Image.memory(
                        _pages[i].content as Uint8List,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
    );
  }
}
