import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../reader/services/translation_service.dart';
import '../state/ext_store.dart';

/// Tiếng gốc của truyện tranh: quyết định bộ nhận chữ và gói dịch.
enum ComicSource {
  chinese('Tiếng Trung', 'zh', TextRecognitionScript.chinese),
  japanese('Tiếng Nhật', 'ja', TextRecognitionScript.japanese),
  korean('Tiếng Hàn', 'ko', TextRecognitionScript.korean),
  english('Tiếng Anh', 'en', TextRecognitionScript.latin);

  const ComicSource(this.label, this.code, this.script);
  final String label;
  final String code;
  final TextRecognitionScript script;
}

class ComicBubble {
  const ComicBubble(this.rect, this.text);

  /// Vị trí tính theo điểm ảnh của ảnh gốc.
  final Rect rect;
  final String text;
}

class ComicPageResult {
  const ComicPageResult(this.file, this.width, this.height, this.bubbles);
  final File file;
  final double width;
  final double height;
  final List<ComicBubble> bubbles;
}

/// Nhận chữ trên từng ảnh rồi dịch sang tiếng Việt, làm lần lượt từng ảnh.
class ComicTranslator {
  ComicTranslator(this.source, String bookId)
      : _recognizer = TextRecognizer(script: source.script),
        _translator = BookTranslator(bookId, source: source.code);

  final ComicSource source;
  final TextRecognizer _recognizer;
  final BookTranslator _translator;
  final Map<String, ComicPageResult> _done = {};
  Future<void> _queue = Future<void>.value();
  bool _closed = false;

  Future<ComicPageResult> page(String url, String referer) {
    final hit = _done[url];
    if (hit != null) return Future.value(hit);
    final next = _queue.then((_) => _page(url, referer));
    _queue = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  Future<ComicPageResult> _page(String url, String referer) async {
    final hit = _done[url];
    if (hit != null) return hit;
    if (_closed) throw StateError('Đã đóng');
    final file = await ExtStore.instance.fetchPage(url, referer);
    final image = await decodeImageFromList(await file.readAsBytes());
    final bubbles = <ComicBubble>[];
    try {
      for (final (rect, text) in await _read(file, image)) {
        final joined = source == ComicSource.chinese ||
                source == ComicSource.japanese
            ? text.replaceAll('\n', '')
            : text.replaceAll('\n', ' ');
        // Bỏ số trang, dấu câu lẻ.
        if (!RegExp(r'\p{L}', unicode: true).hasMatch(joined)) continue;
        bubbles.add(
            ComicBubble(rect, await _translator.translate(joined, 'vi')));
      }
      await _translator.save();
      return _done[url] = ComicPageResult(
          file, image.width.toDouble(), image.height.toDouble(), bubbles);
    } finally {
      image.dispose();
    }
  }

  Future<List<TextBlock>> _recognize(File file) async =>
      (await _recognizer.processImage(InputImage.fromFilePath(file.path)))
          .blocks;

  /// Ảnh dải dài (webtoon) được cắt khúc để chữ không bị thu quá nhỏ.
  Future<List<(Rect, String)>> _read(File file, ui.Image image) async {
    const step = 1600, pad = 90;
    if (image.height <= step + 600) {
      return [for (final b in await _recognize(file)) (b.boundingBox, b.text)];
    }
    final out = <(Rect, String)>[];
    final tile = File('${file.path}.tile.png');
    for (var y = 0; y < image.height && !_closed; y += step) {
      final top = math.max(0, y - pad);
      final bottom = math.min(image.height, y + step + pad);
      final size = Size(image.width.toDouble(), (bottom - top).toDouble());
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
          image,
          Rect.fromLTWH(0, top.toDouble(), size.width, size.height),
          Offset.zero & size,
          Paint());
      final picture = recorder.endRecording();
      final slice = await picture.toImage(image.width, bottom - top);
      final data = await slice.toByteData(format: ui.ImageByteFormat.png);
      slice.dispose();
      picture.dispose();
      if (data == null) continue;
      await tile.writeAsBytes(data.buffer.asUint8List(), flush: true);
      for (final b in await _recognize(tile)) {
        final rect = b.boundingBox.shift(Offset(0, top.toDouble()));
        // Phần chồng giữa hai khúc chỉ tính một lần.
        if (rect.center.dy >= y && rect.center.dy < y + step) {
          out.add((rect, b.text));
        }
      }
    }
    if (await tile.exists()) await tile.delete();
    return out;
  }

  Future<void> close() async {
    _closed = true;
    try {
      await _recognizer.close();
    } catch (_) {}
    await _translator.close();
  }
}

/// Một trang truyện tranh có chữ dịch đè lên đúng vị trí chữ gốc.
class ExtTranslatedPage extends StatefulWidget {
  const ExtTranslatedPage({
    super.key,
    required this.translator,
    required this.url,
    required this.referer,
  });

  final ComicTranslator translator;
  final String url;
  final String referer;

  @override
  State<ExtTranslatedPage> createState() => _ExtTranslatedPageState();
}

class _ExtTranslatedPageState extends State<ExtTranslatedPage> {
  late Future<ComicPageResult> _result;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant ExtTranslatedPage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url || old.translator != widget.translator) _start();
  }

  // Thân khối: setState không được nhận hàm trả về Future.
  void _start() {
    _result = widget.translator.page(widget.url, widget.referer);
  }

  /// Ảnh gốc kèm nhãn trạng thái trong lúc chờ.
  Widget _original(Widget chip) => Stack(
        alignment: Alignment.topCenter,
        children: [
          Image.network(
            widget.url,
            width: double.infinity,
            fit: BoxFit.fitWidth,
            headers: {'Referer': '${widget.referer}/'},
            frameBuilder: (_, child, frame, sync) => sync || frame != null
                ? child
                : const SizedBox(height: 420, width: double.infinity),
            errorBuilder: (_, __, ___) => const SizedBox(height: 220),
          ),
          Padding(padding: const EdgeInsets.only(top: 90), child: chip),
        ],
      );

  Widget _chip(String text, {VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
              color: const Color(0xCC000000),
              borderRadius: BorderRadius.circular(99)),
          child: Text(text,
              style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
      );

  double _fontSize(String text, double width, double height) {
    for (var size = 15.0; size > 9; size -= 1) {
      final painter = TextPainter(
        text: TextSpan(
            text: text, style: TextStyle(fontSize: size, height: 1.15)),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: width);
      final fits = painter.height <= height + 8;
      painter.dispose();
      if (fits) return size;
    }
    return 9;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ComicPageResult>(
      future: _result,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _original(_chip('Đang dịch…'));
        }
        final page = snap.data;
        if (page == null) {
          return _original(_chip('Không dịch được · chạm để thử lại',
              onTap: () => setState(_start)));
        }
        return LayoutBuilder(builder: (context, box) {
          final scale = box.maxWidth / page.width;
          return SizedBox(
            width: box.maxWidth,
            height: page.height * scale,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Image.file(page.file,
                      fit: BoxFit.fill,
                      cacheWidth: (box.maxWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()),
                ),
                for (final b in page.bubbles) _bubble(b, scale, box.maxWidth),
              ],
            ),
          );
        });
      },
    );
  }

  Widget _bubble(ComicBubble b, double scale, double pageWidth) {
    final width = math.min(pageWidth, math.max(56.0, b.rect.width * scale + 8));
    final height = b.rect.height * scale + 6;
    final left = (b.rect.center.dx * scale - width / 2)
        .clamp(0.0, pageWidth - width)
        .toDouble();
    return Positioned(
      left: left,
      top: b.rect.top * scale - 3,
      width: width,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(6)),
        child: Text(
          b.text,
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
              color: Colors.black,
              height: 1.15,
              fontSize: _fontSize(b.text, width - 4, height)),
        ),
      ),
    );
  }
}
