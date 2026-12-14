import '../state/reader_audio_session.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:pdfrx/pdfrx.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../../../ui/widgets/neo_liquid_droplet.dart';
import '../../../theme/app_colors.dart';
import '../../cleanbook/models/cleanbook_models.dart';
import '../../cleanbook/screens/manual_editor_screen.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../library/models/library_models.dart' hide ReaderTranslationMode;
import '../../library/state/library_controller.dart';
import '../../studio/services/vieneu_bridge.dart';
import '../../studio/state/studio_controller.dart';
import '../../studio/widgets/vieneu_voice_library.dart';
import '../models/reader_models.dart';
import '../state/reader_audio_controller.dart';
import '../utils/reader_paginator.dart';
import '../widgets/reader_overlays.dart';
import '../widgets/reader_page_turn_engine.dart';
import '../services/translation_service.dart';
import 'comic_reader_view.dart';
import '../../settings/widgets/reading_surface.dart';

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
  late final BookTranslator _translator;
  bool _resumed = false;
  bool _handedOff = false;
  bool _followAudioOnce = false;
  String _voiceName = '';
  bool _showHud = true;
  bool _showToolColumn = true;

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
    final session = ReaderAudioSession.instance;
    final textBook = !widget.book.isComic && !widget.book.isNativePdf;
    if (textBook && session.active && session.book?.id == widget.book.id) {
      _audioController = session.controller!;
      _translator = session.translator!;
      _chapterIndex = session.chapterIndex;
      _followAudioOnce = true;
      _resumed = true;
      session.release();
    } else {
      if (textBook) session.end();
      _translator = BookTranslator(widget.book.id);
      _audioController = ReaderAudioController(
        bookId: widget.book.id,
        initialSettings: _settings,
      );
    }
    _audioController.mediaTitle = widget.book.title;
    _audioController.onRequestNextChapter = _handleTtsNextChapter;
    _audioController.onParagraphChanged = _handleTtsParagraphChanged;
    _audioController.onError = (message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    };
    _audioController.addListener(_followWord);
    _loadVoiceName();
    _bootstrap();
  }

  int _followedChar = 0;
  int _followedParagraph = -1;

  /// Đoạn vắt qua hai trang: đọc tới trang sau thì tự lật theo.
  void _followWord() {
    final p = _audioController.activeParagraphIndex;
    final w = _audioController.wordStart;
    if (!mounted || !_paged || _pages.isEmpty || p < 0 || w < 0) return;
    final before = p == _followedParagraph
        ? _followedChar
        : _audioController.startChar;
    _followedParagraph = p;
    _followedChar = w;
    if (!_audioController.isPlaying) return;
    final target = ReaderLinePaginator.pageIndexFor(_pages, p, w);
    // Người đọc đang lật xem chỗ khác thì để yên.
    if (target == _pageIndex + 1 &&
        ReaderLinePaginator.pageIndexFor(_pages, p, before) == _pageIndex) {
      setState(() => _pageIndex = target);
    }
  }

  Future<void> _bootstrap() async {
    final loadedSettings = await AdvancedReaderSettings.load();
    final chapters =
        await widget.libraryController.loadChaptersForBook(widget.book);
    await _loadBookAnnotations();
    // Mở lại từ đĩa than thì giọng đang đọc sẵn, không cần chờ.
    if (!_resumed) await _routeSettled();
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

    final isText = !_book.isComic && !_book.isNativePdf;
    if (isText && !_resumed) await _audioController.initialize();
    await _audioController.updateSettings(_settings);
    _bindTranslator();
    _audioController
        .updateChapterParagraphs(_chapters[_chapterIndex].paragraphs);

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  /// Đợi hiệu ứng mở màn hình chạy xong để chia trang, nạp giọng không làm khựng.
  Future<void> _routeSettled() async {
    if (!mounted) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.status != AnimationStatus.forward) return;
    final done = Completer<void>();
    void listen(AnimationStatus status) {
      if (status == AnimationStatus.forward || done.isCompleted) return;
      animation.removeStatusListener(listen);
      done.complete();
    }

    animation.addStatusListener(listen);
    await done.future;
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

  /// Đang nghe thì giao phiên đọc cho màn chính (đĩa than).
  void _handOffAudio() {
    if (_handedOff ||
        _chapters.isEmpty ||
        !(_audioController.isPlaying || _audioController.isPaused)) {
      return;
    }
    _handedOff = true;
    ReaderAudioSession.instance.keep(
      controller: _audioController,
      translator: _translator,
      book: _book,
      library: widget.libraryController,
      chapters: _chapters,
      chapterIndex: _chapterIndex,
    );
  }

  @override
  void dispose() {
    _audioController.removeListener(_followWord);
    _persistReadingProgress(after: const Duration(milliseconds: 450));
    _handOffAudio();
    if (!_handedOff) {
      _translator.close();
      _audioController.dispose();
    }
    _verticalScrollCtrl.dispose();
    super.dispose();
  }

  LibraryChapterContent get _currentChapter => _chapters[_chapterIndex];

  void _persistReadingProgress({Duration after = Duration.zero}) {
    if (_chapters.isEmpty) return;
    final totalCh = _chapters.length;
    final pageFrac = _pages.length > 1
        ? _pageIndex / (_pages.length - 1).clamp(1, 9999)
        : 0.0;
    final overall = ((_chapterIndex + pageFrac) / totalCh).clamp(0.0, 1.0);
    final library = widget.libraryController;
    final bookId = _book.id;
    final chapter = _chapterIndex;
    final title = _currentChapter.title;
    // Hàm này còn chạy lúc màn đọc đang hủy nên báo cập nhật sau đó.
    Future<void> write() => library.updateReadingProgress(
          bookId: bookId,
          chapterIndex: chapter,
          chapterTitle: title,
          progress: overall,
        );
    if (after == Duration.zero) {
      Future<void>.microtask(write);
    } else {
      Future<void>.delayed(after, write);
    }
  }

  Future<void> _updateSettings(AdvancedReaderSettings next) async {
    final prev = _settings;
    setState(() {
      _settings = next;
      _lastPaginatedSig = '';
    });
    _translationFailed.clear();
    _bindTranslator();
    await next.save();
    if (prev.ttsEngine != next.ttsEngine ||
        prev.ttsVoiceProfile != next.ttsVoiceProfile ||
        prev.ttsSpeechRate != next.ttsSpeechRate ||
        prev.ttsPitch != next.ttsPitch ||
        prev.ttsParagraphPauseMs != next.ttsParagraphPauseMs) {
      await StudioController.current?.adoptReader(next);
    }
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
    if (!mounted || !_paged || _pages.isEmpty) return;
    final targetPage = ReaderLinePaginator.pageIndexFor(
        _pages, pIdx, _audioController.startChar);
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
    // Khung chữ co giãn (viên thuốc hiện/ẩn): nhớ chỗ đang xem để giữ nguyên.
    var anchorParagraph = -1;
    var anchorChar = 0;
    if (_lastPaginatedChapter == _chapterIndex && _pageIndex < _pages.length) {
      final speaking = _audioController.activeParagraphIndex;
      final word = _audioController.wordStart >= 0
          ? _audioController.wordStart
          : _audioController.startChar;
      if (_audioController.isPlaying &&
          speaking >= 0 &&
          ReaderLinePaginator.pageIndexFor(_pages, speaking, word) ==
              _pageIndex) {
        anchorParagraph = speaking;
        anchorChar = word;
      } else if (_pageIndex > 0) {
        for (final s in _pages[_pageIndex].slices) {
          if (s.isChapterTitle) continue;
          anchorParagraph = s.paragraphIndex;
          anchorChar = s.charOffset;
          break;
        }
      }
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
    if (anchorParagraph >= 0) {
      _pageIndex = ReaderLinePaginator.pageIndexFor(
          _pages, anchorParagraph, anchorChar);
    } else if (_pageIndex >= _pages.length) {
      _pageIndex = (_pages.length - 1).clamp(0, 99999);
    }
    // Vừa quay lại từ đĩa than: mở đúng trang đang đọc.
    if (_followAudioOnce &&
        _pages.isNotEmpty &&
        _audioController.activeParagraphIndex >= 0) {
      _followAudioOnce = false;
      _pageIndex = ReaderLinePaginator.pageIndexForParagraph(
          _pages, _audioController.activeParagraphIndex);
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
      ReadingPageRoute<void>(
        builder: (_) => ManualEditorScreen(
          cleanbookController: cleanbook,
          initialMetadata: CleanbookMetadata(
            title: _book.title,
            author: _book.author,
            genre: _book.genre,
            coverPath: _book.coverPath,
            coverTemplateKey: _book.coverTemplateKey,
            coverAccentArgb: _book.coverAccentArgb,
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

  /// Chữ vừa nhấn giữ: (đoạn, vị trí đầu, vị trí cuối).
  (int, int, int)? _picked;

  void _showParagraphActions(int pIdx, String text,
      {(String, int, int)? word}) {
    if (word != null) setState(() => _picked = (pIdx, word.$2, word.$3));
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
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.play_circle_fill_rounded,
                    color: BooknewColors.coralRed),
                title: Text(word == null
                    ? 'Nghe đọc TTS từ đoạn này'
                    : 'Đọc từ chữ “${word.$1}”'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _audioController.playFromParagraph(pIdx,
                      fromChar: word?.$2 ?? 0);
                },
              )),
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.bookmark_add_rounded,
                    color: BooknewColors.amberGold),
                title: const Text('Đánh dấu / Gỡ dấu trang đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleBookmarkAt(pIdx);
                },
              )),
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.sticky_note_2_rounded,
                    color: BooknewColors.emeraldGreen),
                title: const Text('Thêm ghi chú cho đoạn này'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _addNoteAt(pIdx);
                },
              )),
              NeoTile(child: ListTile(
                dense: true,
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Sao chép nội dung đoạn văn'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  Clipboard.setData(ClipboardData(text: text));
                  _toast('Đã sao chép đoạn văn');
                },
              )),
              if (widget.cleanbookController != null)
                NeoTile(child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.edit_note_rounded),
                  title: const Text('Chỉnh sửa sách trong trình Sepia'),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _openInManualEditor();
                  },
                )),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      if (mounted) setState(() => _picked = null);
    });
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

  final Set<String> _translationPending = {};
  final Set<String> _translationFailed = {};

  void _bindTranslator() {
    final target = _settings.targetLanguage;
    _audioController.translate =
        _settings.translationMode == ReaderTranslationMode.off
            ? null
            : (text) => _translator.translate(text, target);
  }

  /// Trả bản dịch nếu đã có, chưa có thì dịch ngầm rồi vẽ lại.
  bool get _paged =>
      _settings.isPaginatedMode &&
      _settings.translationMode == ReaderTranslationMode.off;

  String _translationFor(String text) {
    final target = _settings.targetLanguage;
    final hit = _translator.cached(text, target);
    if (hit != null) return hit;
    final key = '$target|$text';
    if (_translationFailed.contains(key)) {
      return 'Chưa dịch được (lần đầu cần mạng để tải gói ngôn ngữ).';
    }
    if (_translationPending.add(key)) {
      _translator.translate(text, target).then<void>((_) {
        _translationPending.remove(key);
        if (mounted) setState(() {});
      }, onError: (_) {
        _translationPending.remove(key);
        _translationFailed.add(key);
        if (mounted) setState(() {});
      });
    }
    return 'Đang dịch…';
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

    final picked = _picked?.$1 == paragraphIndex ? _picked : null;
    final spoken = isSpeakingThis &&
        _settings.ttsHighlightWord &&
        _audioController.wordStart >= 0 &&
        _audioController.wordEnd > _audioController.wordStart;

    BuildContext? textContext;
    InlineSpan contentSpan;
    if (_settings.translationMode == ReaderTranslationMode.off &&
        (picked != null || spoken)) {
      final from = picked?.$2 ?? _audioController.wordStart;
      final to = picked?.$3 ?? _audioController.wordEnd;
      final localStart = (from - charOffset).clamp(0, text.length);
      final localEnd = (to - charOffset).clamp(localStart, text.length);
      if (localEnd > localStart) {
        contentSpan = TextSpan(
          style: style,
          children: [
            TextSpan(text: text.substring(0, localStart)),
            TextSpan(
              text: text.substring(localStart, localEnd),
              // Không in đậm để chữ không nhảy dòng khi đọc qua.
              style: style.copyWith(
                backgroundColor: accent.withValues(alpha: 0.34),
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
          Builder(builder: (c) {
            textContext = c;
            return RichText(
              textAlign:
                  _settings.justifyText ? TextAlign.justify : TextAlign.start,
              text: contentSpan,
            );
          }),
        if (_settings.translationMode == ReaderTranslationMode.bilingual ||
            _settings.translationMode == ReaderTranslationMode.replace)
          Padding(
            padding: EdgeInsets.only(
              top: _settings.translationMode == ReaderTranslationMode.bilingual
                  ? 4
                  : 0,
            ),
            child: Text(
              _translationFor(text.trim()),
              textAlign:
                  _settings.justifyText ? TextAlign.justify : TextAlign.start,
              style: style.copyWith(
                fontSize: (_settings.fontSize - 1.5).clamp(12, 46),
                fontStyle: FontStyle.italic,
                color: _settings.resolvedMutedColor,
              ),
            ),
          ),
      ],
    );

    return GestureDetector(
      onLongPressStart: (details) {
        final word = _wordAt(textContext, details.globalPosition, text);
        _showParagraphActions(
          paragraphIndex,
          text.trim(),
          word: word == null
              ? null
              : (
                  text.substring(word.$1, word.$2),
                  math.max(0, word.$1 + charOffset),
                  math.max(0, word.$2 + charOffset),
                ),
        );
      },
      child: Container(
        margin: EdgeInsets.only(bottom: _settings.paragraphSpacing),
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

  /// Chữ nằm dưới ngón tay (vị trí đầu, cuối trong chữ đang hiển thị).
  (int, int)? _wordAt(BuildContext? textContext, Offset global, String text) {
    // Đang dịch thì giọng đọc bản dịch, vị trí chữ gốc không dùng được.
    if (_settings.translationMode != ReaderTranslationMode.off) return null;
    final box = textContext?.findRenderObject();
    if (box is! RenderParagraph || text.isEmpty) return null;
    final space = RegExp(r'\s');
    var start = box
        .getPositionForOffset(box.globalToLocal(global))
        .offset
        .clamp(0, text.length - 1);
    while (start < text.length - 1 && space.hasMatch(text[start])) {
      start++;
    }
    while (start > 0 && !space.hasMatch(text[start - 1])) {
      start--;
    }
    var end = start;
    while (end < text.length && !space.hasMatch(text[end])) {
      end++;
    }
    return end > start ? (start, end) : null;
  }

  Widget _buildSinglePage(int pageIdx) {
    final page = _pages[pageIdx.clamp(0, _pages.length - 1)];
    final bodyStyle = _buildBodyStyle();
    final titleStyle = _buildTitleStyle();
    final muted = _settings.resolvedMutedColor;

    final texture = _settings.paperGrainEnabled
        ? _settings.theme.textureAsset
        : null;
    return Container(
      decoration: BoxDecoration(
        color: _settings.theme == AdvancedReaderTheme.customImage
            ? Colors.transparent
            : _settings.resolvedBackground,
        image: texture == null
            ? null
            : DecorationImage(
                image: AssetImage(texture),
                fit: BoxFit.cover,
                // Làm nhạt ảnh giấy để chữ vẫn rõ
                opacity: 0.6,
              ),
      ),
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
          final source = _currentChapter.paragraphs[pIdx];
          final raw = source.trim();
          final indent = _settings.firstLineIndent ? '　　' : '';
          final display = '$indent$raw';
          return _buildParagraphSpan(
            text: display,
            paragraphIndex: pIdx,
            // Vị trí chữ đang đọc tính theo đoạn gốc, chữ hiển thị có thụt đầu dòng.
            charOffset: source.length - source.trimLeft().length - indent.length,
            style: bodyStyle,
          );
        },
      ),
    );
  }

  Future<void> _loadVoiceName() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _voiceName = prefs.getString(VieNeuBridge.prefVoiceKey) ??
        VieNeuBridge.defaultVoice);
  }

  /// Bấm tên giọng trên viên thuốc: chọn giọng luôn, không qua cài đặt âm thanh.
  Future<void> _pickVoice() async {
    if (_settings.ttsEngine != ReaderTtsEngine.vieNeuTurbo) {
      await showNeoMenu(context, [
        for (final name in kReaderVoiceProfiles)
          NeoMenuItem(
              name,
              name == _settings.ttsVoiceProfile
                  ? Icons.check_circle_rounded
                  : Icons.record_voice_over_rounded,
              () => _updateSettings(withVoiceProfile(_settings, name))),
      ]);
      return;
    }
    try {
      final name =
          await showVieNeuVoiceLibrary(context, selected: _voiceName);
      if (name == null || name == _voiceName) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(VieNeuBridge.prefVoiceKey, name);
      if (!mounted) return;
      setState(() => _voiceName = name);
      await StudioController.current?.adoptVieNeuVoice(name);
      await _audioController.applyVoiceChange();
    } catch (_) {
      if (mounted) _toast('Chưa mở được danh sách giọng');
    }
  }

  /// Chiều cao viên thuốc nghe cộng khoảng hở phía dưới.
  static const double _listenBarSpace = 74;

  Widget _buildListenBar(BuildContext context, Color ink) {
    final audio = _audioController;
    final voice = _settings.ttsEngine == ReaderTtsEngine.vieNeuTurbo
        ? _voiceName
        : _settings.ttsVoiceProfile;
    final sleep = audio.remainingSleepSeconds;

    Widget round(IconData icon, VoidCallback onTap) => NeoBlockButton(
        icon: icon, height: 38, onTap: onTap, foreground: ink);

    return Container(
      padding: const EdgeInsets.fromLTRB(7, 6, 9, 8),
      decoration: neoRaised(context, radius: 99),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            round(Icons.skip_previous_rounded, () => audio.skipParagraph(-1)),
            const SizedBox(width: 6),
            NeoBlockButton(
              icon: audio.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              height: 44,
              fill: BooknewColors.cobaltBlue,
              onTap: audio.togglePlayPause,
            ),
            const SizedBox(width: 6),
            round(Icons.skip_next_rounded, () => audio.skipParagraph(1)),
            const SizedBox(width: 10),
            NeoBlockButton(
              text: '${(_settings.ttsSpeechRate * 2).toStringAsFixed(2)}x',
              height: 38,
              onTap: () => showNeoMenu(context, [
                for (final rate in const [
                  0.375,
                  0.5,
                  0.625,
                  0.75,
                  0.875,
                  1.0
                ])
                  NeoMenuItem('${(rate * 2).toStringAsFixed(2)}x',
                      Icons.speed_rounded, () async {
                    await _updateSettings(
                        _settings.copyWith(ttsSpeechRate: rate));
                    if (audio.isPlaying) await audio.replay();
                  }),
              ]),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: NeoBlockButton(
                text: voice.split(' (').first,
                height: 38,
                onTap: _pickVoice,
              ),
            ),
            const SizedBox(width: 6),
            NeoBlockButton(
              icon: Icons.timer_rounded,
              text: sleep > 0 ? '${(sleep / 60).ceil()}p' : null,
              height: 38,
              onTap: () => showNeoMenu(context, [
                for (final minutes in const [0, 15, 30, 60, 90])
                  NeoMenuItem(
                      minutes == 0 ? 'Tắt hẹn giờ' : 'Dừng sau $minutes phút',
                      Icons.timer_outlined,
                      () => audio.setSleepTimerMinutes(minutes)),
              ]),
            ),
            const SizedBox(width: 6),
            round(Icons.close_rounded, audio.stop),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingHud(
      BuildContext context, Color hudSurface, Color hudInk) {
    Widget button(IconData icon, String tip, VoidCallback? onTap,
            {Color? color, Color? background}) =>
        _RoundHudButton(
          icon: icon,
          tooltip: tip,
          onTap: onTap,
          ink: color ?? hudInk,
          surface: background ?? hudSurface,
        );
    const gap = SizedBox(height: 10);
    final paged = _paged && _pages.length > 1;
    final maxValue =
        paged ? _pages.length - 1 : (_chapters.length - 1).clamp(1, 9999).toInt();
    final value = (paged ? _pageIndex : _chapterIndex).clamp(0, maxValue);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: button(
                Icons.translate_rounded,
                'Dịch nhanh',
                () => showReaderQuickTranslateDialog(
                  context: context,
                  settings: _settings,
                  onChanged: _updateSettings,
                ),
                color: _settings.translationMode != ReaderTranslationMode.off
                    ? BooknewColors.coralRed
                    : null,
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: Column(
                children: [
                  button(
                    Icons.search_rounded,
                    'Tìm trong sách',
                    () => showReaderSearchSheet(
                      context: context,
                      chapters: _chapters,
                      currentChapterIndex: _chapterIndex,
                      onJumpTo: (ci, pi) =>
                          _goToChapter(ci, paragraphIndex: pi),
                    ),
                  ),
                  gap,
                  button(Icons.bookmark_add_outlined, 'Đánh dấu trang', () {
                    final pIdx =
                        _paged && _pages.isNotEmpty
                            ? _pages[_pageIndex].firstParagraphIndex
                            : 0;
                    _toggleBookmarkAt(pIdx);
                  }),
                  if (widget.cleanbookController != null) ...[
                    gap,
                    button(Icons.edit_note_rounded, 'Sửa thủ công',
                        _openInManualEditor),
                  ],
                ],
              ),
            ),
            Positioned(
              left: 0,
              bottom: 0,
              child: Column(
                children: [
                  button(
                    Icons.menu_rounded,
                    'Mục lục',
                    () => showReaderTocBookmarksNotesSheet(
                      context: context,
                      book: _book,
                      chapters: _chapters,
                      currentChapterIndex: _chapterIndex,
                      bookmarks: _bookmarks,
                      notes: _notes,
                      onJumpTo: (ci, pi) =>
                          _goToChapter(ci, paragraphIndex: pi),
                      onDeleteBookmark: (id) {
                        setState(
                            () => _bookmarks.removeWhere((b) => b.id == id));
                        _persistBookAnnotations();
                      },
                      onDeleteNote: (id) {
                        setState(() => _notes.removeWhere((n) => n.id == id));
                        _persistBookAnnotations();
                      },
                    ),
                  ),
                  gap,
                  button(Icons.arrow_back_ios_new_rounded, 'Quay lại',
                      () => Navigator.of(context).pop()),
                ],
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Column(
                children: [
                  if (_showToolColumn) ...[
                    // Viên thuốc nghe hiện ra thì nút nghe co lại biến mất.
                    AnimatedSize(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeInOutCubic,
                      alignment: Alignment.bottomCenter,
                      clipBehavior: Clip.none,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        transitionBuilder: (child, animation) => ScaleTransition(
                          scale: animation,
                          child: FadeTransition(opacity: animation, child: child),
                        ),
                        child: _audioController.isPlaying ||
                                _audioController.isPaused
                            ? const SizedBox(width: 46)
                            : Padding(
                                key: const ValueKey('listen'),
                                padding: const EdgeInsets.only(bottom: 10),
                                child: button(
                                  Icons.headphones_rounded,
                                  'Nghe đọc',
                                  () {
                                    final startP = _paged && _pages.isNotEmpty
                                        ? _pages[_pageIndex].firstParagraphIndex
                                        : 0;
                                    _audioController.togglePlayPause(
                                      fallbackStartParagraph: startP,
                                    );
                                  },
                                ),
                              ),
                      ),
                    ),
                    button(
                      Icons.visibility_rounded,
                      'Giao diện đọc',
                      () => showReaderAppearanceSheet(
                        context: context,
                        settings: _settings,
                        onChanged: _updateSettings,
                      ),
                    ),
                    gap,
                    button(
                      Icons.record_voice_over_rounded,
                      'Giọng đọc & âm thanh',
                      () => showReaderAudioSettingsSheet(
                        context: context,
                        settings: _settings,
                        audioController: _audioController,
                        chapters: _chapters,
                        onChanged: _updateSettings,
                      ).then((_) => _loadVoiceName()),
                    ),
                    gap,
                  ],
                  button(
                    _showToolColumn
                        ? Icons.close_rounded
                        : Icons.settings_rounded,
                    'Công cụ đọc',
                    () => setState(() => _showToolColumn = !_showToolColumn),
                    color: BooknewColors.neoInkLight,
                    background: BooknewColors.amberGold,
                  ),
                ],
              ),
            ),
            // Thanh tua trang nằm giữa hai cột nút, giữa hàng với nút tròn.
            Positioned(
              left: 54,
              right: 54,
              bottom: 5,
              child: _PageScrubber(
                value: value.toInt(),
                max: maxValue,
                total: paged ? _pages.length : _chapters.length,
                ink: hudInk,
                // Lật trang thì theo ngón tay; đổi chương đợi thả tay mới tải.
                onDrag:
                    paged ? (v) => setState(() => _pageIndex = v) : null,
                onRelease: (v) {
                  if (!paged && v != _chapterIndex) _goToChapter(v);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Giao phiên ngay khi bấm Back để đĩa hiện trong lúc màn đọc đang trượt ra.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _handOffAudio();
      },
      child: _buildReader(context),
    );
  }

  Widget _buildReader(BuildContext context) {
    final comicPath = _book.sourceFilePath;
    if (_book.isComic && comicPath != null && comicPath.isNotEmpty) {
      return ComicReaderView(
          path: comicPath, title: _book.title, bookId: _book.id);
    }

    // PDF giữ nguyên bản: hiển thị đúng từng trang của tệp.
    final pdfPath = _book.sourceFilePath;
    if (_book.isNativePdf && pdfPath != null && pdfPath.isNotEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        ),
        body: PdfViewer.file(pdfPath),
      );
    }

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
              ? ReaderLinePaginator.pageIndexFor(
                  _pages,
                  _audioController.activeParagraphIndex,
                  _audioController.wordStart >= 0
                      ? _audioController.wordStart
                      : _audioController.startChar)
              : _pageIndex;
          final showReturnToAudioPill = _audioController.isPlaying &&
              _paged &&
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
              ] else if (_settings.paperGrainEnabled &&
                  _settings.theme.textureAsset != null)
                Image.asset(
                  _settings.theme.textureAsset!,
                  fit: BoxFit.cover,
                  opacity: const AlwaysStoppedAnimation(0.6),
                )
              else if (_settings.paperGrainEnabled)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _PaperGrainPainter(isDark: isDark),
                  ),
                ),

              // 2. Main Reading Canvas
              // Viên thuốc nghe hiện thì khung chữ thu lên, không bị che.
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(
                      bottom: isAudioActive ? _listenBarSpace : 0),
                  child: _loading
                    ? Center(
                        child: CircularProgressIndicator(
                            color: _settings.theme.accentColor),
                      )
                    : _paged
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
              ),

              // 3. Floating "Về chỗ đang đọc" pill when user flipped away during TTS
              if (showReturnToAudioPill)
                Positioned(
                  right: 16,
                  bottom: (_showHud ? 66.0 : 26.0) + (isAudioActive ? 64 : 0),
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

              // 5. Các nút tròn nổi như giao diện cũ
              AnimatedPositioned(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                left: 0,
                top: 0,
                right: 0,
                bottom: isAudioActive ? 64 : 0,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: !_showHud
                      ? const SizedBox.shrink()
                      : _buildFloatingHud(context, hudSurface, hudInk),
                ),
              ),
              // 6. Viên thuốc nghe: nảy ra từ chỗ nút nghe, tắt thì co vào.
              Positioned(
                left: 14,
                right: 14,
                bottom: 8,
                child: SafeArea(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 360),
                    reverseDuration: const Duration(milliseconds: 240),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.bottomRight,
                      children: [...previous, if (current != null) current],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        alignment: const Alignment(0.94, 0),
                        scale: CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                          reverseCurve: Curves.easeInCubic,
                        ),
                        child: child,
                      ),
                    ),
                    child: isAudioActive
                        ? KeyedSubtree(
                            key: const ValueKey('listen-bar'),
                            child: SizedBox(
                              width: double.infinity,
                              child: _buildListenBar(context, hudInk),
                            ),
                          )
                        : const SizedBox.shrink(),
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

class _RoundHudButton extends StatelessWidget {
  const _RoundHudButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.ink,
    required this.surface,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color ink;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: NeoDropletButton(
          icon: icon, onTap: onTap, size: 46, iconColor: ink),
    );
  }
}

/// Thanh tua trang giọt nước. Phải nhấn giữ rồi mới kéo được để khỏi chạm nhầm.
class _PageScrubber extends StatefulWidget {
  const _PageScrubber({
    required this.value,
    required this.max,
    required this.total,
    required this.ink,
    required this.onDrag,
    required this.onRelease,
  });

  final int value;
  final int max;
  final int total;
  final Color ink;
  final ValueChanged<int>? onDrag;
  final ValueChanged<int> onRelease;

  @override
  State<_PageScrubber> createState() => _PageScrubberState();
}

class _PageScrubberState extends State<_PageScrubber> {
  static const double _thumb = 20;

  /// Giá trị đang kéo; null khi không giữ.
  int? _drag;
  int _start = 0;

  void _end() {
    final v = _drag;
    if (v == null) return;
    setState(() => _drag = null);
    widget.onRelease(v);
  }

  @override
  Widget build(BuildContext context) {
    final held = _drag != null;
    final shown = (_drag ?? widget.value).clamp(0, widget.max).toInt();
    final frac = widget.max <= 0 ? 0.0 : shown / widget.max;

    return SizedBox(
      height: 36,
      child: Center(
        child: SizedBox(
          height: 27,
          child: NeoLiquidGlassDropletPill(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final span = math.max(1.0, box.maxWidth - _thumb);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          // Chạm hay vuốt nhanh không làm gì cả.
                          onTap: () {},
                          onHorizontalDragStart: (_) {},
                          onLongPressStart: (_) {
                            HapticFeedback.mediumImpact();
                            _start = widget.value;
                            setState(() => _drag = _start);
                          },
                          onLongPressMoveUpdate: (d) {
                            final next = (_start +
                                    d.offsetFromOrigin.dx / span * widget.max)
                                .round()
                                .clamp(0, widget.max)
                                .toInt();
                            if (next == _drag) return;
                            setState(() => _drag = next);
                            widget.onDrag?.call(next);
                          },
                          onLongPressEnd: (_) => _end(),
                          onLongPressCancel: _end,
                          child: Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              const SizedBox.expand(),
                              Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: widget.ink.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              Container(
                                height: 4,
                                width: _thumb / 2 + span * frac,
                                decoration: BoxDecoration(
                                  color: BooknewColors.cobaltBlue
                                      .withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              Positioned(
                                left: span * frac,
                                child: AnimatedScale(
                                  scale: held ? 1.3 : 1,
                                  duration: const Duration(milliseconds: 160),
                                  curve: Curves.easeOutBack,
                                  child: const SizedBox(
                                    width: _thumb,
                                    height: _thumb,
                                    child: NeoLiquidGlassDropletPill(
                                        child: SizedBox.expand()),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${shown + 1}/${widget.total}',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: widget.ink),
                  ),
                ],
              ),
            ),
          ),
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
