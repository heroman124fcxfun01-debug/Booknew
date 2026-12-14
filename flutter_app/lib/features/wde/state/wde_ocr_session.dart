import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/background_keeper.dart';
import '../../library/models/library_models.dart';
import '../data/wde_html_scraper.dart';
import '../data/wde_scan_text.dart';
import '../models/wde_models.dart';
import 'wde_controller.dart';

enum WdeTurnMode {
  vertical('Cuộn dọc'),
  swipe('Vuốt ngang'),
  html('Quét HTML');

  const WdeTurnMode(this.label);
  final String label;
}

class WdeScanOptions {
  const WdeScanOptions({
    this.mode = WdeTurnMode.vertical,
    this.chapters = 50,
    this.maxMinutes = 30,
    this.delayMs = 500,
    this.byPages = false,
  });

  /// Giới hạn [chapters] tính theo trang (màn chụp) thay vì theo chương.
  final bool byPages;

  final WdeTurnMode mode;

  /// 0 = quét đến hết.
  final int chapters;

  /// 0 = không giới hạn.
  final int maxMinutes;
  final int delayMs;
}

/// Một phiên quét OCR trên WebView, tự lưu điểm dừng sau mỗi chương.
class WdeOcrSession extends ChangeNotifier {
  /// Dùng chung để "Chạy ẩn" tiếp tục được sau khi đóng trình duyệt.
  static final WdeOcrSession shared = WdeOcrSession();

  /// Đang chạy bằng WebView ẩn (hoặc tải HTML nền).
  bool hidden = false;

  /// Sách trong Thư viện đang được "Quét tiếp".
  String? appendBookId;
  final Set<String> _knownTitles = {};
  final Set<String> _knownPrints = {};
  int? _pagesLeft;
  InAppWebViewController? web;
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  final List<WdeScrapedChapter> chapters = [];
  String bookTitle = '';
  String lastUrl = '';
  String status = '';
  bool busy = false;
  bool _stop = false;
  bool _closed = false;
  DateTime? _deadline;
  int _turnMethod = 0;

  /// Cài đặt lượt quét gần nhất, để "Quét tiếp" từ thông báo hay "Chạy ẩn".
  WdeScanOptions? lastOptions;
  Size viewSize = const Size(393, 780);
  String? readingScript;
  int _added = 0;
  String _partialUrl = '';
  String _doneUrl = '';

  /// Phần còn lại (số chương, thời gian) của lượt đang chạy.
  WdeScanOptions remainingOptions() {
    final o = lastOptions ?? const WdeScanOptions();
    final left = _deadline?.difference(DateTime.now()).inMinutes ?? 0;
    return WdeScanOptions(
      mode: o.mode,
      delayMs: o.delayMs,
      byPages: o.byPages,
      chapters: o.chapters == 0
          ? 0
          : o.byPages
              ? (_pagesLeft ?? o.chapters).clamp(1, o.chapters).toInt()
              : (o.chapters - _added).clamp(1, o.chapters).toInt(),
      maxMinutes: o.maxMinutes == 0 ? 0 : (left < 1 ? 1 : left),
    );
  }

  /// Quét tiếp từ thông báo: dùng trình duyệt nếu đang mở, không thì quét ẩn.
  Future<void> resume() async {
    if (busy) return;
    final o = lastOptions ?? const WdeScanOptions();
    if (web != null) {
      await run(o, pageUrl: lastUrl);
    } else if (lastUrl.isNotEmpty) {
      await runHidden(o, lastUrl, size: viewSize, readingScript: readingScript);
    }
  }

  /// Chữ lấy thẳng từ trang: dùng khi WebView ẩn không chụp được màn hình.
  Future<List<String>> _domParagraphs({required bool wholePage}) async {
    final value = await web?.evaluateJavascript(
        source: '(function(){var e=document.querySelector('
            "'#chapter-c,.chapter-c,#chapter-content,.chapter-content,"
            ".reading-content,.box-chap,article');"
            '${wholePage ? 'e=e||document.body;' : ''}'
            "return e?e.innerText:'';})()");
    final text = value is String ? value.trim() : '';
    if (text.length < (wholePage ? 80 : 500)) return const [];
    return [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
  }

  void say(String message) {
    status = message;
    if (!_closed) notifyListeners();
  }

  void stop() {
    _stop = true;
    say('Đang dừng…');
  }

  bool get _halted {
    if (_deadline != null && DateTime.now().isAfter(_deadline!)) _stop = true;
    return _stop || _closed;
  }

  @override
  void dispose() {
    _closed = true;
    BackgroundKeeper.set('wde_ocr', false);
    _recognizer.close();
    super.dispose();
  }

  Future<File> _file(String name) async =>
      File('${(await getApplicationDocumentsDirectory()).path}/$name');

  Future<void> loadCheckpoint() async {
    try {
      final f = await _file('wde_ocr_checkpoint.json');
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      bookTitle = j['title'] as String? ?? '';
      lastUrl = j['url'] as String? ?? '';
      appendBookId = j['book'] as String?;
      chapters
        ..clear()
        ..addAll((j['chapters'] as List<dynamic>)
            .map((e) => WdeScrapedChapter.fromJson(e as Map<String, dynamic>)));
      if (!_closed) notifyListeners();
    } catch (_) {}
  }

  static const _partialMark = ' (quét dở)';

  /// Chương đang quét giữa chừng, ghi kèm vào bản tạm sau mỗi màn hình.
  WdeScrapedChapter? _partial;

  List<String> _paragraphsOf(List<List<ScanLine>> pages) {
    final lines = <String>[];
    for (final screen in stripRepeatedEdges(pages)) {
      appendScreen(lines, screen);
    }
    return linesToParagraphs(lines);
  }

  Future<void> _keepPartial(List<List<ScanLine>> pages) async {
    final paragraphs = _paragraphsOf(pages);
    if (paragraphs.isEmpty) return;
    if (bookTitle.isEmpty) bookTitle = (await web?.getTitle()) ?? '';
    lastUrl = (await web?.getUrl())?.toString() ?? lastUrl;
    _partialUrl = lastUrl;
    final title = isChapterHeading(paragraphs.first)
        ? paragraphs.first
        : 'Chương ${chapters.length + 1}';
    _partial = WdeScrapedChapter(
      index: chapters.length,
      title: '$title$_partialMark',
      paragraphs: paragraphs,
    );
    await _saveCheckpoint();
  }

  Future<void> _saveCheckpoint() async {
    final tmp = await _file('wde_ocr_checkpoint.tmp');
    await tmp.writeAsString(jsonEncode({
      'title': bookTitle,
      'url': lastUrl,
      'book': appendBookId,
      'chapters': [
        for (final c in chapters) c.toJson(),
        if (_partial != null) _partial!.toJson(),
      ],
    }));
    await tmp.rename((await _file('wde_ocr_checkpoint.json')).path);
  }

  Future<void> clear() async {
    chapters.clear();
    _partial = null;
    bookTitle = '';
    lastUrl = '';
    appendBookId = null;
    _knownTitles.clear();
    _knownPrints.clear();
    final f = await _file('wde_ocr_checkpoint.json');
    if (await f.exists()) await f.delete();
    if (!_closed) notifyListeners();
  }

  // ---------------------------------------------------------------- nút sang chương

  Future<String> _host() async => (await web?.getUrl())?.host ?? '';

  Future<void> rememberNextButton(String selector) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wde_next_${await _host()}', selector);
    say('Đã nhớ nút sang chương cho trang này');
  }

  Future<bool> _clickNext() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('wde_next_${await _host()}');
    if (saved != null) {
      final hit = await web?.evaluateJavascript(
          source: '(function(){var e=document.querySelector('
              '${jsonEncode(saved)});if(!e)return false;e.click();return true;})()');
      if (hit == true) return true;
    }
    return await web?.evaluateJavascript(source: kClickNextChapterJs) == true;
  }

  Future<void> _waitLoaded() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    for (var i = 0; i < 30 && !_halted; i++) {
      if (!(await web?.isLoading() ?? false)) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  // ---------------------------------------------------------------- đọc màn hình

  Future<List<ScanLine>> _readScreen() async {
    final bytes = await web?.takeScreenshot();
    if (bytes == null) return const [];
    final image = await decodeImageFromList(bytes);
    final height = image.height;
    image.dispose();
    final file = File('${(await getTemporaryDirectory()).path}/wde_ocr.png');
    await file.writeAsBytes(bytes, flush: true);
    final result =
        await _recognizer.processImage(InputImage.fromFilePath(file.path));
    final lines = [
      for (final b in result.blocks)
        for (final l in b.lines)
          ScanLine(l.text, l.boundingBox.center.dy / height),
    ]..sort((a, b) => a.y.compareTo(b.y));
    return lines;
  }

  String _signature(List<ScanLine> page) => page
      .where((l) => l.y > 0.12 && l.y < 0.9)
      .map((l) => l.text)
      .join(' ');

  Future<int> _js(String source) async {
    final value = await web?.evaluateJavascript(source: source);
    return value is num ? value.round() : 0;
  }

  Future<List<List<ScanLine>>> _readVertical(WdeScanOptions o) async {
    final pages = <List<ScanLine>>[];
    await _js('window.scrollTo(0,0); 0');
    var stuck = 0;
    for (var i = 0; i < 120 && !_halted; i++) {
      await Future<void>.delayed(Duration(milliseconds: o.delayMs));
      pages.add(await _readScreen());
      await _keepPartial(pages);
      say('Chương ${chapters.length + 1} · màn ${pages.length}');
      if (_pageUsedUp()) break;
      final before = await _js('window.scrollY');
      // Cuộn 75% màn hình để còn phần chồng, không sót dòng
      await _js('window.scrollBy(0, window.innerHeight * 0.75); 0');
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (await _js('window.scrollY') <= before + 2) {
        // Trang tải thêm khi chạm đáy: chờ thêm một nhịp rồi mới kết luận
        if (++stuck >= 2) break;
        await Future<void>.delayed(const Duration(seconds: 1));
      } else {
        stuck = 0;
      }
    }
    return pages;
  }

  /// Trả về các trang của chương; [atNext] = đã đứng sẵn ở chương sau.
  Future<(List<List<ScanLine>>, bool)> _readSwipe(WdeScanOptions o) async {
    final pages = <List<ScanLine>>[];
    var key = '';
    var page = await _readScreen();
    while (pages.length < 120 && !_halted && page.isNotEmpty) {
      if (pages.isNotEmpty && startsAnotherChapter(page, key)) {
        return (pages, true);
      }
      pages.add(page);
      await _keepPartial(pages);
      if (key.isEmpty) {
        for (final l in page) {
          if (isChapterHeading(l.text)) {
            key = chapterKey(l.text);
            break;
          }
        }
      }
      say('Chương ${chapters.length + 1} · trang ${pages.length}');
      if (isLastPageOfChapter(page) || _pageUsedUp()) break;
      final before = _signature(page);
      var turned = false;
      for (var i = 0; i < kTurnPageJs.length && !turned && !_halted; i++) {
        final method = (_turnMethod + i) % kTurnPageJs.length;
        await web?.evaluateJavascript(source: kTurnPageJs[method]);
        await Future<void>.delayed(Duration(milliseconds: 400 + o.delayMs));
        page = await _readScreen();
        if (_signature(page) != before) {
          turned = true;
          _turnMethod = method;
        }
      }
      if (!turned) break;
    }
    return (pages, false);
  }

  bool _pageUsedUp() {
    final left = _pagesLeft;
    if (left == null) return false;
    _pagesLeft = left - 1;
    return left <= 1;
  }

  // ---------------------------------------------------------------- quét tiếp, lưu

  /// Chuẩn bị nối thêm chương vào sách có sẵn.
  Future<void> startAppend(
      LibraryBook book, List<LibraryChapterContent> existing) async {
    await clear();
    appendBookId = book.id;
    bookTitle = book.title;
    for (final c in existing) {
      _knownTitles.add(c.title.trim().toLowerCase());
      _knownPrints.add(_print(c.paragraphs));
    }
    say('Mở chương tiếp theo của "${book.title}" rồi bấm quét');
  }

  Future<bool> saveToLibrary(WdeController controller, String title) async {
    if (chapters.isEmpty) return false;
    final id = appendBookId;
    final ok = id != null
        ? await controller.appendToLibraryBook(id, List.of(chapters))
        : await controller.saveScannedBook(
            title.isEmpty ? 'Truyện quét web' : title,
            lastUrl,
            List.of(chapters),
          );
    if (ok) await clear();
    say(ok ? 'Đã lưu vào Thư viện' : 'Lưu thất bại');
    return ok;
  }

  // ---------------------------------------------------------------- chạy ẩn

  /// Quét khi không mở trình duyệt. HTML tải thẳng; OCR dùng WebView ẩn.
  Future<void> runHidden(
    WdeScanOptions o,
    String url, {
    required Size size,
    String? readingScript,
  }) async {
    if (busy) return;
    hidden = true;
    // Lượt trước đã bấm tạm dừng thì cờ dừng còn bật, phải hạ xuống.
    _stop = false;
    _deadline = null;
    lastOptions = o;
    viewSize = size;
    this.readingScript = readingScript;
    lastUrl = url;
    if (o.mode == WdeTurnMode.html) {
      await run(o, pageUrl: url);
      hidden = false;
      say(status);
      return;
    }
    busy = true;
    say('Đang mở trang để quét ẩn…');
    BackgroundKeeper.set('wde_ocr', true);
    final loaded = Completer<void>();
    final headless = HeadlessInAppWebView(
      initialSize: size,
      initialUrlRequest: URLRequest(url: WebUri(url)),
      onLoadStop: (c, _) async {
        if (readingScript != null) {
          await c.evaluateJavascript(source: readingScript);
        }
        if (!loaded.isCompleted) loaded.complete();
      },
    );
    final before = web;
    try {
      await headless.run();
      // Trang nhiều quảng cáo có thể không bao giờ báo tải xong: cứ quét tiếp.
      await loaded.future
          .timeout(const Duration(seconds: 30), onTimeout: () {});
      web = headless.webViewController;
      busy = false;
      if (!_stop) await run(o);
    } catch (e) {
      say('Không chạy ẩn được: $e');
    } finally {
      web = before;
      busy = false;
      hidden = false;
      _stop = false;
      BackgroundKeeper.set('wde_ocr', false);
      await headless.dispose();
      say(status);
    }
  }

  Future<void> _runHtml(WdeScanOptions o, String url) async {
    final scraper = WdeHtmlScraper();
    say('Đang đọc mục lục HTML…');
    final toc = await scraper.scanToc(url, onProgress: say);
    if (bookTitle.isEmpty) bookTitle = toc.title;
    lastUrl = toc.sourceUrl;
    final have = {
      ..._knownTitles,
      for (final c in chapters) c.title.trim().toLowerCase(),
    };
    var added = 0;
    final links = List.of(toc.chapters);
    final visited = {for (final l in links) l.url};
    for (var i = 0; i < links.length; i++) {
      final link = links[i];
      if (_halted || (o.chapters > 0 && added >= o.chapters)) break;
      if (have.contains(link.title.trim().toLowerCase())) continue;
      say(toc.chain
          ? 'Đang tải chương ${chapters.length + 1}'
          : 'Đang tải chương ${added + 1}/${toc.chapters.length}');
      WdeScrapedChapter chapter;
      WdeChapterLink? next;
      try {
        (chapter, next) = await scraper.scrapeChapterAndNext(link);
      } catch (_) {
        // Địa chỉ đoán không tồn tại: hết truyện.
        if (link.guessed) break;
        rethrow;
      }
      if (toc.chain) {
        if (next != null && visited.add(next.url)) links.add(next);
        if (!WdeHtmlScraper.isReadable(chapter) && chapters.isNotEmpty) break;
      }
      if (chapter.paragraphs.length == 1 &&
          chapter.paragraphs.first.startsWith('(Trang này không trích xuất')) {
        throw 'trang này cần JavaScript, hãy dùng chế độ OCR';
      }
      // Đi từng chương thì chỉ biết tên sau khi tải: chương đã có thì bỏ qua.
      if (toc.chain && have.contains(chapter.title.trim().toLowerCase())) {
        continue;
      }
      chapters.add(WdeScrapedChapter(
        index: chapters.length,
        title: chapter.title,
        paragraphs: chapter.paragraphs,
      ));
      added++;
      _added = added;
      await _saveCheckpoint();
      say('Đã tải $added chương');
      await Future<void>.delayed(Duration(milliseconds: o.delayMs));
    }
    if (added > 0) await _saveCheckpoint();
  }

  // ---------------------------------------------------------------- vòng quét

  String _print(List<String> p) => p.join(' ').toLowerCase();

  Future<void> run(WdeScanOptions o, {String? pageUrl}) async {
    if (busy) return;
    busy = true;
    _stop = false;
    _pagesLeft = o.byPages && o.chapters > 0 ? o.chapters : null;
    _deadline = o.maxMinutes > 0
        ? DateTime.now().add(Duration(minutes: o.maxMinutes))
        : null;
    BackgroundKeeper.set('wde_ocr', true);
    lastOptions = o;
    _added = 0;
    var duplicates = 0;
    var first = true;
    var end = 'Đã dừng';
    say('Đang quét…');
    try {
      if (o.mode == WdeTurnMode.html) {
        await _runHtml(o, pageUrl ?? (await web?.getUrl())?.toString() ?? '');
        end = _stop ? 'Đã dừng' : 'Xong';
      }
      while (o.mode != WdeTurnMode.html && !_halted) {
        var atNext = false;
        var paragraphs = <String>[];
        if (hidden) {
          await Future<void>.delayed(const Duration(seconds: 1));
          paragraphs = await _domParagraphs(wholePage: false);
          if (paragraphs.isNotEmpty) {
            _pageUsedUp();
            say('Đang quét ẩn chương ${chapters.length + 1}');
          }
        }
        if (paragraphs.isEmpty) {
          var pages = <List<ScanLine>>[];
          if (o.mode == WdeTurnMode.vertical) {
            pages = await _readVertical(o);
          } else {
            (pages, atNext) = await _readSwipe(o);
          }
          // Đang đọc dở thì dừng: vẫn giữ phần đã đọc được
          if (_halted) {
            if (_partial != null) chapters.add(_partial!);
            _partial = null;
            break;
          }
          paragraphs = _paragraphsOf(pages);
          if (paragraphs.isEmpty) {
            paragraphs = await _domParagraphs(wholePage: true);
          }
        }

        _partial = null;
        if (paragraphs.isEmpty) {
          end = 'Không đọc được chữ trên trang này';
          break;
        }

        // Lượt tiếp mở lại đúng chương đã xong: cách đọc có thể khác nên so thêm địa chỉ.
        final reopened = first &&
            chapters.isNotEmpty &&
            !chapters.last.title.endsWith(_partialMark) &&
            (await web?.getUrl())?.toString() == _doneUrl;
        first = false;

        if (reopened ||
            _knownPrints.contains(_print(paragraphs)) ||
            (chapters.isNotEmpty &&
                _print(chapters.last.paragraphs) == _print(paragraphs))) {
          if (++duplicates > 1) {
            end = 'Trang không đổi';
            break;
          }
        } else {
          duplicates = 0;
          if (bookTitle.isEmpty) {
            bookTitle = ((await web?.getTitle()) ?? '')
                .split(RegExp(r'[-–|]'))
                .first
                .trim();
          }
          lastUrl = (await web?.getUrl())?.toString() ?? lastUrl;
          // Quét lại đúng chương đang dở thì thay bản dở.
          if (chapters.isNotEmpty &&
              chapters.last.title.endsWith(_partialMark) &&
              (chapters.last.paragraphs.first == paragraphs.first ||
                  _partialUrl == lastUrl)) {
            chapters.removeLast();
          }
          chapters.add(WdeScrapedChapter(
            index: chapters.length,
            title: isChapterHeading(paragraphs.first)
                ? paragraphs.first
                : 'Chương ${chapters.length + 1}',
            paragraphs: paragraphs,
          ));
          _added++;
          _doneUrl = lastUrl;
          await _saveCheckpoint();
        }

        if (_pagesLeft != null && _pagesLeft! <= 0) {
          end = 'Đủ số trang đã chọn';
          break;
        }
        if (!o.byPages && o.chapters > 0 && _added >= o.chapters) {
          end = 'Đủ số chương đã chọn';
          break;
        }
        if (!atNext) {
          if (!await _clickNext()) {
            end = 'Không thấy nút sang chương (hãy dùng "Chọn nút")';
            break;
          }
          await _waitLoaded();
        }
      }
      if (_deadline != null && DateTime.now().isAfter(_deadline!)) {
        end = 'Hết ${o.maxMinutes} phút';
      }
    } catch (e) {
      end = 'Lỗi quét: $e';
    } finally {
      // Lỗi giữa chừng cũng giữ lại phần đang đọc.
      if (_partial != null) chapters.add(_partial!);
      _partial = null;
      if (chapters.isNotEmpty) {
        try {
          await _saveCheckpoint();
        } catch (_) {}
      }
      busy = false;
      BackgroundKeeper.set('wde_ocr', false);
      say('$end · đã có ${chapters.length} chương');
    }
  }
}
