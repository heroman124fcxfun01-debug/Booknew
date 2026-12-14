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
import '../data/wde_draft_store.dart';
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

  final LibraryController libraryController;
  final WdeHtmlScraper _scraper;
  final CleanbookPipeline _epubBuilder = CleanbookPipeline();

  List<WdeBrowserTab> _tabs = [];
  List<WdeBrowserTab> get tabs => List.unmodifiable(_tabs);

  String _activeTabId = '';
  String get activeTabId => _activeTabId;

  List<WdeRecentBookRecord> _recentBooks = [];
  List<WdeRecentBookRecord> get recentBooks => List.unmodifiable(_recentBooks);

  final WdeDraftStore drafts = WdeDraftStore.shared;

  /// Bản tạm của lượt quét HTML đang chạy hoặc vừa xong.
  String? _activeDraftId;
  String? get activeDraftId => _activeDraftId;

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

    await drafts.load();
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
    _activeDraftId = null;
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
      draft: WdeDraft(
        id: _uuid.v4(),
        kind: WdeDraftKind.html,
        title: toc.title,
        author: toc.author,
        genre: toc.genre,
        sourceUrl: toc.sourceUrl,
        chain: toc.chain,
        chainLimit: chainLimit,
      ),
      existingChapters: const [],
      linksToFetch: slice,
    );
  }

  bool get isScanning =>
      _phase == WdeScrapePhase.scanningToc ||
      _phase == WdeScrapePhase.scrapingChapters ||
      _phase == WdeScrapePhase.buildingEpub;

  /// "Quét tiếp" một bản lưu tạm quét bằng HTML.
  Future<void> resumeDraft(WdeDraft draft) async {
    if (isScanning) {
      _toast('Đang có lượt quét chạy, đợi xong đã');
      return;
    }
    // Giữ chỗ ngay để bấm hai lần không chạy hai lượt.
    _scannedToc = null;
    _errorMessage = null;
    _phase = WdeScrapePhase.scanningToc;
    _activeDraftId = draft.id;
    _statusDetail = 'Đang mở lại bản lưu tạm…';
    _toast('Đang quét tiếp, xem tiến độ ở đầu trang');

    try {
      final have = await drafts.chapters(draft.id);
      var links = draft.remaining;
      if (links.isEmpty) {
        _statusDetail = 'Đang tìm chương mới…';
        notifyListeners();
        links = await _newLinks(draft, have);
      }
      if (links.isEmpty) {
        _phase = WdeScrapePhase.ready;
        _scrapedCount = have.length;
        _activeBookTitle = draft.label;
        _statusDetail = 'Không thấy chương mới. Đã có ${have.length} chương.';
        notifyListeners();
        return;
      }
      await _runScrapeLoop(
        draft: draft,
        existingChapters: have,
        linksToFetch: links,
      );
    } catch (e) {
      _phase = WdeScrapePhase.error;
      _errorMessage = 'Không quét tiếp được: $e';
      notifyListeners();
    }
  }

  Future<List<WdeChapterLink>> _newLinks(
      WdeDraft draft, List<WdeScrapedChapter> have) async {
    if (draft.chain) {
      // Đi theo từng chương: đọc lại chương cuối để tìm nút "Chương sau".
      if (draft.lastUrl.isEmpty) return const [];
      final (_, next) = await _scraper.scrapeChapterAndNext(
          WdeChapterLink(index: have.length, title: '', url: draft.lastUrl));
      return next == null ? const [] : [next];
    }
    final toc = await _scraper.scanToc(draft.sourceUrl, onProgress: (message) {
      _statusDetail = message;
      notifyListeners();
    });
    final titles = {for (final c in have) c.title.trim().toLowerCase()};
    // Chỉ lấy các chương nằm sau chương cuối đã có.
    var start = 0;
    for (var i = 0; i < toc.chapters.length; i++) {
      if (titles.contains(toc.chapters[i].title.trim().toLowerCase())) {
        start = i + 1;
      }
    }
    return toc.chapters.sublist(start);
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
    required WdeDraft draft,
    required List<WdeScrapedChapter> existingChapters,
    required List<WdeChapterLink> linksToFetch,
  }) async {
    final chain = draft.chain;
    // Quét tiếp một truyện đi từng chương thì không giới hạn như lượt đầu.
    final chainLimit = existingChapters.isEmpty ? draft.chainLimit : 0;
    _activeDraftId = draft.id;
    var lastUrl = draft.lastUrl;
    // Không có mục lục thì danh sách dài dần theo nút "Chương sau".
    linksToFetch = List.of(linksToFetch);
    final visited = {for (final l in linksToFetch) l.url};
    _stopAndSaveRequested = false;
    _cancelRequested = false;
    _errorMessage = null;
    _activeBookTitle = draft.label;
    final collected = List<WdeScrapedChapter>.from(existingChapters);
    _scrapedCount = collected.length;
    _totalTargetCount =
        chain ? chainLimit : collected.length + linksToFetch.length;
    _phase = WdeScrapePhase.scrapingChapters;
    _statusDetail = chain
        ? 'Đang đi theo từng chương…'
        : 'Bắt đầu tải ${linksToFetch.length} chương…';
    notifyListeners();

    var failures = 0;
    for (var i = 0; i < linksToFetch.length; i++) {
      if (_cancelRequested || _stopAndSaveRequested) {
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
        lastUrl = link.url;
        failures = 0;
      } catch (e) {
        if (chain) {
          if (!link.guessed) {
            _toast('Dừng ở chương ${collected.length + 1}: $e');
          }
          break;
        }
        if (++failures >= 3) {
          // Lỗi liền ba chương là mất mạng: bỏ các chương rỗng vừa chèn,
          // để lần quét tiếp tải lại.
          collected.removeRange(
              collected.length - (failures - 1), collected.length);
          _scrapedCount = collected.length;
          await drafts.save(
              _withProgress(
                  draft, linksToFetch.sublist(i - failures + 1), lastUrl),
              collected);
          _toast('Mất kết nối, phần đã tải nằm trong Bản lưu tạm');
          break;
        }
        collected.add(WdeScrapedChapter(
          index: link.index,
          title: link.title,
          paragraphs: const [
            '(Không thể tải chương này do lỗi kết nối tạm thời.)'
          ],
        ));
        _scrapedCount = collected.length;
      }

      // Ghi ngay từng chương, lỡ tắt app vẫn còn.
      await drafts.save(
          _withProgress(draft, linksToFetch.sublist(i + 1), lastUrl),
          collected);
      notifyListeners();
      // Gentle rate-limit politeness
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }

    if (_cancelRequested) {
      // Hủy lượt "Quét tiếp" thì không xóa phần đã có từ trước.
      final keep = existingChapters.isNotEmpty;
      if (!keep) await drafts.delete(draft.id);
      _activeDraftId = null;
      _phase = WdeScrapePhase.idle;
      _statusDetail = '';
      notifyListeners();
      _toast(keep
          ? 'Đã dừng, phần đã tải vẫn nằm trong Bản lưu tạm'
          : 'Đã hủy phiên tải truyện');
      return;
    }
    if (collected.isEmpty) {
      _phase = WdeScrapePhase.error;
      _errorMessage = 'Chưa tải được chương nào.';
      notifyListeners();
      return;
    }
    _phase = WdeScrapePhase.ready;
    _statusDetail =
        'Đã tải ${collected.length} chương. Bấm Lưu để chọn tên và bìa.';
    notifyListeners();
  }

  WdeDraft _withProgress(
          WdeDraft draft, List<WdeChapterLink> remaining, String lastUrl) =>
      WdeDraft(
        id: draft.id,
        kind: draft.kind,
        title: draft.title,
        author: draft.author,
        genre: draft.genre,
        sourceUrl: draft.sourceUrl,
        lastUrl: lastUrl,
        bookId: draft.bookId,
        chain: draft.chain,
        chainLimit: draft.chainLimit,
        remaining: remaining,
      );

  /// Lưu một bản tạm vào Thư viện với tên, bìa người dùng đã chọn.
  Future<bool> saveDraft(
    String id, {
    String? title,
    String? author,
    String? genre,
    BookReadingStatus? status,
    BookCoverTemplate? template,
    String? coverPath,
    int? accentArgb,
  }) async {
    final draft = drafts.find(id);
    if (draft == null) return false;
    final chapters = await drafts.chapters(id);
    if (chapters.isEmpty) return false;
    final bool ok;
    if (draft.bookId != null) {
      ok = await appendToLibraryBook(draft.bookId!, chapters);
    } else {
      final name =
          title?.trim().isNotEmpty == true ? title!.trim() : draft.label;
      final imported = await _buildAndImportEpub(
        bookTitle: name,
        author: author ?? draft.author,
        genre: genre ?? draft.genre,
        sourceUrl: draft.sourceUrl,
        chapters: chapters,
        status: status,
        template: template,
        coverPath: coverPath,
        accentArgb: accentArgb,
      );
      ok = imported != null;
      if (imported != null && _activeDraftId == id) {
        _showImported(imported, name, chapters.length);
      }
    }
    if (ok) {
      await drafts.delete(id);
      if (_activeDraftId == id) _activeDraftId = null;
      _toast('Đã lưu vào Thư viện');
    } else {
      _toast(_errorMessage ?? 'Lưu thất bại');
    }
    return ok;
  }

  /// Ảnh bìa lấy từ trang truyện, không có thì thôi.
  Future<String?> fetchCover(String pageUrl) async {
    try {
      return await _scraper
          .fetchCoverImage(pageUrl)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      return null;
    }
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

  /// Đóng gói EPUB và nhập vào Thư viện. Không đụng tới trạng thái màn quét vì
  /// có thể đang quét truyện khác. Trả về mã sách, null nếu lỗi.
  Future<String?> _buildAndImportEpub({
    required String bookTitle,
    required String author,
    required String genre,
    required String sourceUrl,
    required List<WdeScrapedChapter> chapters,
    BookReadingStatus? status,
    BookCoverTemplate? template,
    String? coverPath,
    int? accentArgb,
  }) async {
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
        coverPath: template != null && !template.keepsImage ? null : coverPath,
        coverTemplateKey: template?.keyName,
        coverAccentArgb: accentArgb,
      );
      if (status != null && status != imported.readingStatus) {
        await libraryController.updateBookMetadataAndCover(
          bookId: imported.id,
          title: imported.title,
          author: imported.author,
          genre: imported.genre,
          readingStatus: status,
          template: template,
          coverAccentArgb: accentArgb,
        );
      }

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

      notifyListeners();
      return imported.id;
    } catch (e) {
      _errorMessage = 'Lỗi đóng gói EPUB: $e';
      notifyListeners();
      return null;
    }
  }

  void _showImported(String id, String title, int count) {
    if (isScanning || _phase == WdeScrapePhase.selectingRange) return;
    _lastImportedBookId = id;
    _activeDraftId = null;
    _phase = WdeScrapePhase.completed;
    _statusDetail = 'Đã nhập "$title" ($count chương) vào Thư viện!';
    notifyListeners();
  }

  /// Imports a curated Community Library book directly into the user's Library.
  Future<String?> importCommunityBook(CommunityBookItem item) async {
    final imported = await _buildAndImportEpub(
      bookTitle: item.title,
      author: item.author,
      genre: item.genre,
      sourceUrl: 'community://${item.id}',
      chapters: item.chapters,
    );
    if (imported == null) {
      _toast(_errorMessage ?? 'Không nhập được truyện');
      return null;
    }
    _showImported(imported, item.title, item.chapters.length);
    _toast('Đã thêm "${item.title}" từ Thư viện cộng đồng');
    return imported;
  }

  Future<void> deleteRecentBook(String id) async {
    _recentBooks = _recentBooks.where((r) => r.id != id).toList();
    await _persistPrefs();
    notifyListeners();
  }
}
