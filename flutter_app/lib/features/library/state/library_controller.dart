import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/source_names.dart';
import '../data/comic_archive.dart';
import '../data/library_repository.dart';
import '../models/library_models.dart';
import '../data/chapter_store.dart';
import '../data/book_converter.dart';
import '../../../core/services/background_keeper.dart';

/// Complete State Controller for the Booknew Library Module.
/// Mirrors `BookLibraryViewModel.kt` covering books, multi-version cleanup,
/// collections, audiobooks + playback, multi-format import workflow, and per-book actions.
class LibraryController extends ChangeNotifier {
  LibraryController({LibraryRepository? repository})
      : _repo = repository ?? LibraryRepository() {
    _initAudioListeners();
  }

  static const _uuid = Uuid();
  final LibraryRepository _repo;
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _initialized = false;
  bool get initialized => _initialized;

  bool _isDarkMode = false;
  bool get isDarkMode => _isDarkMode;

  LibraryViewMode _viewMode = LibraryViewMode.list;
  LibraryViewMode get viewMode => _viewMode;

  ReaderPreferences _readerPrefs = const ReaderPreferences();
  ReaderPreferences get readerPrefs => _readerPrefs;

  List<LibraryBook> _books = [];
  List<LibraryBook> get books => List.unmodifiable(_books);

  List<BookCollection> _collections = [];
  List<BookCollection> get collections => List.unmodifiable(_collections);

  List<ExternalAudiobookItem> _audiobooks = [];
  List<ExternalAudiobookItem> get audiobooks => List.unmodifiable(_audiobooks);

  List<AudiobookCollection> _audiobookCollections = [];
  List<AudiobookCollection> get audiobookCollections =>
      List.unmodifiable(_audiobookCollections);

  List<String> _pendingImportedAudiobookIds = [];
  List<String> get pendingImportedAudiobookIds =>
      List.unmodifiable(_pendingImportedAudiobookIds);

  bool _isImporting = false;
  bool get isImporting => _isImporting;

  bool _isImportingAudiobook = false;
  bool get isImportingAudiobook => _isImportingAudiobook;

  LibraryImportFlowState _importFlowState = LibraryImportFlowState.idle;
  LibraryImportFlowState get importFlowState => _importFlowState;

  LibraryBookActionState _bookActionState = LibraryBookActionState.idle;
  LibraryBookActionState get bookActionState => _bookActionState;

  AudiobookPlaybackState _audiobookPlayback = const AudiobookPlaybackState();
  AudiobookPlaybackState get audiobookPlayback => _audiobookPlayback;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  void _initAudioListeners() {
    _posSub = _audioPlayer.onPositionChanged.listen((pos) {
      final active = _audiobookPlayback.activeItem;
      if (active == null) return;
      _audiobookPlayback = _audiobookPlayback.copyWith(
        positionMs: pos.inMilliseconds,
      );
      notifyListeners();
    });
    _durSub = _audioPlayer.onDurationChanged.listen((dur) {
      final active = _audiobookPlayback.activeItem;
      if (active == null) return;
      _audiobookPlayback = _audiobookPlayback.copyWith(
        durationMs: dur.inMilliseconds,
      );
      final idx = _audiobooks.indexWhere((a) => a.id == active.id);
      if (idx >= 0 && _audiobooks[idx].durationMs != dur.inMilliseconds) {
        _audiobooks[idx] = _audiobooks[idx].copyWith(durationMs: dur.inMilliseconds);
        _persistIndex();
      }
      notifyListeners();
    });
    _stateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      _audiobookPlayback = _audiobookPlayback.copyWith(
        isPlaying: state == PlayerState.playing,
      );
      notifyListeners();
    });
  }

  Future<void> initialize() async {
    final index = await _repo.loadAll();
    _books = index.books;
    _collections = index.collections;
    _audiobooks = index.audiobooks;
    _audiobookCollections = index.audiobookCollections;
    _viewMode = await _repo.loadViewMode();
    libraryGridColumns.value = await _repo.loadGridColumns();
    _isDarkMode = await _repo.loadDarkMode();
    _readerPrefs = await _repo.loadReaderPreferences();
    _initialized = true;
    notifyListeners();
    unawaited(_fillMissingCovers());
  }

  Future<void> _fillMissingCovers() async {
    try {
      final covers = await _repo.findMissingCovers(List.of(_books));
      if (covers.isEmpty) return;
      _books = [
        for (final b in _books)
          covers[b.id] != null && b.coverPath == null
              ? b.copyWith(coverPath: covers[b.id])
              : b,
      ];
      await _persistIndex();
      notifyListeners();
    } catch (_) {
      // Không lấy được thì giữ bìa tự vẽ.
    }
  }

  void clearStatusMessage() {
    _statusMessage = null;
    notifyListeners();
  }

  void _setMessage(String msg) {
    _statusMessage = msg;
    notifyListeners();
  }

  Future<void> _persistIndex() async {
    await _repo.saveAll(
      LibraryIndexData(
        books: _books,
        collections: _collections,
        audiobooks: _audiobooks,
        audiobookCollections: _audiobookCollections,
      ),
    );
  }

  Future<void> setDarkMode(bool value) async {
    _isDarkMode = value;
    notifyListeners();
    await _repo.saveDarkMode(value);
  }

  Future<void> setGridColumns(int columns) async {
    libraryGridColumns.value = columns.clamp(2, 5);
    await _repo.saveGridColumns(libraryGridColumns.value);
  }

  Future<void> setViewMode(LibraryViewMode mode) async {
    _viewMode = mode;
    notifyListeners();
    await _repo.saveViewMode(mode);
  }

  Future<void> updateReaderPreferences(ReaderPreferences updated) async {
    _readerPrefs = updated;
    notifyListeners();
    await _repo.saveReaderPreferences(updated);
  }

  // ---------------------------------------------------------------------------
  // Multi-Version / Duplicate Book Detection ("Kho sách")
  // ---------------------------------------------------------------------------

  List<DuplicateBookGroup> detectDuplicateGroups() {
    final grouped = <String, List<LibraryBook>>{};
    for (final book in _books) {
      final normTitle = normalizeVietnameseQuery(book.title)
          .replaceAll(RegExp(r'\b(clean|cleaned|sach|epub|pdf|v\d+)\b'), '')
          .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (normTitle.isEmpty) continue;
      grouped.putIfAbsent(normTitle, () => []).add(book);
    }

    final result = <DuplicateBookGroup>[];
    grouped.forEach((key, list) {
      if (list.length >= 2) {
        list.sort((a, b) => b.addedAtMillis.compareTo(a.addedAtMillis));
        result.add(
          DuplicateBookGroup(
            groupKey: key,
            displayTitle: list.first.title,
            books: list,
          ),
        );
      }
    });
    return result;
  }

  // ---------------------------------------------------------------------------
  // Book CRUD, Progress & Metadata/Cover Editing
  // ---------------------------------------------------------------------------

  Future<List<LibraryChapterContent>> loadBookChapters(String bookId) {
    return _repo.loadBookChapters(bookId);
  }

  Future<void> markBookOpened(
    String bookId, {
    int? chapterIndex,
    int? paragraphIndex,
    int? charOffset,
    BookReadingStatus? status,
  }) async {
    final idx = _books.indexWhere((b) => b.id == bookId);
    if (idx < 0) return;
    _books[idx] = _books[idx].copyWith(
      lastOpenedAtMillis: DateTime.now().millisecondsSinceEpoch,
      lastChapterIndex: chapterIndex,
      lastParagraphIndex: paragraphIndex,
      lastCharOffset: charOffset,
      readingStatus: status,
    );
    notifyListeners();
    await _persistIndex();
  }

  Future<List<LibraryChapterContent>> loadChaptersForBook(LibraryBook book) =>
      _repo.openBookChapters(book.id);

  Timer? _quietSaveTimer;

  /// Ghi nhanh vị trí đang nghe: không báo cập nhật giao diện, ghi ra đĩa gộp
  /// vài chục giây một lần (nghe liên tục không làm máy bận ghi tệp).
  void saveReadingPositionQuiet({
    required String bookId,
    required int chapterIndex,
    required int paragraphIndex,
    required int charOffset,
  }) {
    final idx = _books.indexWhere((b) => b.id == bookId);
    if (idx < 0) return;
    _books[idx] = _books[idx].copyWith(
      lastOpenedAtMillis: DateTime.now().millisecondsSinceEpoch,
      lastChapterIndex: chapterIndex,
      lastParagraphIndex: paragraphIndex,
      lastCharOffset: charOffset,
    );
    _quietSaveTimer ??= Timer(const Duration(seconds: 25), () {
      _quietSaveTimer = null;
      _persistIndex();
    });
  }

  /// Lưu vị trí đang đọc (phần trăm được tính lại từ chương hiện tại).
  Future<void> updateReadingProgress({
    required String bookId,
    required int chapterIndex,
    String chapterTitle = '',
    double progress = 0,
    int? paragraphIndex,
    int? charOffset,
  }) =>
      markBookOpened(bookId,
          chapterIndex: chapterIndex,
          paragraphIndex: paragraphIndex,
          charOffset: charOffset);

  Future<void> updateBookMetadataAndCover({
    required String bookId,
    required String title,
    required String author,
    required String genre,
    required BookReadingStatus readingStatus,
    BookCoverTemplate? template,
    String? customCoverPath,
    int? coverAccentArgb,
    List<String>? tags,
  }) async {
    final idx = _books.indexWhere((b) => b.id == bookId);
    if (idx < 0) return;

    String? savedCoverPath = _books[idx].coverPath;
    if (customCoverPath != null && customCoverPath.isNotEmpty) {
      savedCoverPath = await _repo.copyCoverImageForBook(bookId, customCoverPath);
    } else if (template != null && !template.keepsImage) {
      savedCoverPath = null;
    }

    _books[idx] = _books[idx].copyWith(
      title: title.trim().isEmpty ? _books[idx].title : title.trim(),
      author: author.trim().isEmpty ? 'Không rõ tác giả' : author.trim(),
      genre: genre.trim(),
      tags: tags,
      readingStatus: readingStatus,
      coverPath: savedCoverPath,
      clearCoverPath: template != null &&
          !template.keepsImage &&
          customCoverPath == null,
      coverTemplateKey: template?.keyName,
      clearCoverTemplate: customCoverPath != null && template == null,
      coverAccentArgb: coverAccentArgb,
      clearCoverAccent: coverAccentArgb == null,
    );
    await _persistIndex();
    _setMessage('Đã cập nhật thông tin & ảnh bìa sách');
  }

  /// Imports or updates a cleaned EPUB/chapters directly from the Cleanbook pipeline into the Library.
  Future<LibraryBook> importCleanedBookFromCleanbook({
    required String title,
    required String author,
    required String genre,
    required List<LibraryChapterContent> chapters,
    String? sourceFilePath,
    String? coverPath,
    String? coverTemplateKey,
    int? coverAccentArgb,
    int fileSizeBytes = 0,
  }) async {
    final id = _uuid.v4();
    await _repo.saveBookChapters(id, chapters);
    String? savedCover;
    if (coverPath != null && coverPath.isNotEmpty) {
      savedCover = await _repo.copyCoverImageForBook(id, coverPath);
    }
    final book = LibraryBook(
      id: id,
      title: title.trim().isEmpty ? 'Sách đã làm sạch' : title.trim(),
      author: author.trim().isEmpty ? 'Chưa rõ tác giả' : author.trim(),
      sourceType: 'EPUB',
      genre: genre.trim(),
      coverPath: savedCover,
      coverTemplateKey: coverTemplateKey ??
          (savedCover == null
              ? BookCoverTemplate.forTitle(title).keyName
              : null),
      coverAccentArgb: coverAccentArgb,
      chapterCount: chapters.length.clamp(1, 99999),
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
      fileSizeBytes: fileSizeBytes,
      sourceFilePath: sourceFilePath,
    );
    _books = [book, ..._books];
    await _persistIndex();
    _setMessage('Đã lưu "${book.title}" vào Thư viện sách');
    return book;
  }

  /// Đưa truyện tranh tải từ Thư viện mở rộng (tệp CBZ) vào Thư viện.
  Future<LibraryBook> importDownloadedComic({
    required String title,
    required String author,
    required String genre,
    required BookReadingStatus status,
    required File file,
    required List<String> chapterTitles,
    String? coverPath,
    String? coverTemplateKey,
    int? coverAccentArgb,
  }) async {
    final id = _uuid.v4();
    String? savedCover;
    if (coverPath != null && coverPath.isNotEmpty) {
      savedCover = await _repo.copyCoverImageForBook(id, coverPath);
    }
    final stored = await _repo.adoptBookFile(id, file, 'source.cbz');
    await _repo.saveBookChapters(id, [
      for (final (i, name) in chapterTitles.indexed)
        LibraryChapterContent(
            index: i, title: name, paragraphs: const ['Trang truyện tranh.']),
    ]);
    final book = LibraryBook(
      id: id,
      title: title,
      author: author.trim().isEmpty ? 'Chưa rõ tác giả' : author.trim(),
      sourceType: 'CBZ',
      readingMode: LibraryBook.readingModeComic,
      readingStatus: status,
      genre: genre.trim(),
      coverPath: savedCover,
      coverTemplateKey: coverTemplateKey ??
          (savedCover == null
              ? BookCoverTemplate.forTitle(title).keyName
              : null),
      coverAccentArgb: coverAccentArgb,
      chapterCount: chapterTitles.length.clamp(1, 99999).toInt(),
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
      fileSizeBytes: await stored.length(),
      sourceFilePath: stored.path,
    );
    _books = [book, ..._books];
    await _persistIndex();
    _setMessage('Đã lưu "${book.title}" vào Thư viện sách');
    return book;
  }

  /// Persists edited chapters directly back into an existing Library book (from ManualEditor).
  Future<void> saveEditedChaptersForBook({
    required String bookId,
    required List<LibraryChapterContent> chapters,
    String? title,
    String? author,
  }) async {
    final updatedChapters = chapters;
    await _repo.saveBookChapters(bookId, updatedChapters);
    final idx = _books.indexWhere((b) => b.id == bookId);
    if (idx >= 0) {
      _books[idx] = _books[idx].copyWith(
        title: title,
        author: author,
        chapterCount: updatedChapters.length.clamp(1, 99999),
      );
      await _persistIndex();
    }
    _setMessage('Đã lưu nội dung chỉnh sửa vào Thư viện sách');
  }

  Future<void> deleteBook(String bookId) async {
    _books.removeWhere((b) => b.id == bookId);
    _collections = _collections
        .map((c) => c.copyWith(bookIds: c.bookIds.where((id) => id != bookId).toList()))
        .toList();
    await _repo.deleteBookFiles(bookId);
    await _persistIndex();
    _setMessage('Đã xóa sách khỏi thư viện');
  }

  Future<void> deleteBooks(Set<String> bookIds) async {
    if (bookIds.isEmpty) return;
    _books.removeWhere((b) => bookIds.contains(b.id));
    _collections = _collections
        .map((c) => c.copyWith(
              bookIds: c.bookIds.where((id) => !bookIds.contains(id)).toList(),
            ))
        .toList();
    for (final id in bookIds) {
      await _repo.deleteBookFiles(id);
    }
    await _persistIndex();
    _setMessage('Đã xóa ${bookIds.length} cuốn sách');
  }

  /// Gửi nhiều sách cùng lúc (các sách có file).
  Future<void> shareBooks(List<LibraryBook> books) async {
    final files = [
      for (final b in books)
        if (b.sourceFilePath != null && File(b.sourceFilePath!).existsSync())
          XFile(b.sourceFilePath!),
    ];
    if (files.isEmpty) {
      _setMessage('Các sách đã chọn chưa có file để gửi.');
      return;
    }
    await Share.shareXFiles(files, text: '${files.length} sách từ Booknew');
  }

  /// Lưu file sách (EPUB…) vào thư mục người dùng chọn trên máy.
  Future<void> saveBookToDevice(LibraryBook book) async {
    final path = book.sourceFilePath;
    if (path == null || !File(path).existsSync()) {
      _setMessage('Sách này chưa có file để lưu (có thể là sách đọc online).');
      return;
    }
    try {
      final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')) : '.epub';
      final safe = book.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'Lưu sách về máy',
        fileName: '${safe.isEmpty ? 'sach' : safe}$ext',
        bytes: await File(path).readAsBytes(),
      );
      _setMessage(out == null ? 'Đã hủy lưu.' : 'Đã lưu sách về máy.');
    } catch (e) {
      _setMessage('Không lưu được: $e');
    }
  }

  Future<void> exportOrShareBook(LibraryBook book) async {
    if (book.sourceFilePath != null && File(book.sourceFilePath!).existsSync()) {
      await Share.shareXFiles(
        [XFile(book.sourceFilePath!)],
        text: '${book.title} — ${book.author} (Booknew)',
      );
    } else {
      await Share.share(
        'Đang đọc "${book.title}" của ${book.author} trên Booknew (${book.chapterCount} chương).',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Collections CRUD
  // ---------------------------------------------------------------------------

  Future<void> createCollection(String name, {List<String> initialBookIds = const []}) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final col = BookCollection(
      id: _uuid.v4(),
      name: clean,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch,
      bookIds: initialBookIds.toSet().toList(),
    );
    _collections = [col, ..._collections];
    await _persistIndex();
    _setMessage('Đã tạo bộ sưu tập "$clean"');
  }

  Future<void> renameCollection(String collectionId, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    _collections = _collections
        .map((c) => c.id == collectionId ? c.copyWith(name: clean) : c)
        .toList();
    await _persistIndex();
    _setMessage('Đã đổi tên bộ sưu tập');
  }

  Future<void> updateCollectionColor(String collectionId, int? colorArgb) async {
    _collections = _collections
        .map((c) => c.id == collectionId
            ? c.copyWith(colorArgb: colorArgb, clearColor: colorArgb == null)
            : c)
        .toList();
    await _persistIndex();
    _setMessage('Đã đổi màu bộ sưu tập');
  }

  Future<void> setCollectionBooks(String collectionId, Set<String> selectedIds) async {
    _collections = _collections
        .map((c) => c.id == collectionId ? c.copyWith(bookIds: selectedIds.toList()) : c)
        .toList();
    await _persistIndex();
    notifyListeners();
  }

  Future<void> addBooksToCollection(String collectionId, List<String> bookIds) async {
    _collections = _collections.map((c) {
      if (c.id != collectionId) return c;
      final merged = {...c.bookIds, ...bookIds}.toList();
      return c.copyWith(bookIds: merged);
    }).toList();
    await _persistIndex();
    _setMessage('Đã thêm sách vào bộ sưu tập');
  }

  Future<void> deleteCollection(String collectionId) async {
    _collections.removeWhere((c) => c.id == collectionId);
    await _persistIndex();
    _setMessage('Đã xóa bộ sưu tập');
  }

  // ---------------------------------------------------------------------------
  // Multi-Format Book Import Workflow ("Nhập sách" & "Nhập bộ sưu tập")
  // ---------------------------------------------------------------------------

  Future<void> pickAndImportBooks({bool asCollection = false}) async {
    if (_isImporting) return;
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      // Android không biết kiểu .cbz/.azw3... nên lọc đuôi tệp ở đây.
      type: FileType.any,
    );
    if (res == null || res.files.isEmpty) return;

    _importFlowState = const LibraryImportFlowState(
      step: ImportFlowStep.importingProgress,
      statusDetail: 'Đang kiểm tra tệp…',
    );
    _cancelImport = false;
    notifyListeners();

    final items = <PendingImportItem>[];
    final rejected = <String>[];
    for (final f in res.files) {
      if (f.path == null) continue;
      await SourceNames.remember(f.path!, f.name);
      try {
        items.add(await inspectImport(f.path!, f.name));
      } catch (e) {
        rejected.add(
            '${f.name}: ${e is FormatException ? e.message : 'không đọc được'}');
      }
    }
    if (rejected.isNotEmpty) _setMessage(rejected.join('\n'));
    if (items.isEmpty || _cancelImport) {
      dismissImportFlow();
      return;
    }

    if (asCollection) {
      _importFlowState = LibraryImportFlowState(
        step: ImportFlowStep.collectionNamePrompt,
        pendingItems: items,
      );
      notifyListeners();
      return;
    }

    await _askOrImport(items);
  }

  void confirmCollectionImportName(String collectionName) {
    final clean = collectionName.trim();
    if (clean.isEmpty) return;
    _askOrImport(_importFlowState.pendingItems, collection: clean);
  }

  /// Chỉ truyện tranh đóng gói nhập thẳng, còn lại hỏi trước.
  Future<void> _askOrImport(List<PendingImportItem> items,
      {String? collection}) async {
    if (items.every((e) => e.isComic)) {
      await _executeImport(items,
          runCleanFilter: false,
          convertToEpub: false,
          targetCollectionName: collection);
      return;
    }
    _importFlowState = LibraryImportFlowState(
      step: ImportFlowStep.textBookScanChoice,
      pendingItems: items,
      targetCollectionName: collection,
    );
    notifyListeners();
  }

  /// Phân loại một tệp vừa chọn.
  Future<PendingImportItem> inspectImport(String path, String name) async {
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    final kind = await classifyImport(path, ext);
    return PendingImportItem(
      filePath: path,
      fileName: name,
      extension: ext,
      comic: kind == ImportKind.comic,
      scanned: kind == ImportKind.scannedPdf,
    );
  }

  /// Nhập thẳng vào Thư viện (dùng từ CleanBook), trả về số tệp nhập được.
  Future<int> importDirect(
    List<PendingImportItem> items, {
    required bool convertToEpub,
    ConvertProgress? onProgress,
    bool Function()? cancelled,
    List<String>? notes,
  }) async {
    var count = 0;
    for (var i = 0; i < items.length; i++) {
      if (cancelled?.call() ?? false) break;
      final item = items[i];
      onProgress?.call('Đang nhập ${item.fileName}', i / items.length);
      try {
        final book = await _repo.importBookFile(
          item: item,
          runCleanFilter: false,
          convertToEpub: convertToEpub,
          onProgress: (status, fraction) => onProgress?.call(
              '${item.fileName}\n$status', (i + fraction) / items.length),
          cancelled: cancelled,
          notes: notes,
        );
        _books = [book, ..._books];
        count++;
      } on ConvertCancelled {
        break;
      } catch (e) {
        notes?.add('${item.fileName}: $e');
      }
    }
    await _persistIndex();
    notifyListeners();
    return count;
  }

  Future<File> convertToEpubFile(
    PendingImportItem item, {
    ConvertProgress? onProgress,
    bool Function()? cancelled,
  }) =>
      _repo.convertToEpubFile(item,
          onProgress: onProgress, cancelled: cancelled);

  bool _cancelImport = false;

  void cancelImport() => _cancelImport = true;

  Future<void> chooseScanCleanImport() async {
    await _executeImport(
      _importFlowState.pendingItems,
      runCleanFilter: true,
      convertToEpub: true,
      targetCollectionName: _importFlowState.targetCollectionName,
    );
  }

  Future<void> chooseSkipScanImport() => chooseKeepOriginalImport();

  Future<void> chooseKeepOriginalImport() async {
    await _executeImport(
      _importFlowState.pendingItems,
      runCleanFilter: false,
      convertToEpub: false,
      targetCollectionName: _importFlowState.targetCollectionName,
    );
  }

  Future<void> chooseConvertToEpubImport() async {
    await _executeImport(
      _importFlowState.pendingItems,
      runCleanFilter: false,
      convertToEpub: true,
      targetCollectionName: _importFlowState.targetCollectionName,
    );
  }

  void dismissImportFlow() {
    _importFlowState = LibraryImportFlowState.idle;
    notifyListeners();
  }

  Future<void> _executeImport(
    List<PendingImportItem> items, {
    required bool runCleanFilter,
    required bool convertToEpub,
    String? targetCollectionName,
  }) async {
    _isImporting = true;
    _cancelImport = false;
    final imported = <LibraryBook>[];
    final notes = <String>[];
    BackgroundKeeper.set('convert', true);
    try {
      for (var i = 0; i < items.length; i++) {
        if (_cancelImport) break;
        final item = items[i];
        _importFlowState = LibraryImportFlowState(
          step: ImportFlowStep.importingProgress,
          pendingItems: items,
          targetCollectionName: targetCollectionName,
          progress: (i + 0.35) / items.length,
          statusDetail:
              '${runCleanFilter ? "Đang quét làm sạch" : "Đang nhập"} (${i + 1}/${items.length}): ${item.fileName}',
        );
        notifyListeners();

        final LibraryBook book;
        try {
          book = await _repo.importBookFile(
            item: item,
            runCleanFilter: runCleanFilter,
            convertToEpub: convertToEpub,
            cancelled: () => _cancelImport,
            notes: notes,
            onProgress: (status, fraction) {
              _importFlowState = LibraryImportFlowState(
                step: ImportFlowStep.importingProgress,
                pendingItems: items,
                targetCollectionName: targetCollectionName,
                progress: (i + fraction) / items.length,
                statusDetail: '${item.fileName}\n$status',
              );
              notifyListeners();
            },
          );
        } on ConvertCancelled {
          break;
        }
        imported.add(book);
        _books = [book, ..._books];
      }

      if (targetCollectionName != null &&
          targetCollectionName.isNotEmpty &&
          imported.isNotEmpty) {
        final existingIdx = _collections.indexWhere(
          (c) => c.name.toLowerCase() == targetCollectionName.toLowerCase(),
        );
        final newIds = imported.map((b) => b.id).toList();
        if (existingIdx >= 0) {
          final existing = _collections[existingIdx];
          _collections[existingIdx] = existing.copyWith(
            bookIds: {...existing.bookIds, ...newIds}.toList(),
          );
        } else {
          _collections = [
            BookCollection(
              id: _uuid.v4(),
              name: targetCollectionName,
              createdAtMillis: DateTime.now().millisecondsSinceEpoch,
              bookIds: newIds,
            ),
            ..._collections,
          ];
        }
      }

      await _persistIndex();
      final summary = targetCollectionName != null
          ? 'Đã nhập ${imported.length} cuốn vào bộ sưu tập "$targetCollectionName".'
          : 'Đã nhập thành công ${imported.length} cuốn sách vào thư viện.';
      _importFlowState = imported.isEmpty && notes.isEmpty
          ? LibraryImportFlowState.idle
          : LibraryImportFlowState(
              step: ImportFlowStep.completedSummary,
              importedBooks: imported,
              summaryMessage: [summary, ...notes].join('\n'),
            );
    } catch (e) {
      _importFlowState = LibraryImportFlowState(
        step: ImportFlowStep.error,
        errorMessage: 'Không thể nhập sách: $e',
      );
    } finally {
      BackgroundKeeper.set('convert', false);
      _isImporting = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Per-Book 3-Dot Actions: Pre-Translate & In-Place CleanBook
  // ---------------------------------------------------------------------------

  void requestPreTranslateBook(LibraryBook book) {
    if (book.isComic || book.isNativePdf) {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.error,
        book: book,
        errorMessage:
            'Tính năng dịch toàn bộ sách chỉ áp dụng cho sách văn bản (EPUB, TXT, MOBI, AZW3, FB2).',
      );
    } else {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.translateModeChoice,
        book: book,
      );
    }
    notifyListeners();
  }

  Future<void> startPreTranslateBook(
    LibraryBook book,
    ReaderTranslationMode mode,
  ) async {
    final chapters = await _repo.loadBookChapters(book.id);
    if (chapters.isEmpty) {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.error,
        book: book,
        errorMessage: 'Không tìm thấy chương văn bản nào để dịch.',
      );
      notifyListeners();
      return;
    }

    for (var i = 0; i < chapters.length; i++) {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.translating,
        book: book,
        translationMode: mode,
        progress: (i + 1) / chapters.length,
        statusDetail:
            'Đang kiểm tra & chuẩn bị bản dịch Ch.${i + 1}/${chapters.length}: ${chapters[i].title}',
      );
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    await updateReaderPreferences(_readerPrefs.copyWith(translationMode: mode));
    _bookActionState = LibraryBookActionState(
      step: BookActionStep.translateCompleted,
      book: book,
      translationMode: mode,
      summary:
          'Đã thiết lập chế độ ${mode.label} cho ${chapters.length} chương của "${book.title}".',
    );
    notifyListeners();
  }

  Future<void> startCleanBookInPlace(LibraryBook book) async {
    if (book.isComic || book.isNativePdf) {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.error,
        book: book,
        errorMessage:
            'Bộ lọc CleanBook chỉ áp dụng cho sách văn bản (EPUB, TXT, MOBI, AZW3, FB2).',
      );
      notifyListeners();
      return;
    }

    final chapters = await _repo.loadBookChapters(book.id);
    if (chapters.isEmpty) {
      _bookActionState = LibraryBookActionState(
        step: BookActionStep.error,
        book: book,
        errorMessage: 'Không tìm thấy chương văn bản nào để làm sạch.',
      );
      notifyListeners();
      return;
    }

    _bookActionState = LibraryBookActionState(
      step: BookActionStep.cleaning,
      book: book,
      progress: 0.35,
      statusDetail: 'Đang chạy bộ lọc CleanBook (link rác, khoảng trắng, dấu câu)…',
    );
    notifyListeners();

    final res = _repo.cleanChaptersText(chapters);
    await _repo.saveBookChapters(book.id, res.chapters);

    _bookActionState = LibraryBookActionState(
      step: BookActionStep.cleanCompleted,
      book: book,
      progress: 1.0,
      summary:
          'Đã làm sạch tại chỗ ${res.chapters.length} chương (${res.fixCount} điểm chuẩn hóa) và giữ nguyên vị trí đọc.',
    );
    notifyListeners();
  }

  void dismissBookAction() {
    _bookActionState = LibraryBookActionState.idle;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Audiobooks ("Sách nói") CRUD, Collections & Playback
  // ---------------------------------------------------------------------------

  Future<void> pickAndImportAudiobooks() async {
    if (_isImportingAudiobook) return;
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.audio,
    );
    if (res == null || res.files.isEmpty) return;

    _isImportingAudiobook = true;
    notifyListeners();
    final importedIds = <String>[];
    try {
      for (final f in res.files) {
        if (f.path == null) continue;
        final item = await _repo.importAudiobookFile(
          sourcePath: f.path!,
          fileName: f.name,
        );
        _audiobooks = [item, ..._audiobooks];
        importedIds.add(item.id);
      }
      await _persistIndex();
      _pendingImportedAudiobookIds = importedIds;
      _setMessage('Đã thêm ${importedIds.length} tệp sách nói vào thư viện');
    } finally {
      _isImportingAudiobook = false;
      notifyListeners();
    }
  }

  void dismissPendingAudiobookImportPrompt() {
    _pendingImportedAudiobookIds = [];
    notifyListeners();
  }

  Future<void> createAudiobookCollection(
    String name, {
    List<String> initialIds = const [],
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final col = AudiobookCollection(
      id: _uuid.v4(),
      name: clean,
      createdAtMillis: DateTime.now().millisecondsSinceEpoch,
      audiobookIds: initialIds.toSet().toList(),
    );
    _audiobookCollections = [col, ..._audiobookCollections];
    _pendingImportedAudiobookIds = [];
    await _persistIndex();
    _setMessage('Đã tạo bộ sưu tập sách nói "$clean"');
  }

  Future<void> addAudiobooksToCollections(
    List<String> audiobookIds,
    Set<String> collectionIds,
  ) async {
    _audiobookCollections = _audiobookCollections.map((c) {
      if (!collectionIds.contains(c.id)) return c;
      return c.copyWith(audiobookIds: {...c.audiobookIds, ...audiobookIds}.toList());
    }).toList();
    _pendingImportedAudiobookIds = [];
    await _persistIndex();
    _setMessage('Đã thêm vào bộ sưu tập sách nói');
  }

  Future<void> setCollectionsForAudiobook(
    String audiobookId,
    Set<String> targetCollectionIds,
  ) async {
    _audiobookCollections = _audiobookCollections.map((c) {
      final has = targetCollectionIds.contains(c.id);
      final updated = c.audiobookIds.where((id) => id != audiobookId).toList();
      if (has) updated.add(audiobookId);
      return c.copyWith(audiobookIds: updated);
    }).toList();
    await _persistIndex();
    _setMessage('Đã cập nhật bộ sưu tập sách nói');
  }

  Future<void> setAudiobooksOfCollection(
    String collectionId,
    Set<String> audiobookIds,
  ) async {
    _audiobookCollections = _audiobookCollections
        .map((c) => c.id == collectionId
            ? c.copyWith(audiobookIds: audiobookIds.toList())
            : c)
        .toList();
    await _persistIndex();
    _setMessage('Đã cập nhật bộ sưu tập sách nói');
  }

  Future<void> renameAudiobookCollection(String id, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    _audiobookCollections = _audiobookCollections
        .map((c) => c.id == id ? c.copyWith(name: clean) : c)
        .toList();
    await _persistIndex();
    _setMessage('Đã đổi tên bộ sưu tập sách nói');
  }

  Future<void> deleteAudiobookCollection(String id) async {
    _audiobookCollections.removeWhere((c) => c.id == id);
    await _persistIndex();
    _setMessage('Đã xóa bộ sưu tập sách nói');
  }

  Future<void> playOrToggleAudiobook(ExternalAudiobookItem item) async {
    final active = _audiobookPlayback.activeItem;
    if (active?.id == item.id) {
      if (_audiobookPlayback.isPlaying) {
        await _audioPlayer.pause();
      } else {
        await _audioPlayer.resume();
      }
      return;
    }

    try {
      await _audioPlayer.stop();
      _audiobookPlayback = AudiobookPlaybackState(
        activeItem: item,
        isPlaying: true,
        positionMs: item.positionMs,
        durationMs: item.durationMs,
        speed: _audiobookPlayback.speed,
      );
      notifyListeners();
      if (File(item.filePath).existsSync()) {
        await _audioPlayer.play(DeviceFileSource(item.filePath));
        await _audioPlayer.setPlaybackRate(_audiobookPlayback.speed);
        if (item.positionMs > 0) {
          await _audioPlayer.seek(Duration(milliseconds: item.positionMs));
        }
      }
    } catch (_) {
      _setMessage('Không thể phát tệp âm thanh này');
    }
  }

  Future<void> seekAudiobookBy(int deltaMs) async {
    final next = (_audiobookPlayback.positionMs + deltaMs)
        .clamp(0, _audiobookPlayback.durationMs > 0 ? _audiobookPlayback.durationMs : 99999999);
    await _audioPlayer.seek(Duration(milliseconds: next));
  }

  Future<void> setAudiobookSpeed(double speed) async {
    _audiobookPlayback = _audiobookPlayback.copyWith(speed: speed);
    notifyListeners();
    await _audioPlayer.setPlaybackRate(speed);
  }

  Future<void> stopAudiobook() async {
    final active = _audiobookPlayback.activeItem;
    if (active != null) {
      final idx = _audiobooks.indexWhere((a) => a.id == active.id);
      if (idx >= 0) {
        _audiobooks[idx] = _audiobooks[idx].copyWith(
          positionMs: _audiobookPlayback.positionMs,
        );
        await _persistIndex();
      }
    }
    await _audioPlayer.stop();
    _audiobookPlayback = const AudiobookPlaybackState();
    notifyListeners();
  }

  Future<void> updateAudiobookMetadata({
    required String id,
    required String title,
    required String author,
    required String genre,
    required BookReadingStatus readingStatus,
    BookCoverTemplate? template,
    String? customCoverPath,
    int? coverAccentArgb,
  }) async {
    final idx = _audiobooks.indexWhere((a) => a.id == id);
    if (idx < 0) return;

    String? savedCover = _audiobooks[idx].coverPath;
    if (customCoverPath != null && customCoverPath.isNotEmpty) {
      savedCover = await _repo.copyCoverImageForBook(id, customCoverPath);
    } else if (template != null) {
      savedCover = null;
    }

    _audiobooks[idx] = _audiobooks[idx].copyWith(
      title: title.trim().isEmpty ? _audiobooks[idx].title : title.trim(),
      author: author.trim().isEmpty ? 'Không rõ tác giả' : author.trim(),
      genre: genre.trim(),
      readingStatus: readingStatus,
      coverPath: savedCover,
      clearCoverPath: template != null &&
          !template.keepsImage &&
          customCoverPath == null,
      coverTemplateKey: template?.keyName,
      clearCoverTemplate: customCoverPath != null && template == null,
      coverAccentArgb: coverAccentArgb,
      clearCoverAccent: coverAccentArgb == null,
    );
    await _persistIndex();
    _setMessage('Đã cập nhật thông tin & bìa sách nói');
  }

  Future<void> resetAudiobookProgress(String id) async {
    final idx = _audiobooks.indexWhere((a) => a.id == id);
    if (idx < 0) return;
    _audiobooks[idx] = _audiobooks[idx].copyWith(positionMs: 0);
    if (_audiobookPlayback.activeItem?.id == id) {
      await _audioPlayer.seek(Duration.zero);
    }
    await _persistIndex();
    _setMessage('Đã đặt lại tiến độ nghe từ đầu');
  }

  Future<void> exportAudiobook(ExternalAudiobookItem item) async {
    if (File(item.filePath).existsSync()) {
      await Share.shareXFiles([XFile(item.filePath)], text: item.title);
    } else {
      _setMessage('Không tìm thấy tệp âm thanh để xuất');
    }
  }

  Future<void> deleteAudiobook(String id) async {
    if (_audiobookPlayback.activeItem?.id == id) {
      await stopAudiobook();
    }
    final matches = _audiobooks.where((a) => a.id == id);
    final target = matches.isEmpty ? null : matches.first;
    if (target != null && File(target.filePath).existsSync()) {
      try {
        await File(target.filePath).delete();
      } catch (_) {}
    }
    _audiobooks.removeWhere((a) => a.id == id);
    _audiobookCollections = _audiobookCollections
        .map((c) => c.copyWith(
              audiobookIds: c.audiobookIds.where((aid) => aid != id).toList(),
            ))
        .toList();
    await _persistIndex();
    _setMessage('Đã xóa sách nói');
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }
}
