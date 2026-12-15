import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

/// Cách nhập một tệp chưa phải EPUB (dùng chung Thư viện và CleanBook).
enum ImportChoice { epub, epubClean, keep }

/// Câu trạng thái và phần đã xong (0..1).
typedef ConvertProgress = void Function(String status, double fraction);

class ConvertCancelled implements Exception {}

/// Trang có ít chữ hơn mức này coi như ảnh quét.
const _minPageText = 20;

/// Đọc tệp chữ: nhận UTF-8 và UTF-16 (có dấu BOM).
String decodeBookText(List<int> bytes) {
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    final little = bytes[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
    ]);
  }
  final bom = bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF;
  return utf8.decode(bom ? bytes.sublist(3) : bytes, allowMalformed: true);
}

/// Chữ từng trang PDF: lấy lớp chữ, trang nào là ảnh thì nhận dạng chữ (OCR).
Future<List<String>> readPdfPageTexts(
  String path, {
  ConvertProgress? onProgress,
  bool Function()? cancelled,
}) async {
  final document = await PdfDocument.openFile(path);
  TextRecognizer? recognizer;
  Directory? temporary;
  try {
    final total = document.pages.length;
    final pages = <String>[];
    for (var i = 0; i < total; i++) {
      if (cancelled?.call() ?? false) throw ConvertCancelled();
      final page = document.pages[i];
      var text = (await page.loadText())?.fullText ?? '';
      if (text.trim().length < _minPageText) {
        onProgress?.call('Nhận dạng chữ trang ${i + 1}/$total', i / total);
        recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
        temporary ??=
            await Directory.systemTemp.createTemp('booknew_ocr');
        final read = await _recognize(
            page, recognizer, File('${temporary.path}/page.png'));
        if (read.length > text.trim().length) text = read;
      } else {
        onProgress?.call('Đang lấy chữ trang ${i + 1}/$total', i / total);
      }
      pages.add(text);
    }
    return pages;
  } finally {
    await recognizer?.close();
    try {
      await temporary?.delete(recursive: true);
    } catch (_) {}
    await document.dispose();
  }
}

Future<String> _recognize(
    PdfPage page, TextRecognizer recognizer, File file) async {
  // Ngang khoảng 1600 điểm ảnh là đủ nét cho chữ sách mà không tốn RAM.
  final scale = math.min(1600 / page.width, 3000 / page.height);
  final rendered = await page.render(
      fullWidth: page.width * scale, fullHeight: page.height * scale);
  if (rendered == null) return '';
  final ui.Image image = await rendered.createImage();
  rendered.dispose();
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (png == null) return '';
  await file.writeAsBytes(png.buffer.asUint8List(), flush: true);
  final result =
      await recognizer.processImage(InputImage.fromFilePath(file.path));
  return [
    for (final block in result.blocks)
      for (final line in block.lines) line.text,
  ].join('\n');
}
