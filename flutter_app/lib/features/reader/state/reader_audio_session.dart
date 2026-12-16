import 'package:flutter/foundation.dart';
import '../../library/data/chapter_store.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../models/reader_models.dart';
import '../services/translation_service.dart';
import 'reader_audio_controller.dart';

/// Giữ phiên nghe sách sống tiếp sau khi thoát màn đọc (đĩa than ở màn chính).
/// Chỉ giữ phiên khi không có màn đọc nào đang dùng nó.
class ReaderAudioSession extends ChangeNotifier {
  ReaderAudioSession._();
  static final ReaderAudioSession instance = ReaderAudioSession._();

  ReaderAudioController? controller;
  BookTranslator? translator;
  LibraryBook? book;
  LibraryController? _library;
  List<LibraryChapterContent> _chapters = const [];
  int chapterIndex = 0;

  bool get active {
    final c = controller;
    return c != null && (c.isPlaying || c.isPaused);
  }

  void keep({
    required ReaderAudioController controller,
    required BookTranslator translator,
    required LibraryBook book,
    required LibraryController library,
    required List<LibraryChapterContent> chapters,
    required int chapterIndex,
  }) {
    this.controller = controller;
    this.translator = translator;
    this.book = book;
    _library = library;
    _chapters = chapters;
    this.chapterIndex = chapterIndex;
    controller.onParagraphChanged = null;
    controller.onError = null;
    controller.onRequestNextChapter = _nextChapter;
    controller.chapterAfter =
        (current) => paragraphsAfter(_chapters, current);
    controller.onChapterContinued = _followChapter;
    controller.addListener(notifyListeners);
    controller.addListener(_savePosition);
    // Gọi sau khung hình vì màn đọc đang được hủy.
    Future<void>.microtask(notifyListeners);
  }

  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  /// Nghe nền: cứ vài giây ghi lại đúng chữ đang đọc.
  void _savePosition() {
    final c = controller;
    final b = book;
    final pos = c?.listenPosition;
    if (c == null || b == null || pos == null || !c.isPlaying) return;
    final now = DateTime.now();
    if (now.difference(_lastSave).inSeconds < 4) return;
    _lastSave = now;
    _library?.saveReadingPositionQuiet(
      bookId: b.id,
      chapterIndex: chapterIndex,
      paragraphIndex: pos.$1,
      charOffset: pos.$2,
    );
  }

  void _nextChapter() {
    final c = controller;
    if (c == null || book == null) return;
    if (chapterIndex + 1 >= _chapters.length) {
      c.stop();
      return;
    }
    final next = chapterIndex + 1;
    c.updateChapterParagraphs(_chapters[next].paragraphs, autoPlay: true);
    _moveTo(next);
  }

  /// Giọng đọc đã tự nối sang chương sau: chỉ ghi lại vị trí.
  void _followChapter(List<String> paragraphs) {
    final i = chapterIndexOf(_chapters, paragraphs);
    if (i >= 0) _moveTo(i);
  }

  void _moveTo(int index) {
    final b = book;
    if (b == null) return;
    chapterIndex = index;
    final lazy = _chapters;
    if (lazy is LazyChapters) lazy.focus(index);
    _library?.updateReadingProgress(
      bookId: b.id,
      chapterIndex: index,
      chapterTitle: _chapters[index].title,
      progress: (index / _chapters.length).clamp(0.0, 1.0),
      paragraphIndex: 0,
      charOffset: 0,
    );
  }

  /// Studio đổi giọng trong lúc đang nghe nền: áp dụng ngay.
  Future<void> apply(AdvancedReaderSettings settings) async =>
      controller?.updateSettings(settings);

  /// Tạm dừng nghe nền để không chồng tiếng (khi nghe thử giọng).
  Future<void> pause() async {
    final c = controller;
    if (c != null && c.isPlaying) await c.pause();
  }

  /// Trả phiên cho màn đọc.
  void release() {
    controller?.removeListener(notifyListeners);
    controller?.removeListener(_savePosition);
    controller = null;
    translator = null;
    book = null;
    _chapters = const [];
    Future<void>.microtask(notifyListeners);
  }

  /// Mở cuốn khác thì dừng hẳn phiên cũ (máy đọc dùng chung một bộ giọng).
  void end() {
    final c = controller;
    final t = translator;
    release();
    c?.dispose();
    t?.close();
  }
}
