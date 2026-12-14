import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../ui/widgets/neo_controls.dart';
import 'ext_store.dart';
import 'ext_widgets.dart';

/// Đọc online trên nền giấy; nhớ chương đang đọc.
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

  @override
  void initState() {
    super.initState();
    _load();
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

  @override
  Widget build(BuildContext context) {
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
                            padding: widget.ext.isComic
                                ? EdgeInsets.zero
                                : const EdgeInsets.fromLTRB(18, 6, 18, 24),
                            itemCount: content.length,
                            itemBuilder: (context, i) => widget.ext.isComic
                                ? Image.network(
                                    content[i],
                                    fit: BoxFit.fitWidth,
                                    headers: {'Referer': '${widget.ext.source}/'},
                                    errorBuilder: (_, __, ___) => const Padding(
                                      padding: EdgeInsets.all(30),
                                      child: Icon(Icons.broken_image_rounded, color: _ink),
                                    ),
                                  )
                                : Padding(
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
                    if (!widget.ext.isComic) ...[
                      button(Icons.text_decrease_rounded, () => _size(-2)),
                      button(Icons.text_increase_rounded, () => _size(2)),
                    ],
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
