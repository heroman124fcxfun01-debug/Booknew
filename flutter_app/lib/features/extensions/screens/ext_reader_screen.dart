import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../../core/widgets/overlay_icon_button.dart';
import '../../reader/services/translation_service.dart';
import '../../reader/utils/reader_paginator.dart';
import '../../reader/widgets/reader_page_turn_engine.dart';
import '../data/ext_comic_translate.dart';
import '../widgets/ext_reader_options.dart';
import '../state/ext_store.dart';
import '../widgets/ext_widgets.dart';

/// Đọc online: truyện chữ trên nền giấy (cuộn dọc hoặc lướt ngang), truyện
/// tranh nền đen tràn màn hình. Cả hai có mục lục và dịch đè.
class ExtReaderScreen extends StatefulWidget {
  const ExtReaderScreen({
    super.key,
    required this.ext,
    required this.item,
    required this.chapters,
    required this.start,
    this.loader,
  });

  final ExtInfo ext;
  final ExtItem item;
  final List<ExtChapter> chapters;
  final int start;

  /// Mục lục đang tải dần: đọc gần hết phần đã có thì tự tải thêm ngầm.
  final ExtTocLoader? loader;

  @override
  State<ExtReaderScreen> createState() => _ExtReaderScreenState();
}

class _ExtReaderScreenState extends State<ExtReaderScreen> {
  final store = ExtStore.instance;
  late final _settings = ExtReaderSettings.fromMap(store.readerPrefs);
  late int _index = widget.start;
  late List<ExtChapter> _chapters = widget.chapters;
  bool _tocLoading = false;
  List<String>? _content;
  String? _error;
  int _request = 0;

  /// Truyện tranh: chạm màn hình để hiện/ẩn thanh nút.
  bool _bars = true;
  Timer? _autoHide;
  int _retry = 0;
  ComicTranslator? _comicTranslator;
  bool _comicTranslate = false;

  // Dịch đè truyện chữ.
  bool _translate = false;
  BookTranslator? _translator;
  List<String>? _translated;
  String? _translatedTitle;
  String? _status;
  int _translateRun = 0;

  // Lướt ngang.
  List<ReaderPageData> _pages = const [];
  String _layout = '';
  int _page = 0;
  bool _openAtEnd = false;

  bool get _comic => widget.ext.isComic;
  bool get _hasPrev => _index > 0;
  bool get _hasNext =>
      _index < _chapters.length - 1 ||
      (widget.loader != null && !widget.loader!.done);

  @override
  void initState() {
    super.initState();
    if (_comic) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _autoHide = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _bars = false);
      });
    }
    _load();
  }

  @override
  void dispose() {
    if (_comic) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _autoHide?.cancel();
    _translator?.close();
    _comicTranslator?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    _translateRun++;
    setState(() {
      _content = null;
      _translated = null;
      _translatedTitle = null;
      _status = null;
      _error = null;
      _page = 0;
      _layout = '';
    });
    widget.item.chapterIndex = _index;
    widget.item.openedAt = DateTime.now().millisecondsSinceEpoch;
    if (store.shelf.containsKey(widget.item.key)) store.saveShelf();
    try {
      final chapter = _chapters[_index];
      final content = _comic
          ? await store.chapterImages(widget.ext, chapter)
          : await store.chapterText(widget.ext, chapter);
      if (!mounted || request != _request) return;
      setState(() => _content = content);
      _topUpToc();
      // Gửi trước yêu cầu cho các chương sau để sang chương là có ngay.
      unawaited(store.prefetch(
          widget.ext,
          [
            for (final c
                in _chapters.skip(_index + 1).take(widget.ext.threads))
              c.url,
          ],
          stop: () => !mounted || request != _request));
      if (!_comic && _translate) _runTranslate();
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = '$e');
    }
  }

  /// Đọc gần hết mục lục đã tải thì tải ngầm thêm 10 chương nữa.
  void _topUpToc() {
    final loader = widget.loader;
    if (loader == null || loader.done || _tocLoading) return;
    if (_index + 10 < _chapters.length) return;
    _tocLoading = true;
    loader.loadUntil(_chapters.length + 10, stop: () => !mounted).then((_) {
      _tocLoading = false;
      if (mounted) setState(() => _chapters = List.of(loader.chapters));
    }, onError: (_) => _tocLoading = false);
  }

  void _go(int index, {bool atEnd = false}) {
    if (index < 0) return;
    final loader = widget.loader;
    if (index >= _chapters.length && loader != null && !loader.done) {
      // Chương kế chưa có trong mục lục: tải thêm rồi mới sang.
      loader.loadUntil(index + 1).then((_) {
        if (!mounted) return;
        setState(() => _chapters = List.of(loader.chapters));
        _go(index, atEnd: atEnd);
      });
      return;
    }
    if (index >= _chapters.length) return;
    _index = index;
    _openAtEnd = atEnd;
    _load();
  }

  Future<void> _openToc() async {
    final picked = await showExtToc(context, _chapters, _index);
    if (picked != null && mounted && picked != _index) _go(picked);
  }

  void _size(double delta) {
    setState(() =>
        store.fontSize = math.min(48, math.max(13, store.fontSize + delta)));
    store.saveShelf();
  }

  // --------------------------------------------------------------- dịch đè

  void _toggleTextTranslate() {
    _translateRun++;
    setState(() {
      _translate = !_translate;
      _translated = null;
      _translatedTitle = null;
      _status = null;
      _layout = '';
    });
    if (_translate) _runTranslate();
  }

  Future<void> _runTranslate() async {
    final content = _content;
    if (content == null) return;
    final run = ++_translateRun;
    final translator = _translator ??= BookTranslator(
      extBookId(widget.item),
      source: widget.ext.type == 'chinese_novel' ? 'zh' : null,
    );
    bool stale() => !mounted || run != _translateRun;
    setState(() => _status = 'Đang dịch… (lần đầu phải tải gói dịch)');
    final out = List<String>.of(content);
    var changed = false;
    try {
      final title =
          await translator.translate(_chapters[_index].title, 'vi');
      if (stale()) return;
      setState(() => _translatedTitle = title);
      for (var i = 0; i < content.length; i++) {
        out[i] = await translator.translate(content[i], 'vi');
        if (stale()) return;
        changed = changed || out[i] != content[i];
        // Cập nhật theo đợt để trang không nhảy liên tục.
        if (i == 5 || i % 15 == 14 || i == content.length - 1) {
          setState(() {
            _translated = List.of(out);
            _status = 'Đang dịch ${i + 1}/${content.length}';
          });
        }
      }
      setState(() => _status = null);
      if (!changed) extToast(context, 'Chương này đã là tiếng Việt.');
      await translator.save();
    } catch (e) {
      if (stale()) return;
      extToast(context, 'Không dịch được: $e');
      _toggleTextTranslate();
    }
  }

  void _toggleComicTranslate() {
    if (_comicTranslate) {
      setState(() => _comicTranslate = false);
      return;
    }
    showNeoMenu(context, [
      for (final source in ComicSource.values)
        NeoMenuItem('Truyện gốc ${source.label}', Icons.translate_rounded, () {
          if (_comicTranslator?.source != source) {
            _comicTranslator?.close();
            _comicTranslator =
                ComicTranslator(source, extBookId(widget.item));
          }
          setState(() => _comicTranslate = true);
        }),
    ]);
  }

  // ---------------------------------------------------------------- chung

  Widget _round(IconData icon, VoidCallback onTap,
          {bool enabled = true, bool highlighted = false}) =>
      NeoCircleIconButton(
        size: 34,
        enabled: enabled,
        highlighted: highlighted,
        onTap: onTap,
        child: Icon(icon, size: 18),
      );

  Widget _failed(Color color) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center, style: TextStyle(color: color)),
              const SizedBox(height: 12),
              NeoBlockButton(text: 'Thử lại', onTap: _load),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) =>
      _comic ? _comicScreen(context) : _textScreen(context);

  // ------------------------------------------------------------ truyện tranh

  Widget _comicPages(BuildContext context) {
    final content = _content;
    if (_error != null) return _failed(Colors.white);
    if (content == null) return const Center(child: CircularProgressIndicator());
    final size = MediaQuery.sizeOf(context);
    final pixels = (size.width * MediaQuery.devicePixelRatioOf(context)).round();
    final translator = _comicTranslate ? _comicTranslator : null;
    return ListView.builder(
      key: ValueKey(_index),
      padding: EdgeInsets.zero,
      // Tải trước vài màn hình để lướt không phải chờ.
      cacheExtent: size.height * (translator == null ? 3 : 1),
      itemCount: content.length + 1,
      itemBuilder: (context, i) {
        if (i == content.length) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 80),
            child: NeoBlockButton(
              text: _hasNext ? 'Chương sau' : 'Hết truyện',
              enabled: _hasNext,
              onTap: () => _go(_index + 1),
            ),
          );
        }
        if (translator != null) {
          return ExtTranslatedPage(
            translator: translator,
            url: content[i],
            referer: widget.ext.source,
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
              child: OverlayIconButton(
                tooltip: 'Tải lại ảnh',
                icon: Icons.refresh_rounded,
                onTap: () => setState(() => _retry++),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _comicScreen(BuildContext context) {
    const shade = Color(0xCC000000);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _autoHide?.cancel();
              setState(() => _bars = !_bars);
            },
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
                      OverlayIconButton(
                        tooltip: 'Quay lại',
                        icon: Icons.arrow_back_rounded,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Text(_chapters[_index].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800)),
                      ),
                      Text('${_index + 1}/${_chapters.length}',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                      const SizedBox(width: 14),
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _round(Icons.skip_previous_rounded,
                            () => _go(_index - 1),
                            enabled: _hasPrev),
                        _round(Icons.format_list_bulleted_rounded, _openToc),
                        _round(Icons.translate_rounded, _toggleComicTranslate,
                            highlighted: _comicTranslate),
                        _round(
                            Icons.skip_next_rounded, () => _go(_index + 1),
                            enabled: _hasNext),
                      ],
                    ),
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

  TextStyle get _bodyStyle => TextStyle(
        fontFamily: _settings.font.fontFamily,
        fontSize: store.fontSize,
        height: 1.55,
        color: _settings.paper.textColor,
      );

  TextStyle get _titleStyle => _bodyStyle.copyWith(
      fontSize: store.fontSize + 3, fontWeight: FontWeight.w800);

  TextAlign get _align =>
      _settings.justify ? TextAlign.justify : TextAlign.start;

  String get _title => _translatedTitle ?? _chapters[_index].title;

  Widget _vertical(List<String> lines) => ListView.builder(
        key: ValueKey(_index),
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
        itemCount: lines.length,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(lines[i], textAlign: _align, style: _bodyStyle),
        ),
      );

  Widget _horizontal(List<String> lines) =>
      LayoutBuilder(builder: (context, box) {
        final layout = '$_index|${identityHashCode(lines)}|${box.maxWidth}|'
            '${box.maxHeight}|${store.fontSize}|${_settings.font.name}|$_title';
        if (layout != _layout) {
          _layout = layout;
          _pages = ReaderLinePaginator.paginateChapter(
            chapterTitle: _title,
            paragraphs: lines,
            maxWidth: box.maxWidth - 36,
            maxHeight: box.maxHeight - 40,
            bodyStyle: _bodyStyle,
            titleStyle: _titleStyle,
            paragraphSpacing: 12,
            firstLineIndent: false,
          );
          if (_openAtEnd) {
            _page = _pages.length - 1;
            _openAtEnd = false;
          }
        }
        if (_pages.isEmpty) return const SizedBox.shrink();
        _page = _page.clamp(0, _pages.length - 1).toInt();
        return ReaderPageTurnEngine(
          key: ValueKey(_index),
          currentPage: _page,
          totalPages: _pages.length,
          effect: _settings.effect,
          turnDurationMs: 340,
          paperColor: _settings.paper.background,
          isDarkPaper: _settings.paper.isDark,
          canGoPrev: _page > 0 || _hasPrev,
          canGoNext: _page + 1 < _pages.length || _hasNext,
          onGoPrev: () {
            if (_page > 0) {
              setState(() => _page--);
            } else {
              _go(_index - 1, atEnd: true);
            }
          },
          onGoNext: () {
            if (_page + 1 < _pages.length) {
              setState(() => _page++);
            } else {
              _go(_index + 1);
            }
          },
          onToggleHud: () {},
          pageBuilder: _buildPage,
        );
      });

  Widget _buildPage(int index) {
    final i = index.clamp(0, _pages.length - 1).toInt();
    return Container(
      decoration: _settings.decoration,
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final s in _pages[i].slices)
                    Padding(
                      padding: EdgeInsets.only(
                          bottom: s.isChapterTitle ? 16.8 : 12),
                      // RichText để cỡ chữ khớp với lúc chia trang.
                      child: RichText(
                        textAlign: s.isChapterTitle ? TextAlign.start : _align,
                        text: TextSpan(
                            text: s.text,
                            style: s.isChapterTitle ? _titleStyle : _bodyStyle),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Text('${i + 1}/${_pages.length}',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11, color: _settings.paper.mutedColor)),
        ],
      ),
    );
  }

  Widget _textScreen(BuildContext context) {
    final content = _content;
    final lines = _translate ? (_translated ?? content) : content;
    final ink = _settings.paper.textColor;
    return Scaffold(
      body: Container(
        decoration: _settings.decoration,
        child: SafeArea(
          child: Column(
            children: [
              DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: ExtHeader(title: _title, actions: [
                  _round(
                    Icons.add_rounded,
                    () => showExtReaderOptions(context, _settings, () {
                      setState(() => _layout = '');
                      store.readerPrefs = _settings.toMap();
                      store.saveShelf();
                    }),
                  ),
                ]),
              ),
              Expanded(
                child: _error != null
                    ? _failed(ink)
                    : lines == null
                        ? const Center(child: CircularProgressIndicator())
                        : _settings.horizontal
                            ? _horizontal(lines)
                            : _vertical(lines),
              ),
              if (_status != null)
                Text(_status!,
                    style: TextStyle(
                        fontSize: 11, color: _settings.paper.mutedColor)),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 4, 9, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _round(Icons.skip_previous_rounded, () => _go(_index - 1),
                        enabled: _hasPrev),
                    _round(Icons.text_decrease_rounded, () => _size(-2)),
                    _round(Icons.text_increase_rounded, () => _size(2)),
                    _round(Icons.translate_rounded, _toggleTextTranslate,
                        highlighted: _translate),
                    _round(Icons.format_list_bulleted_rounded, _openToc),
                    _round(Icons.skip_next_rounded, () => _go(_index + 1),
                        enabled: _hasNext),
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
