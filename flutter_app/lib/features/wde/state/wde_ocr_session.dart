import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/background_keeper.dart';
import '../data/wde_scan_text.dart';
import '../models/wde_models.dart';

enum WdeTurnMode {
  vertical('Cuộn dọc'),
  swipe('Vuốt ngang');

  const WdeTurnMode(this.label);
  final String label;
}

class WdeScanOptions {
  const WdeScanOptions({
    this.mode = WdeTurnMode.vertical,
    this.chapters = 50,
    this.maxMinutes = 30,
    this.delayMs = 500,
  });

  final WdeTurnMode mode;

  /// 0 = quét đến hết.
  final int chapters;

  /// 0 = không giới hạn.
  final int maxMinutes;
  final int delayMs;
}

/// Một phiên quét OCR trên WebView, tự lưu điểm dừng sau mỗi chương.
class WdeOcrSession extends ChangeNotifier {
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
      chapters
        ..clear()
        ..addAll((j['chapters'] as List<dynamic>)
            .map((e) => WdeScrapedChapter.fromJson(e as Map<String, dynamic>)));
      if (!_closed) notifyListeners();
    } catch (_) {}
  }

  Future<void> _saveCheckpoint() async {
    final tmp = await _file('wde_ocr_checkpoint.tmp');
    await tmp.writeAsString(jsonEncode({
      'title': bookTitle,
      'url': lastUrl,
      'chapters': [for (final c in chapters) c.toJson()],
    }));
    await tmp.rename((await _file('wde_ocr_checkpoint.json')).path);
  }

  Future<void> clear() async {
    chapters.clear();
    bookTitle = '';
    lastUrl = '';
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
      say('Chương ${chapters.length + 1} · màn ${pages.length}');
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
      if (key.isEmpty) {
        for (final l in page) {
          if (isChapterHeading(l.text)) {
            key = chapterKey(l.text);
            break;
          }
        }
      }
      say('Chương ${chapters.length + 1} · trang ${pages.length}');
      if (isLastPageOfChapter(page)) break;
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

  // ---------------------------------------------------------------- vòng quét

  String _print(List<String> p) => p.join(' ').toLowerCase();

  Future<void> run(WdeScanOptions o, {required bool continuous}) async {
    if (busy) return;
    busy = true;
    _stop = false;
    _deadline = o.maxMinutes > 0 && continuous
        ? DateTime.now().add(Duration(minutes: o.maxMinutes))
        : null;
    BackgroundKeeper.set('wde_ocr', true);
    var added = 0;
    var duplicates = 0;
    var end = 'Đã dừng';
    try {
      while (!_halted) {
        var atNext = false;
        var pages = <List<ScanLine>>[];
        if (o.mode == WdeTurnMode.vertical) {
          pages = await _readVertical(o);
        } else {
          (pages, atNext) = await _readSwipe(o);
        }
        // Đang đọc dở thì dừng: bỏ chương thiếu để lần sau quét lại từ đầu
        if (_halted && continuous) break;

        final lines = <String>[];
        for (final screen in stripRepeatedEdges(pages)) {
          appendScreen(lines, screen);
        }
        final paragraphs = linesToParagraphs(lines);
        if (paragraphs.isEmpty) {
          end = 'Không đọc được chữ trên trang này';
          break;
        }

        if (chapters.isNotEmpty &&
            _print(chapters.last.paragraphs) == _print(paragraphs)) {
          if (!continuous || ++duplicates > 1) {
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
          chapters.add(WdeScrapedChapter(
            index: chapters.length,
            title: isChapterHeading(paragraphs.first)
                ? paragraphs.first
                : 'Chương ${chapters.length + 1}',
            paragraphs: paragraphs,
          ));
          added++;
          await _saveCheckpoint();
        }

        if (!continuous) {
          end = 'Xong';
          break;
        }
        if (o.chapters > 0 && added >= o.chapters) {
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
      busy = false;
      BackgroundKeeper.set('wde_ocr', false);
      say('$end · đã có ${chapters.length} chương');
    }
  }
}
