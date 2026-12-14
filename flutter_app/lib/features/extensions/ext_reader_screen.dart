import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/widgets/neo_controls.dart';
import 'ext_store.dart';
import 'ext_widgets.dart';

/// Đọc online: truyện chữ trên nền giấy, truyện tranh nền đen tràn màn hình.
/// Nhớ chương đang đọc.
class ExtReaderScreen extends StatefulWidget {
  const ExtReaderScreen({
    super.key,
    required this.ext,
    required this.item,
    required this.chapters,
    required this.start,
  });

  final ExtInfo ext;
  final ExtItem item;
  final List<ExtChapter> chapters;
  final int start;

  @override
  State<ExtReaderScreen> createState() => _ExtReaderScreenState();
}

class _ExtReaderScreenState extends State<ExtReaderScreen> {
  static const _ink = Color(0xFF2B2118);
  final store = ExtStore.instance;
  late int _index = widget.start;
  List<String>? _content;
  String? _error;
  int _request = 0;

  /// Truyện tranh: chạm màn hình để hiện/ẩn thanh nút.
  bool _bars = true;
  int _retry = 0;

  @override
  void initState() {
    super.initState();
    if (widget.ext.isComic) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    _load();
  }

  @override
  void dispose() {
    if (widget.ext.isComic) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _content = null;
      _error = null;
    });
    widget.item.chapterIndex = _index;
    widget.item.openedAt = DateTime.now().millisecondsSinceEpoch;
    if (store.shelf.containsKey(widget.item.key)) store.saveShelf();
    try {
      final chapter = widget.chapters[_index];
      final content = widget.ext.isComic
          ? await store.chapterImages(widget.ext, chapter)
          : await store.chapterText(widget.ext, chapter);
      if (mounted && request == _request) setState(() => _content = content);
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    }
  }

  void _go(int index) {
    _index = index;
    _load();
  }

  void _size(double delta) {
    setState(() => store.fontSize = math.min(48, math.max(13, store.fontSize + delta)));
    store.saveShelf();
  }

  // ------------------------------------------------------------ truyện tranh

  Widget _comicPages(BuildContext context) {
    final content = _content;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 12),
              NeoBlockButton(text: 'Thử lại', onTap: _load),
            ],
          ),
        ),
      );
    }
    if (content == null) return const Center(child: CircularProgressIndicator());
    final size = MediaQuery.sizeOf(context);
    final pixels = (size.width * MediaQuery.devicePixelRatioOf(context)).round();
    final last = _index >= widget.chapters.length - 1;
    return ListView.builder(
      key: ValueKey(_index),
      padding: EdgeInsets.zero,
      // Tải trước vài màn hình để lướt không phải chờ.
      cacheExtent: size.height * 3,
      itemCount: content.length + 1,
      itemBuilder: (context, i) {
        if (i == content.length) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
            child: NeoBlockButton(
              text: last ? 'Hết truyện' : 'Chương sau',
              enabled: !last,
              onTap: () => _go(_index + 1),
            ),
          );
        }
        return Image.network(
          content[i],
          key: ValueKey('${content[i]}#$_retry'),
          width: size.width,
          fit: BoxFit.fitWidth,
          cacheWidth: pixels,
          headers: {'Referer': '${widget.ext.source}/'},
          frameBuilder: (_, child, frame, sync) => sync || frame != null
              ? child
              : const SizedBox(
                  height: 420,
                  child: Center(child: CircularProgressIndicator())),
          errorBuilder: (_, __, ___) => SizedBox(
            height: 220,
            child: Center(
              child: IconButton(
                tooltip: 'Tải lại ảnh',
                icon: const Icon(Icons.refresh_rounded,
                    color: Colors.white, size: 34),
                onPressed: () => setState(() => _retry++),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _comic(BuildContext context) {
    const shade = Color(0xCC000000);
    Widget button(IconData icon, VoidCallback? onTap) => IconButton(
          icon: Icon(icon, size: 30),
          color: Colors.white,
          disabledColor: Colors.white30,
          onPressed: onTap,
        );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _bars = !_bars),
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (n) {
                if (_bars && n.dragDetails != null) {
                  setState(() => _bars = false);
                }
                return false;
              },
              child: _comicPages(context),
            ),
          ),
          if (_bars) ...[
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: ColoredBox(
                color: shade,
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      button(Icons.arrow_back_rounded,
                          () => Navigator.of(context).pop()),
                      Expanded(
                        child: Text(widget.chapters[_index].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ColoredBox(
                color: shade,
                child: SafeArea(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      button(Icons.skip_previous_rounded,
                          _index > 0 ? () => _go(_index - 1) : null),
                      Text('${_index + 1}/${widget.chapters.length}',
                          style: const TextStyle(color: Colors.white)),
                      button(
                          Icons.skip_next_rounded,
                          _index < widget.chapters.length - 1
                              ? () => _go(_index + 1)
                              : null),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // -------------------------------------------------------------- truyện chữ

  @override
  Widget build(BuildContext context) {
    if (widget.ext.isComic) return _comic(context);
    final content = _content;
    Widget button(IconData icon, VoidCallback onTap, {bool enabled = true}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: NeoBlockButton(icon: icon, height: 42, enabled: enabled, onTap: onTap),
          ),
        );
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF1E6CE),
          image: DecorationImage(image: AssetImage('assets/paper/old.jpg'), fit: BoxFit.cover),
        ),
        child: SafeArea(
          child: Column(
            children: [
              DefaultTextStyle.merge(
                style: const TextStyle(color: _ink),
                child: ExtHeader(title: widget.chapters[_index].title),
              ),
              Expanded(
                child: _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _ink)),
                              const SizedBox(height: 12),
                              NeoBlockButton(text: 'Thử lại', onTap: _load),
                            ],
                          ),
                        ),
                      )
                    : content == null
                        ? const Center(child: CircularProgressIndicator())
                        : ListView.builder(
                            key: ValueKey(_index),
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
                            itemCount: content.length,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                content[i],
                                style: TextStyle(
                                  fontFamily: 'Literata',
                                  fontSize: store.fontSize,
                                  height: 1.55,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 9, 10),
                child: Row(
                  children: [
                    button(Icons.skip_previous_rounded, () => _go(_index - 1),
                        enabled: _index > 0),
                    button(Icons.text_decrease_rounded, () => _size(-2)),
                    button(Icons.text_increase_rounded, () => _size(2)),
                    button(Icons.skip_next_rounded, () => _go(_index + 1),
                        enabled: _index < widget.chapters.length - 1),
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
