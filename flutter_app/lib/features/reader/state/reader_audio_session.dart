import 'package:flutter/foundation.dart';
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
    controller.addListener(notifyListeners);
    // Gọi sau khung hình vì màn đọc đang được hủy.
    Future<void>.microtask(notifyListeners);
  }

  void _nextChapter() {
    final c = controller;
    final b = book;
    if (c == null || b == null) return;
    if (chapterIndex + 1 >= _chapters.length) {
      c.stop();
      return;
    }
    chapterIndex++;
    final chapter = _chapters[chapterIndex];
    c.updateChapterParagraphs(chapter.paragraphs, autoPlay: true);
    _library?.updateReadingProgress(
      bookId: b.id,
      chapterIndex: chapterIndex,
      chapterTitle: chapter.title,
      progress: (chapterIndex / _chapters.length).clamp(0.0, 1.0),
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
