import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../extensions/widgets/ext_reader_options.dart';
import '../../extensions/state/ext_store.dart';
import '../../library/data/comic_archive.dart';

/// Đọc truyện tranh nhập vào máy (CBZ / CBR kiểu ZIP / ZIP ảnh), tràn màn hình:
/// cuộn dọc hoặc lật ngang, chạm để hiện/ẩn thanh trên.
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
  static const _modeKey = 'comic_horizontal';
  static const _center = ValueKey('comic_start');

  InputFileStream? _input;
  List<ArchiveFile> _pages = const [];
  List<({String title, int page})> _toc = const [];
  PageController? _controller;
  String? _error;
  int _index = 0;

  /// Trang đặt ở đầu danh sách cuộn dọc khi mở.
  int _start = 0;
  bool _horizontal = false;
  bool _bars = true;
  final Map<int, GlobalKey> _keys = {};

  String get _prefKey => 'comic_page_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _load();
  }

  Future<void> _load() async {
    try {
      final comic = await openComic(widget.path);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) {
        await comic.input.close();
        return;
      }
      setState(() {
        _input = comic.input;
        _pages = comic.pages;
        _toc = comic.toc;
        _horizontal = prefs.getBool(_modeKey) ?? false;
        _index = (prefs.getInt(_prefKey) ?? 0).clamp(0, _pages.length - 1).toInt();
        _start = _index;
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
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _controller?.dispose();
    _input?.close();
    super.dispose();
  }

  Future<void> _remember(int i) async {
    if (i == _index) return;
    setState(() => _index = i);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefKey, i);
  }

  /// Trang nào đang nằm giữa màn hình khi cuộn dọc.
  void _findCurrent() {
    final middle = MediaQuery.sizeOf(context).height / 2;
    for (final e in _keys.entries) {
      final box = e.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= middle && top + box.size.height > middle) {
        _remember(e.key);
        return;
      }
    }
  }

  Future<void> _toggleMode() async {
    setState(() {
      _horizontal = !_horizontal;
      _start = _index;
      _keys.clear();
      _controller?.dispose();
      _controller = PageController(initialPage: _index);
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_modeKey, _horizontal);
  }

  Future<void> _openToc() async {
    var current = 0;
    for (var i = 0; i < _toc.length; i++) {
      if (_toc[i].page <= _index) current = i;
    }
    final picked = await showExtToc(
        context, [for (final c in _toc) ExtChapter(c.title, '')], current);
    if (picked == null || !mounted) return;
    await _remember(_toc[picked].page);
    setState(() {
      _start = _index;
      _keys.clear();
      _controller?.dispose();
      _controller = PageController(initialPage: _index);
    });
  }

  Uint8List _bytes(int i) => _pages[i].content as Uint8List;

  Widget _strip(int i) {
    final width = MediaQuery.sizeOf(context).width;
    return KeyedSubtree(
      key: _keys.putIfAbsent(i, GlobalKey.new),
      child: Image.memory(
        _bytes(i),
        width: width,
        fit: BoxFit.fitWidth,
        cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).round(),
        gaplessPlayback: true,
        // Giữ chỗ trong lúc giải mã để danh sách không dựng hết mọi trang.
        frameBuilder: (_, child, frame, sync) =>
            sync || frame != null ? child : const SizedBox(height: 420),
        errorBuilder: (_, __, ___) => const SizedBox(
          height: 220,
          child: Center(
              child: Text('Trang ảnh bị hỏng',
                  style: TextStyle(color: Colors.white70))),
        ),
      ),
    );
  }

  Widget _vertical() => NotificationListener<ScrollEndNotification>(
        onNotification: (_) {
          _findCurrent();
          return false;
        },
        // Dựng từ trang đang đọc: lên trên là trang trước, xuống là trang sau.
        child: CustomScrollView(
          key: ValueKey(_start),
          center: _center,
          slivers: [
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => _strip(_start - 1 - i),
                childCount: _start,
              ),
            ),
            SliverList(
              key: _center,
              delegate: SliverChildBuilderDelegate(
                (_, i) => _strip(_start + i),
                childCount: _pages.length - _start,
              ),
            ),
          ],
        ),
      );

  Widget _sideways() => PageView.builder(
        // Đổi bộ điều khiển khi nhảy chương thì dựng lại từ trang mới.
        key: ObjectKey(_controller),
        controller: _controller,
        itemCount: _pages.length,
        onPageChanged: _remember,
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 4,
          child: Center(
            child: Image.memory(
              _bytes(i),
              gaplessPlayback: true,
              // Đủ nét khi phóng to, ảnh quét cỡ lớn không chiếm hết RAM.
              cacheWidth: (MediaQuery.sizeOf(context).width *
                      MediaQuery.devicePixelRatioOf(context) *
                      2)
                  .round(),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ),
            )
          else if (_controller == null)
            const Center(child: CircularProgressIndicator())
          else
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _bars = !_bars),
              child: _horizontal ? _sideways() : _vertical(),
            ),
          if (_bars || _error != null)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ColoredBox(
                color: const Color(0xCC000000),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Text(widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800)),
                      ),
                      if (_pages.isNotEmpty)
                        Text('${_index + 1}/${_pages.length}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      if (_toc.length > 1)
                        IconButton(
                          tooltip: 'Mục lục',
                          icon: const Icon(Icons.format_list_bulleted_rounded),
                          color: Colors.white,
                          onPressed: _openToc,
                        ),
                      IconButton(
                        tooltip:
                            _horizontal ? 'Đổi sang cuộn dọc' : 'Đổi sang lật ngang',
                        icon: Icon(_horizontal
                            ? Icons.swap_vert_rounded
                            : Icons.swap_horiz_rounded),
                        color: Colors.white,
                        onPressed: _toggleMode,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
