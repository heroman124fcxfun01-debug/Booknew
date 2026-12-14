import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../cleanbook/data/cleanbook_pipeline.dart';
import '../../cleanbook/models/cleanbook_models.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../data/wde_html_scraper.dart';
import '../models/wde_models.dart';

/// Complete WDE (Web Download EPUB) & Community Library Controller.
class WdeController extends ChangeNotifier {
  WdeController({
    required this.libraryController,
    WdeHtmlScraper? scraper,
  }) : _scraper = scraper ?? WdeHtmlScraper();

  static const _uuid = Uuid();
  static const _keyTabs = 'wde_tabs_v1';
  static const _keyRecentBooks = 'wde_recent_books_v1';
  static const _checkpointFileName = 'wde_scan_checkpoint.json';

  final LibraryController libraryController;
  final WdeHtmlScraper _scraper;
  final CleanbookPipeline _epubBuilder = CleanbookPipeline();

  List<WdeBrowserTab> _tabs = [];
  List<WdeBrowserTab> get tabs => List.unmodifiable(_tabs);

  String _activeTabId = '';
  String get activeTabId => _activeTabId;

  List<WdeRecentBookRecord> _recentBooks = [];
  List<WdeRecentBookRecord> get recentBooks => List.unmodifiable(_recentBooks);

  WdeScanCheckpoint? _pendingCheckpoint;
  WdeScanCheckpoint? get pendingCheckpoint => _pendingCheckpoint;

  WdeScrapePhase _phase = WdeScrapePhase.idle;
  WdeScrapePhase get phase => _phase;

  WdeScannedToc? _scannedToc;
  WdeScannedToc? get scannedToc => _scannedToc;

  String _activeBookTitle = '';
  String get activeBookTitle => _activeBookTitle;

  int _scrapedCount = 0;
  int get scrapedCount => _scrapedCount;

  int _totalTargetCount = 0;
  int get totalTargetCount => _totalTargetCount;

  String _statusDetail = '';
  String get statusDetail => _statusDetail;

  String? _lastImportedBookId;
  String? get lastImportedBookId => _lastImportedBookId;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _toastMessage;
  String? get toastMessage => _toastMessage;

  bool _stopAndSaveRequested = false;
  bool _cancelRequested = false;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final tabsRaw = prefs.getString(_keyTabs);
    if (tabsRaw != null) {
      try {
        _tabs = (jsonDecode(tabsRaw) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(WdeBrowserTab.fromJson)
            .toList();
      } catch (_) {}
    }
    if (_tabs.isEmpty) {
      _tabs = [
        WdeBrowserTab(
          id: _uuid.v4(),
          title: 'Tab mới',
          url: 'https://www.google.com',
        ),
      ];
    }
    _activeTabId = _tabs.first.id;

    final recentRaw = prefs.getString(_keyRecentBooks);
    if (recentRaw != null) {
      try {
        _recentBooks = (jsonDecode(recentRaw) as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(WdeRecentBookRecord.fromJson)
            .toList();
      } catch (_) {}
    }

    await _loadCheckpoint();
    notifyListeners();
  }

  void clearToast() {
    _toastMessage = null;
    notifyListeners();
  }

  void _toast(String msg) {
    _toastMessage = msg;
    notifyListeners();
  }

  Future<File> _checkpointFile() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/$_checkpointFileName');
  }

  Future<void> _persistPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyTabs,
      jsonEncode(_tabs.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      _keyRecentBooks,
      jsonEncode(_recentBooks.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _loadCheckpoint() async {
    try {
      final f = await _checkpointFile();
      if (await f.exists()) {
        final raw =
            jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final cp = WdeScanCheckpoint.fromJson(raw);
        if (cp.scrapedChapters.isNotEmpty) {
          _pendingCheckpoint = cp;
        }
      }
    } catch (_) {}
  }

  Future<void> _saveCheckpoint(WdeScanCheckpoint cp) async {
    try {
      final f = await _checkpointFile();
      await f.writeAsString(jsonEncode(cp.toJson()));
      _pendingCheckpoint = cp;
    } catch (_) {}
  }

  Future<void> discardCheckpoint() async {
    try {
      final f = await _checkpointFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
    _pendingCheckpoint = null;
    notifyListeners();
    _toast('Đã bỏ điểm dừng quét cũ');
  }

  // ---------------------------------------------------------------------------
  // MULTI-TAB WORKSPACE
  // ---------------------------------------------------------------------------

  void addTab({String? title, String? url}) {
    final tab = WdeBrowserTab(
      id: _uuid.v4(),
      title: title ?? 'Tab ${_tabs.length + 1}',
      url: url ?? 'https://www.google.com',
    );
    _tabs = [..._tabs, tab];
    _activeTabId = tab.id;
    notifyListeners();
    _persistPrefs();
  }

  void selectTab(String id) {
    _activeTabId = id;
    notifyListeners();
  }

  void updateActiveTabUrl(String url, {String? title}) {
    _tabs = _tabs
        .map((t) => t.id == _activeTabId
            ? t.copyWith(url: url, title: title ?? t.title)
            : t)
        .toList();
    notifyListeners();
    _persistPrefs();
  }

  void closeTab(String id) {
    if (_tabs.length <= 1) return;
    _tabs = _tabs.where((t) => t.id != id).toList();
    if (_activeTabId == id) {
      _activeTabId = _tabs.first.id;
    }
    notifyListeners();
    _persistPrefs();
  }

  // ---------------------------------------------------------------------------
  // PURE-HTML TOC SCAN & CHAPTER SCRAPING
  // ---------------------------------------------------------------------------

  Future<void> scanTocFromUrl(String rawUrl) async {
    _errorMessage = null;
    _scannedToc = null;
    _phase = WdeScrapePhase.scanningToc;
    _statusDetail = 'Đang phân tích mục lục HTML an toàn…';
    notifyListeners();

    try {
      final toc = await _scraper.scanToc(rawUrl, onProgress: (message) {
        _statusDetail = message;
        notifyListeners();
      });
      // Quét ngầm: không tạo và không đổi tab, tab chỉ dành cho duyệt web.
      _scannedToc = toc;
      _activeBookTitle = toc.title;
      _phase = WdeScrapePhase.selectingRange;
      _statusDetail = toc.chain
          ? 'Không thấy mục lục, sẽ đi từng chương.'
          : 'Đã tìm thấy ${toc.chapters.length} chương.';
    } catch (e) {
      _phase = WdeScrapePhase.error;
      _errorMessage = e.toString().replaceFirst('FormatException: ', '').replaceFirst('Exception: ', '');
    }
    notifyListeners();
  }

  void dismissSession() {
    _phase = WdeScrapePhase.idle;
    _scannedToc = null;
    _errorMessage = null;
    _lastImportedBookId = null;
    notifyListeners();
  }

  Future<void> startScrapingRange({
    required int startIndex,
    required int endIndex,
    int chainLimit = 0,
  }) async {
    final toc = _scannedToc;
    if (toc == null || toc.chapters.isEmpty) return;
    final from = startIndex.clamp(0, toc.chapters.length - 1);
    final to = endIndex.clamp(from, toc.chapters.length - 1);
    final slice = toc.chapters.sublist(from, to + 1);
    await _runScrapeLoop(
      bookTitle: toc.title,
      author: toc.author,
      genre: toc.genre,
      sourceUrl: toc.sourceUrl,
      existingChapters: const [],
      linksToFetch: slice,
      chain: toc.chain,
      chainLimit: chainLimit,
    );
  }

  Future<void> resumeCheckpoint() async {
    final cp = _pendingCheckpoint;
    if (cp == null) return;
    await _runScrapeLoop(
      bookTitle: cp.bookTitle,
      author: cp.author,
      genre: 'Truyện Web',
      sourceUrl: cp.sourceUrl,
      existingChapters: cp.scrapedChapters,
      linksToFetch: cp.remainingLinks,
      chain: cp.chain,
      chainLimit: cp.chainLimit,
    );
  }

  Future<void> saveCheckpointNow() async {
    final cp = _pendingCheckpoint;
    if (cp == null || cp.scrapedChapters.isEmpty) return;
    await _buildAndImportEpub(
      bookTitle: cp.bookTitle,
      author: cp.author,
      genre: 'Truyện Web',
      sourceUrl: cp.sourceUrl,
      chapters: cp.scrapedChapters,
    );
    await discardCheckpoint();
  }

  void requestStopAndSave() {
    _stopAndSaveRequested = true;
    notifyListeners();
  }

  void requestCancel() {
    _cancelRequested = true;
    notifyListeners();
  }

  Future<void> _runScrapeLoop({
    required String bookTitle,
    required String author,
    required String genre,
    required String sourceUrl,
    required List<WdeScrapedChapter> existingChapters,
    required List<WdeChapterLink> linksToFetch,
    bool chain = false,
    int chainLimit = 0,
  }) async {
    // Không có mục lục thì danh sách dài dần theo nút "Chương sau".
    linksToFetch = List.of(linksToFetch);
    final visited = {for (final l in linksToFetch) l.url};
    _stopAndSaveRequested = false;
    _cancelRequested = false;
    _errorMessage = null;
    _activeBookTitle = bookTitle;
    final collected = List<WdeScrapedChapter>.from(existingChapters);
    _scrapedCount = collected.length;
    _totalTargetCount =
        chain ? chainLimit : collected.length + linksToFetch.length;
    _phase = WdeScrapePhase.scrapingChapters;
    _statusDetail = chain
        ? 'Đang đi theo từng chương…'
        : 'Bắt đầu tải ${linksToFetch.length} chương…';
    notifyListeners();

    for (var i = 0; i < linksToFetch.length; i++) {
      if (_cancelRequested) {
        _phase = WdeScrapePhase.idle;
        _statusDetail = '';
        notifyListeners();
        _toast('Đã hủy phiên tải truyện');
        return;
      }
      if (_stopAndSaveRequested) {
        break;
      }

      final link = linksToFetch[i];
      _statusDetail = chain
          ? 'Đang tải chương ${collected.length + 1}'
          : 'Đang tải (${collected.length + 1}/$_totalTargetCount): ${link.title}';
      notifyListeners();

      try {
        final (scraped, next) = await _scraper.scrapeChapterAndNext(link);
        if (chain) {
          // Trang đoán không có chữ nghĩa là đã hết truyện.
          if (!WdeHtmlScraper.isReadable(scraped) && collected.isNotEmpty) break;
          if (next != null &&
              (chainLimit == 0 || collected.length + 1 < chainLimit) &&
              visited.add(next.url)) {
            linksToFetch.add(next);
          }
        }
        collected.add(scraped);
        _scrapedCount = collected.length;
      } catch (e) {
        if (chain) {
          if (!link.guessed) {
            _toast('Dừng ở chương ${collected.length + 1}: $e');
          }
          break;
        }
        collected.add(WdeScrapedChapter(
          index: link.index,
          title: link.title,
          paragraphs: const ['(Không thể tải chương này do lỗi kết nối tạm thời.)'],
        ));
        _scrapedCount = collected.length;
      }

      // Save checkpoint every 5 chapters for crash/interruption safety
      if ((i + 1) % 5 == 0 || _stopAndSaveRequested) {
        await _saveCheckpoint(WdeScanCheckpoint(
          bookTitle: bookTitle,
          author: author,
          sourceUrl: sourceUrl,
          scrapedChapters: collected,
          remainingLinks: linksToFetch.sublist(i + 1),
          savedAtMillis: DateTime.now().millisecondsSinceEpoch,
          chain: chain,
          chainLimit: chainLimit,
        ));
      }

      notifyListeners();
      // Gentle rate-limit politeness
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }

    if (collected.isEmpty) {
      _phase = WdeScrapePhase.error;
      _errorMessage = 'Chưa tải được chương nào để đóng gói EPUB.';
      notifyListeners();
      return;
    }

    await _buildAndImportEpub(
      bookTitle: bookTitle,
      author: author,
      genre: genre,
      sourceUrl: sourceUrl,
      chapters: collected,
    );
    await discardCheckpoint();
  }

  /// Đóng gói các chương quét bằng trình duyệt (OCR) thành sách trong Thư viện.
  Future<bool> saveScannedBook(
    String title,
    String sourceUrl,
    List<WdeScrapedChapter> chapters,
  ) async {
    await _buildAndImportEpub(
      bookTitle: title,
      author: 'Sưu tầm',
      genre: 'Truyện web',
      sourceUrl: sourceUrl,
      chapters: chapters,
    );
    return _phase == WdeScrapePhase.completed;
  }

  /// "Quét tiếp": nối chương mới vào sách đã có và ghi lại tệp EPUB.
  Future<bool> appendToLibraryBook(
    String bookId,
    List<WdeScrapedChapter> extra,
  ) async {
    final found = libraryController.books.where((b) => b.id == bookId);
    if (found.isEmpty) return false;
    final book = found.first;
    try {
      final old = await libraryController.loadBookChapters(bookId);
      final merged = [
        ...old,
        for (var i = 0; i < extra.length; i++)
          LibraryChapterContent(
            index: old.length + i,
            title: extra[i].title,
            paragraphs: extra[i].paragraphs,
          ),
      ];
      await libraryController.saveEditedChaptersForBook(
          bookId: bookId, chapters: merged);
      final path = book.sourceFilePath;
      if (path != null && path.toLowerCase().endsWith('.epub')) {
        await _epubBuilder.buildCleanEpubFile(
          targetFile: File(path),
          metadata: CleanbookMetadata(
              title: book.title, author: book.author, genre: book.genre),
          chapters: [
            for (var i = 0; i < merged.length; i++)
              ManualChapterContent(
                index: i,
                title: merged[i].title,
                originalParagraphs: merged[i].paragraphs,
                currentParagraphs: merged[i].paragraphs,
              ),
          ],
        );
      }
      return true;
    } catch (e) {
      _errorMessage = 'Không nối được chương: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> _buildAndImportEpub({
    required String bookTitle,
    required String author,
    required String genre,
    required String sourceUrl,
    required List<WdeScrapedChapter> chapters,
  }) async {
    _phase = WdeScrapePhase.buildingEpub;
    _statusDetail = 'Đang đóng gói ${chapters.length} chương thành EPUB…';
    notifyListeners();

    try {
      final docs = await getApplicationDocumentsDirectory();
      final outDir = Directory('${docs.path}/wde_books');
      if (!await outDir.exists()) await outDir.create(recursive: true);

      final safeName = bookTitle
          .replaceAll(RegExp(r'[^\w\sÀ-ỹĐđ-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final epubFile = File(
        '${outDir.path}/${safeName.isEmpty ? "WdeBook" : safeName}_${DateTime.now().millisecondsSinceEpoch % 10000}.epub',
      );

      final manualChapters = chapters
          .asMap()
          .entries
          .map((e) => ManualChapterContent(
                index: e.key,
                title: e.value.title,
                originalParagraphs: e.value.paragraphs,
                currentParagraphs: e.value.paragraphs,
              ))
          .toList();

      await _epubBuilder.buildCleanEpubFile(
        targetFile: epubFile,
        metadata: CleanbookMetadata(
          title: bookTitle,
          author: author,
          genre: genre,
        ),
        chapters: manualChapters,
      );

      final libChapters = chapters
          .asMap()
          .entries
          .map((e) => LibraryChapterContent(
                index: e.key,
                title: e.value.title,
                paragraphs: e.value.paragraphs,
              ))
          .toList();

      final imported = await libraryController.importCleanedBookFromCleanbook(
        title: bookTitle,
        author: author,
        genre: genre,
        chapters: libChapters,
        sourceFilePath: epubFile.path,
        fileSizeBytes: await epubFile.length(),
      );

      final rec = WdeRecentBookRecord(
        id: _uuid.v4(),
        title: bookTitle,
        author: author,
        sourceUrl: sourceUrl,
        chapterCount: chapters.length,
        libraryBookId: imported.id,
        createdAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
      _recentBooks = [rec, ..._recentBooks];
      await _persistPrefs();

      _lastImportedBookId = imported.id;
      _phase = WdeScrapePhase.completed;
      _statusDetail =
          'Đã đóng gói & nhập "$bookTitle" (${chapters.length} chương) vào Thư viện!';
    } catch (e) {
      _phase = WdeScrapePhase.error;
      _errorMessage = 'Lỗi đóng gói EPUB: $e';
    }
    notifyListeners();
  }

  /// Imports a curated Community Library book directly into the user's Library.
  Future<String?> importCommunityBook(CommunityBookItem item) async {
    await _buildAndImportEpub(
      bookTitle: item.title,
      author: item.author,
      genre: item.genre,
      sourceUrl: 'community://${item.id}',
      chapters: item.chapters,
    );
    _toast('Đã thêm "${item.title}" từ Thư viện cộng đồng');
    return _lastImportedBookId;
  }

  Future<void> deleteRecentBook(String id) async {
    _recentBooks = _recentBooks.where((r) => r.id != id).toList();
    await _persistPrefs();
    notifyListeners();
  }
}
