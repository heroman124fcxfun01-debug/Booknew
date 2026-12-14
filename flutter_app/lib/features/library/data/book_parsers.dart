import 'dart:convert';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import 'pdf_text.dart';

final _heading = RegExp(
  r'^(chương|chapter|hồi|quyển)\s+(\d+|[ivxlc]+)\b',
  caseSensitive: false,
);

/// Chia danh sách đoạn thành chương theo tiêu đề "Chương N".
List<PdfChapter> splitByHeading(List<String> paragraphs, String title) {
  final out = <PdfChapter>[];
  var current = title;
  var body = <String>[];
  void flush() {
    if (body.isNotEmpty) out.add(PdfChapter(current, body));
    body = <String>[];
  }

  for (final p in paragraphs) {
    if (p.length <= 90 && _heading.hasMatch(p)) {
      flush();
      current = p;
    } else {
      body.add(p);
    }
  }
  flush();
  return out;
}

String _squash(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// FB2 là XML: mỗi <section> là một chương.
List<PdfChapter> parseFb2(Uint8List bytes, String fallbackTitle) {
  final doc = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
  final out = <PdfChapter>[];
  for (final section in doc.findAllElements('section')) {
    final paragraphs = [
      for (final p in section.childElements)
        if (const ['p', 'subtitle'].contains(p.name.local) &&
            _squash(p.innerText).isNotEmpty)
          _squash(p.innerText),
    ];
    if (paragraphs.isEmpty) continue;
    final titles = section.findElements('title');
    final title = titles.isEmpty ? '' : _squash(titles.first.innerText);
    out.add(PdfChapter(
        title.isEmpty ? '$fallbackTitle ${out.length + 1}' : title,
        paragraphs));
  }
  return out;
}

/// MOBI/AZW3 không khóa DRM, nén PalmDoc hoặc không nén.
List<PdfChapter> parseMobi(Uint8List bytes, String fallbackTitle) {
  int u16(int o) => (bytes[o] << 8) | bytes[o + 1];
  int u32(int o) => (u16(o) << 16) | u16(o + 2);

  if (bytes.length < 100) throw const FormatException('Tệp MOBI bị hỏng.');
  final count = u16(76);
  final offsets = [for (var i = 0; i < count; i++) u32(78 + i * 8)]
    ..add(bytes.length);
  final head = offsets[0];
  final compression = u16(head);
  final textRecords = u16(head + 8);
  if (u16(head + 12) != 0) {
    throw const FormatException('Sách bị khóa DRM nên không đọc được.');
  }
  if (compression != 1 && compression != 2) {
    throw const FormatException(
        'Kiểu nén MOBI này (HUFF/CDIC) chưa hỗ trợ.');
  }
  var encoding = 65001;
  var flags = 0;
  if (u32(head + 16) == 0x4D4F4249) {
    encoding = u32(head + 28);
    if (u32(head + 20) >= 0xE4) flags = u16(head + 0xF2);
  }

  final out = <int>[];
  for (var r = 1; r <= textRecords && r < count; r++) {
    var data = Uint8List.sublistView(bytes, offsets[r], offsets[r + 1]);
    data = _trimTrailing(data, flags);
    out.addAll(compression == 2 ? _palmDoc(data) : data);
  }
  final html = encoding == 65001
      ? utf8.decode(out, allowMalformed: true)
      : latin1.decode(out);

  final text = html
      .replaceAll(
          RegExp(r'<(script|style)[\s\S]*?</\1>', caseSensitive: false), '')
      .replaceAll(
          RegExp(r'</(p|div|h[1-6]|li|blockquote)>|<br\s*/?>|<mbp:pagebreak\s*/?>',
              caseSensitive: false),
          '\n')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
  return splitByHeading(
    text.split('\n').map(_squash).where((l) => l.isNotEmpty).toList(),
    fallbackTitle,
  );
}

Uint8List _trimTrailing(Uint8List data, int flags) {
  var end = data.length;
  for (var bit = 15; bit > 0; bit--) {
    if (flags & (1 << bit) == 0) continue;
    var size = 0;
    for (var i = end - 4 < 0 ? 0 : end - 4; i < end; i++) {
      if (data[i] & 0x80 != 0) size = 0;
      size = (size << 7) | (data[i] & 0x7f);
    }
    end = (end - size).clamp(0, end);
  }
  if (flags & 1 != 0 && end > 0) {
    end = (end - ((data[end - 1] & 3) + 1)).clamp(0, end);
  }
  return Uint8List.sublistView(data, 0, end);
}

List<int> _palmDoc(Uint8List d) {
  final out = <int>[];
  var i = 0;
  while (i < d.length) {
    final c = d[i++];
    if (c >= 1 && c <= 8) {
      for (var k = 0; k < c && i < d.length; k++) {
        out.add(d[i++]);
      }
    } else if (c < 0x80) {
      out.add(c);
    } else if (c >= 0xC0) {
      out
        ..add(0x20)
        ..add(c ^ 0x80);
    } else if (i < d.length) {
      final pair = ((c << 8) | d[i++]) & 0x3FFF;
      final distance = pair >> 3;
      final length = (pair & 7) + 3;
      if (distance == 0 || distance > out.length) continue;
      for (var k = 0; k < length; k++) {
        out.add(out[out.length - distance]);
      }
    }
  }
  return out;
}
