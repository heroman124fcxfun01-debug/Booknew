import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

/// Lấy ảnh bìa nằm trong tệp sách, lưu vào [dir]. Không có bìa thì trả null.
/// EPUB, FB2, MOBI/AZW3 lấy ảnh bìa của sách; PDF dùng trang đầu.
Future<String?> extractBookCover(String ext, String path, String dir) async {
  try {
    final kind = ext.toLowerCase();
    if (kind == 'pdf') return await _pdfCover(path, dir);
    if (!const ['epub', 'fb2', 'mobi', 'azw3'].contains(kind)) return null;
    // Giải nén, giải mã ở luồng phụ cho giao diện không đứng.
    return await compute(_fileCover, (kind: kind, path: path, dir: dir));
  } catch (_) {
    return null;
  }
}

String? _fileCover(({String kind, String path, String dir}) job) {
  try {
    final bytes = File(job.path).readAsBytesSync();
    final image = job.kind == 'epub'
        ? _epubImage(bytes)
        : job.kind == 'fb2'
            ? _fb2Image(bytes)
            : _mobiImage(bytes);
    if (image == null) return null;
    final ext = _imageType(image);
    if (ext == null) return null;
    final file = File('${job.dir}/cover.$ext')..writeAsBytesSync(image);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Nhận loại ảnh theo vài byte đầu, không tin vào tên tệp.
String? _imageType(List<int> b) {
  if (b.length < 12) return null;
  if (b[0] == 0xFF && b[1] == 0xD8) return 'jpg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'png';
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'gif';
  if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) {
    return 'webp';
  }
  return null;
}

List<int>? _epubImage(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = [
    for (final f in archive)
      if (f.isFile) f,
  ];
  List<int>? read(String name) {
    for (final f in files) {
      if (f.name == name) return f.content as List<int>;
    }
    return null;
  }

  for (final entry in files) {
    if (!entry.name.toLowerCase().endsWith('.opf')) continue;
    final opf = XmlDocument.parse(
        utf8.decode(entry.content as List<int>, allowMalformed: true));
    final items = opf.findAllElements('item', namespace: '*').toList();
    String attr(XmlElement e, String name) => e.getAttribute(name) ?? '';
    final ids = [
      for (final m in opf.findAllElements('meta', namespace: '*'))
        if (attr(m, 'name') == 'cover') attr(m, 'content'),
    ];
    bool isImage(XmlElement i) => attr(i, 'media-type').startsWith('image/');
    // Theo thứ tự tin cậy: EPUB 3, EPUB 2, rồi tới tên có chữ "cover".
    final candidates = <XmlElement>[
      ...items.where((i) => attr(i, 'properties').contains('cover-image')),
      ...items.where((i) => ids.contains(attr(i, 'id')) && isImage(i)),
      ...items.where((i) =>
          isImage(i) &&
          '${attr(i, 'id')} ${attr(i, 'href')}'
              .toLowerCase()
              .contains('cover')),
    ];
    final slash = entry.name.lastIndexOf('/');
    final base = slash < 0 ? '' : entry.name.substring(0, slash + 1);
    for (final item in candidates) {
      final href = attr(item, 'href');
      if (href.isEmpty) continue;
      final image =
          read(Uri.decodeFull(Uri.parse(base).resolve(href).path));
      if (image != null && _imageType(image) != null) return image;
    }
    break;
  }
  for (final f in files) {
    final name = f.name.split('/').last.toLowerCase();
    if (name.startsWith('cover.') || name.startsWith('bia.')) {
      final image = f.content as List<int>;
      if (_imageType(image) != null) return image;
    }
  }
  return null;
}

List<int>? _fb2Image(Uint8List bytes) {
  final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
  String? id;
  for (final page in doc.findAllElements('coverpage')) {
    for (final image in page.findElements('image')) {
      for (final a in image.attributes) {
        if (a.name.local == 'href') id = a.value.replaceFirst('#', '');
      }
    }
  }
  if (id == null) return null;
  for (final b in doc.findAllElements('binary')) {
    if (b.getAttribute('id') == id) {
      return base64.decode(b.innerText.replaceAll(RegExp(r'\s'), ''));
    }
  }
  return null;
}

/// Bìa MOBI: mục EXTH 201 cho biết bìa là ảnh thứ mấy.
List<int>? _mobiImage(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final count = data.getUint16(76);
  int start(int i) => i < count ? data.getUint32(78 + i * 8) : bytes.length;
  final head = start(0);
  if (data.getUint32(head + 16) != 0x4D4F4249) return null;
  final firstImage = data.getUint32(head + 108);
  if (data.getUint32(head + 128) & 0x40 == 0) return null;
  var at = head + 16 + data.getUint32(head + 20);
  if (data.getUint32(at) != 0x45585448) return null;
  final records = data.getUint32(at + 8);
  at += 12;
  for (var i = 0; i < records; i++) {
    final type = data.getUint32(at);
    final length = data.getUint32(at + 4);
    if (length < 8) return null;
    if (type == 201) {
      final record = firstImage + data.getUint32(at + 8);
      if (record >= count) return null;
      return Uint8List.sublistView(bytes, start(record), start(record + 1));
    }
    at += length;
  }
  return null;
}

Future<String?> _pdfCover(String path, String dir) async {
  final document = await PdfDocument.openFile(path);
  try {
    if (document.pages.isEmpty) return null;
    final page = document.pages.first;
    final scale = math.min(600 / page.width, 900 / page.height);
    final rendered = await page.render(
        fullWidth: page.width * scale, fullHeight: page.height * scale);
    if (rendered == null) return null;
    final ui.Image image = await rendered.createImage();
    rendered.dispose();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) return null;
    final file = File('$dir/cover.png');
    await file.writeAsBytes(png.buffer.asUint8List());
    return file.path;
  } finally {
    await document.dispose();
  }
}
