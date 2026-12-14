import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../theme/app_colors.dart';
import '../../cleanbook/models/cleanbook_models.dart';
import '../../cleanbook/screens/manual_editor_screen.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../../library/state/library_controller.dart';
import '../models/reader_models.dart';
import '../state/reader_audio_controller.dart';
import '../utils/reader_paginator.dart';
import '../widgets/reader_overlays.dart';
import '../widgets/reader_page_turn_engine.dart';

/// Complete Advanced Book Reader Screen ported from `BookReaderScreen.kt`:
/// - 11 Paper Themes + Custom Photo Background + Procedural Paper Grain
/// - Horizontal Paginated Mode (`ReaderLinePaginator` + `ReaderPageTurnEngine` 6 effects)
///   and Vertical Scroll Mode
/// - Offline `flutter_tts` Reader with Live Word-by-Word Highlighting,
///   Sleep Timer, Character Voice Casting, Pronunciation Dictionary & Ambient Sound
/// - Tap-zone lock during active TTS + floating "Về chỗ đang đọc" return pill
/// - Quick Translate (Off / Bilingual / Replace), In-Book Search (diacritic-insensitive),
///   3-Tab TOC / Bookmarks / Notes, Long-press Paragraph Menu, and direct handoff to
///   Sepia `ManualEditorScreen` for in-place editing of any Library book.
class AdvancedBookReaderScreen extends StatefulWidget {
  const AdvancedBookReaderScreen({
    super.key,
    required this.book,
    required this.libraryController,
    this.cleanbookController,
  });

  final LibraryBook book;
  final LibraryController libraryController;
  final CleanbookController? cleanbookController;

  @override
  State<AdvancedBookReaderScreen> createState() =>
      _AdvancedBookReaderScreenState();
}

class _AdvancedBookReaderScreenState extends State<AdvancedBookReaderScreen> {
  static const _uuid = Uuid();

  late LibraryBook _book;
  List<LibraryChapterContent> _chapters = const [];
  bool _loading = true;

  AdvancedReaderSettings _settings = const AdvancedReaderSettings();
  late ReaderAudioController _audioController;

  int _chapterIndex = 0;
  int _pageIndex = 0;
  bool _showHud = false;

  // Bookmarks & Notes persisted per bookId
  List<ReaderBookmarkItem> _bookmarks = [];
  List<ReaderNoteItem> _notes = [];

  // Pagination cache
  List<ReaderPageData> _pages = const [];
  Size _lastLayoutSize = Size.zero;
  int _lastPaginatedChapter = -1;
  String _lastPaginatedSig = '';

  final ScrollController _verticalScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _book = widget.book;
    _chapterIndex = widget.book.currentChapterIndex;
    _audioController = ReaderAudioController(
      bookId: widget.book.id,
      initialSettings: _settings,
      onRequestNextChapter: _handleTtsNextChapter,
      onParagraphChanged: _handleTtsParagraphChanged,
      onError: (message) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      },
    );
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final loadedSettings = await AdvancedReaderSettings.load();
    final chapters =
        await widget.libraryController.loadChaptersForBook(widget.book);
    await _loadBookAnnotations();
    if (!mounted) return;

    _settings = loadedSettings;
    _chapters = chapters.isEmpty
        ? const [
            LibraryChapterContent(
              index: 0,
              title: 'Nội dung',
              paragraphs: ['Cuốn sách này chưa có dữ liệu chương văn bản.'],
            ),
          ]
        : chapters;
    _chapterIndex = _chapterIndex.clamp(0, _chapters.length - 1);

    await _audioController.initialize();
    await _audioController.updateSettings(_settings);
    _audioController
        .updateChapterParagraphs(_chapters[_chapterIndex].paragraphs);

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadBookAnnotations() async {
    final prefs = await SharedPreferences.getInstance();
    final bmRaw = prefs.getString('reader_bm_${widget.book.id}');
    if (bmRaw != null) {
      try {
        _bookmarks = (jsonDecode(bmRaw) as List<dynamic>)
            .map((e) =>
                ReaderBookmarkItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
    final noteRaw = prefs.getString('reader_notes_${widget.book.id}');
    if (noteRaw != null) {
      try {
        _notes = (jsonDecode(noteRaw) as List<dynamic>)
            .map((e) => ReaderNoteItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
  }

  Future<void> _persistBookAnnotations() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'reader_bm_${widget.book.id}',
      jsonEncode(_bookmarks.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      'reader_notes_${widget.book.id}',
      jsonEncode(_notes.map((e) => e.toJson()).toList()),
    );
  }

  @override
  void dispose() {
    _persistReadingProgress();
    _audioController.dispose();
    _verticalScrollCtrl.dispose();
    super.dispose();
  }

  LibraryChapterContent get _currentChapter => _chapters[_chapterIndex];

  void _persistReadingProgress() {
    if (_chapters.isEmpty) return;
    final totalCh = _chapters.length;
    final pageFrac = _pages.length > 1
        ? _pageIndex / (_pages.length - 1).clamp(1, 9999)
        : 0.0;
    final overall = ((_chapterIndex + pageFrac) / totalCh).clamp(0.0, 1.0);
    widget.libraryController.updateReadingProgress(
      bookId: _book.id,
      chapterIndex: _chapterIndex,
      chapterTitle: _currentChapter.title,
      progress: overall,
    );
  }

  Future<void> _updateSettings(AdvancedReaderSettings next) async {
    setState(() {
      _settings = next;
      _lastPaginatedSig = '';
    });
    await next.save();
    await _audioController.updateSettings(next);
  }

  void _handleTtsNextChapter() {
    if (!mounted) return;
    if (_chapterIndex + 1 < _chapters.length) {
      _goToChapter(_chapterIndex + 1, autoPlayTts: true);
    } else {
      _audioController.stop();
    }
  }

  void _handleTtsParagraphChanged(int pIdx) {
    if (!mounted || !_settings.isPaginatedMode || _pages.isEmpty) return;
    final targetPage = ReaderLinePaginator.pageIndexForParagraph(_pages, pIdx);
    if (targetPage != _pageIndex) {
      setState(() => _pageIndex = targetPage);
    }
  }

  void _goToChapter(
    int nextIndex, {
    int paragraphIndex = 0,
    bool jumpToEndPage = false,
    bool autoPlayTts = false,
  }) {
    final clamped = nextIndex.clamp(0, _chapters.length - 1);
    setState(() {
      _chapterIndex = clamped;
      _lastPaginatedChapter = -1;
      _pageIndex = 0;
    });
    _audioController.updateChapterParagraphs(
      _chapters[clamped].paragraphs,
      autoPlay: autoPlayTts,
    );
    if (_verticalScrollCtrl.hasClients) {
      _verticalScrollCtrl.jumpTo(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (jumpToEndPage && _pages.isNotEmpty) {
        setState(() => _pageIndex = _pages.length - 1);
      } else if (paragraphIndex > 0 && _pages.isNotEmpty) {
        setState(() => _pageIndex =
            ReaderLinePaginator.pageIndexForParagraph(_pages, paragraphIndex));
      }
      _persistReadingProgress();
    });
  }

  void _goNextPage() {
    if (_pageIndex + 1 < _pages.length) {
      setState(() => _pageIndex++);
      _persistReadingProgress();
    } else if (_chapterIndex + 1 < _chapters.length) {
      _goToChapter(_chapterIndex + 1);
    }
  }

  void _goPrevPage() {
    if (_pageIndex > 0) {
      setState(() => _pageIndex--);
      _persistReadingProgress();
    } else if (_chapterIndex > 0) {
      _goToChapter(_chapterIndex - 1, jumpToEndPage: true);
    }
  }

  TextStyle _buildBodyStyle() => TextStyle(
        fontSize: _settings.fontSize,
        height: _settings.lineHeight,
        fontFamily: _settings.font.fontFamily,
        fontWeight: _settings.fontWeight.weight,
        color: _settings.resolvedTextColor,
      );

  TextStyle _buildTitleStyle() => TextStyle(
        fontSize: _settings.fontSize + 5.5,
        height: 1.32,
        fontFamily: _settings.font.fontFamily,
        fontWeight: FontWeight.w900,
        color: _settings.resolvedTextColor,
      );

  void _ensurePagination(Size contentSize) {
    final sig =
        '${contentSize.width.round()}x${contentSize.height.round()}_${_settings.fontSize}_${_settings.lineHeight}_${_settings.paragraphSpacing}_${_settings.font.name}_${_settings.fontWeight.name}_${_settings.firstLineIndent}_${_settings.horizontalMargin}';
    if (_lastPaginatedChapter == _chapterIndex &&
        _lastPaginatedSig == sig &&
        _lastLayoutSize == contentSize) {
      return;
    }
    _lastLayoutSize = contentSize;
    _lastPaginatedChapter = _chapterIndex;
    _lastPaginatedSig = sig;
    _pages = ReaderLinePaginator.paginateChapter(
      chapterTitle: _currentChapter.title,
      paragraphs: _currentChapter.paragraphs,
      maxWidth: (contentSize.width - _settings.horizontalMargin * 2)
          .clamp(80, 1200),
      maxHeight: (contentSize.height - _settings.verticalMargin * 2 - 44)
          .clamp(120, 2000),
      bodyStyle: _buildBodyStyle(),
      titleStyle: _buildTitleStyle(),
      paragraphSpacing: _settings.paragraphSpacing,
      firstLineIndent: _settings.firstLineIndent,
    );
    if (_pageIndex >= _pages.length) {
      _pageIndex = (_pages.length - 1).clamp(0, 99999);
    }
  }

  void _toggleBookmarkAt(int pIdx) {
    final existsIdx = _bookmarks.indexWhere(
      (b) => b.chapterIndex == _chapterIndex && b.paragraphIndex == pIdx,
    );
    if (existsIdx >= 0) {
      setState(() => _bookmarks.removeAt(existsIdx));
      _persistBookAnnotations();
      _toast('Đã gỡ dấu trang');
    } else {
      final excerpt = pIdx < _currentChapter.paragraphs.length
          ? _currentChapter.paragraphs[pIdx]
          : _currentChapter.title;
      setState(() {
        _bookmarks.insert(
          0,
          ReaderBookmarkItem(
            id: _uuid.v4(),
            chapterIndex: _chapterIndex,
            chapterTitle: _currentChapter.title,
            paragraphIndex: pIdx,
            excerpt: excerpt,
            createdAtMillis: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      });
      _persistBookAnnotations();
      _toast('Đã thêm dấu trang');
    }
  }

  Future<void> _addNoteAt(int pIdx) async {
    final ctrl = TextEditingController();
    final excerpt = pIdx < _currentChapter.paragraphs.length
        ? _currentChapter.paragraphs[pIdx]
        : _currentChapter.title;
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm ghi chú cho đoạn văn'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Viết cảm nhận hoặc ghi chú của bạn…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Lưu ghi chú'),
          ),
        ],
      ),
    );
    if (note == null || note.isEmpty) return;
    setState(() {
      _notes.insert(
        0,
        ReaderNoteItem(
          id: _uuid.v4(),
          chapterIndex: _chapterIndex,
          chapterTitle: _currentChapter.title,
          paragraphIndex: pIdx,
          excerpt: excerpt,
          noteText: note,
          createdAtMillis: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });
    await _persistBookAnnotations();
    _toast('Đã lưu ghi chú');
  }

  Future<void> _openInManualEditor() async {
    final cleanbook = widget.cleanbookController;
    if (cleanbook == null) {
      _toast('Mở từ Thư viện để biên tập trực tiếp sách này');
      return;
    }
    await _audioController.pause();
    final manualChapters = _chapters
        .map((c) => ManualChapterContent(
              index: c.index,
              title: c.title,
              originalParagraphs: List<String>.from(c.paragraphs),
              currentParagraphs: List<String>.from(c.paragraphs),
            ))
        .toList();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ManualEditorScreen(
          cleanbookController: cleanbook,
          initialMetadata: CleanbookMetadata(
            title: _book.title,
            author: _book.author,
            genre: _book.genre,
          ),
          initialChapters: manualChapters,
          libraryBookId: _book.id,
          initialChapterIndex: _chapterIndex,
          onLibraryBookUpdated: () async {
            final refreshed = await widget.libraryController
                .loadChaptersForBook(_book);
            if (!mounted) return;
            setState(() {
              _chapters = refreshed;
              _chapterIndex = _chapterIndex.clamp(0, _chapters.length - 1);
              _lastPaginatedChapter = -1;
            });
            _audioController.updateChapterParagraphs(
                _chapters[_chapterIndex].paragraphs);
          },
        ),
      ),
    );
  }

  void _showParagraphActions(int pIdx, String text) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                dense: true,
                leading: const Icon(Icons.play_circle_fill_rounded,
                    color: BooknewColors.coralRed),
                title: const Text('Nghe đọc TTS từ đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _audioController.playFromParagraph(pIdx);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_add_rounded,
                    color: BooknewColors.amberGold),
                title: const Text('Đánh dấu / Gỡ dấu trang đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleBookmarkAt(pIdx);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.sticky_note_2_rounded,
                    color: BooknewColors.emeraldGreen),
                title: const Text('Thêm ghi chú cho đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _addNoteAt(pIdx);
                },
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Sao chép nội dung đoạn văn'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  Clipboard.setData(ClipboardData(text: text));
                  _toast('Đã sao chép đoạn văn');
                },
              ),
              if (widget.cleanbookController != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.edit_note_rounded),
                  title: const Text('Chỉnh sửa sách trong trình Sepia'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _openInManualEditor();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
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

  String _offlineTranslatePreview(String text) {
    final langName = switch (_settings.targetLanguage) {
      'en' => 'EN',
      'zh' => 'ZH',
      'ja' => 'JA',
      _ => 'VI',
    };
    return '[$langName] $text';
  }

  Widget _buildParagraphSpan({
    required String text,
    required int paragraphIndex,
    required int charOffset,
    required TextStyle style,
  }) {
    final isSpeakingThis = _audioController.isPlaying &&
        _audioController.activeParagraphIndex == paragraphIndex;
    final accent = _settings.theme.accentColor;

    final hasBookmark = _bookmarks.any(
      (b) => b.chapterIndex == _chapterIndex && b.paragraphIndex == paragraphIndex,
    );
    final hasNote = _notes.any(
      (n) => n.chapterIndex == _chapterIndex && n.paragraphIndex == paragraphIndex,
    );

    InlineSpan contentSpan;
    if (isSpeakingThis &&
        _settings.ttsHighlightWord &&
        _audioController.wordStart >= 0 &&
        _audioController.wordEnd > _audioController.wordStart) {
      final localStart = (_audioController.wordStart - charOffset)
          .clamp(0, text.length);
      final localEnd =
          (_audioController.wordEnd - charOffset).clamp(localStart, text.length);
      if (localEnd > localStart) {
        contentSpan = TextSpan(
          style: style,
          children: [
            TextSpan(text: text.substring(0, localStart)),
            TextSpan(
              text: text.substring(localStart, localEnd),
              style: style.copyWith(
                backgroundColor: accent.withValues(alpha: 0.34),
                fontWeight: FontWeight.w900,
              ),
            ),
            TextSpan(text: text.substring(localEnd)),
          ],
        );
      } else {
        contentSpan = TextSpan(text: text, style: style);
      }
    } else {
      contentSpan = TextSpan(text: text, style: style);
    }

    final displayWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_settings.translationMode != ReaderTranslationMode.replace)
          RichText(
            textAlign:
                _settings.justifyText ? TextAlign.justify : TextAlign.start,
            text: contentSpan,
          ),
        if (_settings.translationMode == ReaderTranslationMode.bilingual ||
            _settings.translationMode == ReaderTranslationMode.replace)
          Padding(
            padding: EdgeInsets.only(
              top: _settings.translationMode == ReaderTranslationMode.bilingual
                  ? 4
                  : 0,
            ),
            child: Text(
              _offlineTranslatePreview(text.trim()),
              textAlign:
                  _settings.justifyText ? TextAlign.justify : TextAlign.start,
              style: style.copyWith(
                fontSize: (_settings.fontSize - 1.5).clamp(12, 26),
                fontStyle: FontStyle.italic,
                color: _settings.resolvedMutedColor,
              ),
            ),
          ),
      ],
    );

    return GestureDetector(
      onLongPress: () => _showParagraphActions(paragraphIndex, text.trim()),
      child: Container(
        margin: EdgeInsets.only(bottom: _settings.paragraphSpacing),
        padding: isSpeakingThis
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
            : EdgeInsets.zero,
        decoration: isSpeakingThis
            ? BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(8),
                border: Border(left: BorderSide(color: accent, width: 3)),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: displayWidget),
            if (hasBookmark || hasNote)
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 3),
                child: Column(
                  children: [
                    if (hasBookmark)
                      const Icon(Icons.bookmark_rounded,
                          size: 13, color: BooknewColors.amberGold),
                    if (hasNote)
                      const Icon(Icons.sticky_note_2_rounded,
                          size: 13, color: BooknewColors.emeraldGreen),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSinglePage(int pageIdx) {
    final page = _pages[pageIdx.clamp(0, _pages.length - 1)];
    final bodyStyle = _buildBodyStyle();
    final titleStyle = _buildTitleStyle();
    final muted = _settings.resolvedMutedColor;

    return Container(
      color: _settings.theme == AdvancedReaderTheme.customImage
          ? Colors.transparent
          : _settings.resolvedBackground,
      padding: EdgeInsets.fromLTRB(
        _settings.horizontalMargin,
        _settings.verticalMargin,
        _settings.horizontalMargin,
        14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Subtle running header
          Row(
            children: [
              Expanded(
                child: Text(
                  _currentChapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: muted),
                ),
              ),
              Text(
                'Ch.${_chapterIndex + 1}/${_chapters.length}',
                style: TextStyle(fontSize: 10.5, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Page Content Slices
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: page.slices.map((s) {
                if (s.isChapterTitle) {
                  return Padding(
                    padding: EdgeInsets.only(
                        bottom: _settings.paragraphSpacing * 1.4),
                    child: Text(s.text, style: titleStyle),
                  );
                }
                return _buildParagraphSpan(
                  text: s.text,
                  paragraphIndex: s.paragraphIndex,
                  charOffset: s.charOffset,
                  style: bodyStyle,
                );
              }).toList(),
            ),
          ),
          // Subtle running footer
          Row(
            children: [
              Text(
                _book.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: muted),
              ),
              const Spacer(),
              Text(
                'Trang ${pageIdx + 1} / ${_pages.length}',
                style: TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w700, color: muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalScrollBody() {
    final bodyStyle = _buildBodyStyle();
    final titleStyle = _buildTitleStyle();

    return GestureDetector(
      onTap: () => setState(() => _showHud = !_showHud),
      child: ListView.builder(
        controller: _verticalScrollCtrl,
        padding: EdgeInsets.fromLTRB(
          _settings.horizontalMargin,
          _settings.verticalMargin + 12,
          _settings.horizontalMargin,
          120,
        ),
        itemCount: _currentChapter.paragraphs.length + 2,
        itemBuilder: (_, idx) {
          if (idx == 0) {
            return Padding(
              padding: EdgeInsets.only(bottom: _settings.paragraphSpacing * 1.6),
              child: Text(_currentChapter.title, style: titleStyle),
            );
          }
          if (idx == _currentChapter.paragraphs.length + 1) {
            return Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _chapterIndex > 0
                          ? () => _goToChapter(_chapterIndex - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      label: const Text('Chương trước'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _chapterIndex + 1 < _chapters.length
                          ? () => _goToChapter(_chapterIndex + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                      label: const Text('Chương tiếp'),
                    ),
                  ),
                ],
              ),
            );
          }
          final pIdx = idx - 1;
          final raw = _currentChapter.paragraphs[pIdx].trim();
          final display = _settings.firstLineIndent ? '　　$raw' : raw;
          return _buildParagraphSpan(
            text: display,
            paragraphIndex: pIdx,
            charOffset: 0,
            style: bodyStyle,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _settings.resolvedIsDark;
    final hudSurface = isDark
        ? const Color(0xEE181A1F)
        : const Color(0xF0FAF7F0);
    final hudInk = isDark ? Colors.white : BooknewColors.neoInkLight;
    final hudBorder = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : BooknewColors.neoInkLight.withValues(alpha: 0.22);

    return Scaffold(
      backgroundColor: _settings.resolvedBackground,
      body: AnimatedBuilder(
        animation: _audioController,
        builder: (context, _) {
          final isAudioActive =
              _audioController.isPlaying || _audioController.isPaused;
          final speakingPage = _pages.isNotEmpty &&
                  _audioController.activeParagraphIndex >= 0
              ? ReaderLinePaginator.pageIndexForParagraph(
                  _pages, _audioController.activeParagraphIndex)
              : _pageIndex;
          final showReturnToAudioPill = _audioController.isPlaying &&
              _settings.isPaginatedMode &&
              speakingPage != _pageIndex;

          return Stack(
            fit: StackFit.expand,
            children: [
              // 1. Background Surface (Custom Photo OR Paper Grain)
              if (_settings.theme == AdvancedReaderTheme.customImage &&
                  _settings.customBgImagePath.isNotEmpty &&
                  File(_settings.customBgImagePath).existsSync()) ...[
                Image.file(
                  File(_settings.customBgImagePath),
                  fit: BoxFit.cover,
                ),
                ColoredBox(
                  color: (_settings.customBgDarkText
                          ? Colors.white
                          : Colors.black)
                      .withValues(alpha: _settings.customBgOverlayAlpha),
                ),
              ] else if (_settings.paperGrainEnabled)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _PaperGrainPainter(isDark: isDark),
                  ),
                ),

              // 2. Main Reading Canvas
              SafeArea(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(
                            color: _settings.theme.accentColor),
                      )
                    : _settings.isPaginatedMode
                        ? LayoutBuilder(
                            builder: (ctx, constraints) {
                              _ensurePagination(
                                Size(
                                    constraints.maxWidth, constraints.maxHeight),
                              );
                              return ReaderPageTurnEngine(
                                currentPage: _pageIndex,
                                totalPages: _pages.length,
                                effect: _settings.pageEffect,
                                turnDurationMs: _settings.pageTurnSpeedMs,
                                paperColor: _settings.resolvedBackground,
                                isDarkPaper: isDark,
                                canGoPrev: _pageIndex > 0 || _chapterIndex > 0,
                                canGoNext: _pageIndex + 1 < _pages.length ||
                                    _chapterIndex + 1 < _chapters.length,
                                onGoPrev: _goPrevPage,
                                onGoNext: _goNextPage,
                                onToggleHud: () =>
                                    setState(() => _showHud = !_showHud),
                                disableTapNavigation: _audioController.isPlaying,
                                pageBuilder: _buildSinglePage,
                              );
                            },
                          )
                        : _buildVerticalScrollBody(),
              ),

              // 3. Floating "Về chỗ đang đọc" pill when user flipped away during TTS
              if (showReturnToAudioPill)
                Positioned(
                  right: 16,
                  bottom: isAudioActive ? 94 : 26,
                  child: SafeArea(
                    child: Material(
                      color: BooknewColors.coralRed,
                      borderRadius: BorderRadius.circular(999),
                      elevation: 6,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _pageIndex = speakingPage),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 9),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.my_location_rounded,
                                  size: 16, color: Colors.white),
                              SizedBox(width: 6),
                              Text(
                                'Về chỗ đang đọc',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // 4. Compact Inline Audio Mini-Dock when TTS active & HUD hidden
              if (isAudioActive && !_showHud)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: SafeArea(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: hudSurface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: hudBorder, width: 1.3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 14,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.skip_previous_rounded,
                                color: hudInk),
                            onPressed: () => _audioController.skipParagraph(-1),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              _audioController.isPlaying
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_fill_rounded,
                              size: 32,
                              color: BooknewColors.coralRed,
                            ),
                            onPressed: () =>
                                _audioController.togglePlayPause(),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.skip_next_rounded, color: hudInk),
                            onPressed: () => _audioController.skipParagraph(1),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Đoạn ${_audioController.activeParagraphIndex + 1}/${_currentChapter.paragraphs.length}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: hudInk,
                                  ),
                                ),
                                Text(
                                  _audioController.remainingSleepSeconds > 0
                                      ? 'Hẹn giờ: ${(_audioController.remainingSleepSeconds ~/ 60)}p ${(_audioController.remainingSleepSeconds % 60).toString().padLeft(2, "0")}s'
                                      : '${_settings.ttsEngine.label} · ${(_settings.ttsSpeechRate * 2).toStringAsFixed(1)}×',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: hudInk.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Cài đặt giọng đọc',
                            icon: Icon(Icons.tune_rounded,
                                size: 20, color: hudInk),
                            onPressed: () => showReaderAudioSettingsSheet(
                              context: context,
                              settings: _settings,
                              audioController: _audioController,
                              chapters: _chapters,
                              onChanged: _updateSettings,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Dừng đọc',
                            icon: Icon(Icons.close_rounded,
                                size: 20, color: hudInk),
                            onPressed: _audioController.stop,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 5. Animated Top HUD Bar
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                top: _showHud ? 0 : -110,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: hudSurface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: hudBorder, width: 1.3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.arrow_back_ios_new_rounded,
                                size: 17, color: hudInk),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: hudInk,
                                  ),
                                ),
                                Text(
                                  _chapters.isEmpty
                                      ? ''
                                      : _currentChapter.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: hudInk.withValues(alpha: 0.72),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dịch nhanh',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.translate_rounded,
                              size: 19,
                              color: _settings.translationMode !=
                                      ReaderTranslationMode.off
                                  ? BooknewColors.coralRed
                                  : hudInk,
                            ),
                            onPressed: () => showReaderQuickTranslateDialog(
                              context: context,
                              settings: _settings,
                              onChanged: _updateSettings,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tìm trong sách',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.search_rounded,
                                size: 20, color: hudInk),
                            onPressed: () => showReaderSearchSheet(
                              context: context,
                              chapters: _chapters,
                              currentChapterIndex: _chapterIndex,
                              onJumpTo: (ci, pi) =>
                                  _goToChapter(ci, paragraphIndex: pi),
                            ),
                          ),
                          if (widget.cleanbookController != null)
                            IconButton(
                              tooltip: 'Sửa thủ công (Sepia)',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.edit_note_rounded,
                                  size: 21, color: hudInk),
                              onPressed: _openInManualEditor,
                            ),
                          IconButton(
                            tooltip: 'Đánh dấu trang',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.bookmark_add_outlined,
                                size: 20, color: hudInk),
                            onPressed: () {
                              final pIdx = _settings.isPaginatedMode &&
                                      _pages.isNotEmpty
                                  ? _pages[_pageIndex].firstParagraphIndex
                                  : 0;
                              _toggleBookmarkAt(pIdx);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 6. Animated Bottom HUD Dock (Scrubber + 4 Primary Tools)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                bottom: _showHud ? 0 : -190,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      decoration: BoxDecoration(
                        color: hudSurface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: hudBorder, width: 1.3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Scrubber row
                          Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.skip_previous_rounded,
                                    color: hudInk),
                                onPressed: _chapterIndex > 0
                                    ? () => _goToChapter(_chapterIndex - 1)
                                    : null,
                              ),
                              Expanded(
                                child: Slider(
                                  value: _settings.isPaginatedMode &&
                                          _pages.length > 1
                                      ? _pageIndex.toDouble()
                                      : _chapterIndex.toDouble(),
                                  min: 0,
                                  max: _settings.isPaginatedMode &&
                                          _pages.length > 1
                                      ? (_pages.length - 1).toDouble()
                                      : (_chapters.length - 1)
                                          .clamp(1, 9999)
                                          .toDouble(),
                                  onChanged: (v) {
                                    if (_settings.isPaginatedMode &&
                                        _pages.length > 1) {
                                      setState(() => _pageIndex = v.round());
                                    } else {
                                      _goToChapter(v.round());
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.skip_next_rounded,
                                    color: hudInk),
                                onPressed: _chapterIndex + 1 < _chapters.length
                                    ? () => _goToChapter(_chapterIndex + 1)
                                    : null,
                              ),
                            ],
                          ),
                          // 4 Tool Buttons: Mục lục | Aa | Nghe đọc | Âm thanh
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _HudToolButton(
                                icon: Icons.menu_book_rounded,
                                label: 'Mục lục',
                                color: hudInk,
                                onTap: () => showReaderTocBookmarksNotesSheet(
                                  context: context,
                                  chapters: _chapters,
                                  currentChapterIndex: _chapterIndex,
                                  bookmarks: _bookmarks,
                                  notes: _notes,
                                  onJumpTo: (ci, pi) =>
                                      _goToChapter(ci, paragraphIndex: pi),
                                  onDeleteBookmark: (id) {
                                    setState(() => _bookmarks
                                        .removeWhere((b) => b.id == id));
                                    _persistBookAnnotations();
                                  },
                                  onDeleteNote: (id) {
                                    setState(() =>
                                        _notes.removeWhere((n) => n.id == id));
                                    _persistBookAnnotations();
                                  },
                                ),
                              ),
                              _HudToolButton(
                                icon: Icons.text_fields_rounded,
                                label: 'Giao diện',
                                color: hudInk,
                                onTap: () => showReaderAppearanceSheet(
                                  context: context,
                                  settings: _settings,
                                  onChanged: _updateSettings,
                                ),
                              ),
                              _HudToolButton(
                                icon: _audioController.isPlaying
                                    ? Icons.pause_circle_filled_rounded
                                    : Icons.headphones_rounded,
                                label: _audioController.isPlaying
                                    ? 'Tạm dừng'
                                    : 'Nghe đọc',
                                color: _audioController.isPlaying
                                    ? BooknewColors.coralRed
                                    : hudInk,
                                onTap: () {
                                  final startP = _settings.isPaginatedMode &&
                                          _pages.isNotEmpty
                                      ? _pages[_pageIndex].firstParagraphIndex
                                      : 0;
                                  _audioController.togglePlayPause(
                                    fallbackStartParagraph: startP,
                                  );
                                },
                              ),
                              _HudToolButton(
                                icon: Icons.graphic_eq_rounded,
                                label: 'Âm thanh',
                                color: hudInk,
                                onTap: () => showReaderAudioSettingsSheet(
                                  context: context,
                                  settings: _settings,
                                  audioController: _audioController,
                                  chapters: _chapters,
                                  onChanged: _updateSettings,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HudToolButton extends StatelessWidget {
  const _HudToolButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle procedural paper fiber texture painter for authentic book surface feel.
class _PaperGrainPainter extends CustomPainter {
  const _PaperGrainPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF5A4632))
          .withValues(alpha: isDark ? 0.025 : 0.032)
      ..strokeWidth = 1.0;
    const count = 260;
    for (var i = 0; i < count; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      final len = 2.0 + rng.nextDouble() * 5.0;
      canvas.drawLine(Offset(x, y), Offset(x + len, y + 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PaperGrainPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
