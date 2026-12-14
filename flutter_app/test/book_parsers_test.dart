import 'dart:convert';
import 'dart:typed_data';
import 'package:booknew/features/library/data/book_parsers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('FB2 chia theo section', () {
    final chapters = parseFb2(
      Uint8List.fromList(utf8.encode(
          '<FictionBook><body><section><title><p>Một</p></title>'
          '<p>Xin  chào.</p></section></body></FictionBook>')),
      'Sách',
    );
    expect(chapters.single.title, 'Một');
    expect(chapters.single.paragraphs, ['Xin chào.']);
  });

  test('MOBI nén PalmDoc', () {
    // Bản ghi chữ: "<p>abc" + lặp lại "abc" (khoảng cách 3, dài 3) + "</p>".
    final text = [...ascii.encode('<p>abc'), 0x80, 0x18, ...ascii.encode('</p>')];
    final data = ByteData(78 + 16 + 16);
    data.setUint16(76, 2);
    data.setUint32(78, 94);
    data.setUint32(86, 110);
    data.setUint16(94, 2); // PalmDoc
    data.setUint16(102, 1); // một bản ghi chữ
    final file = Uint8List.fromList([...data.buffer.asUint8List(), ...text]);
    expect(parseMobi(file, 'S').single.paragraphs, ['abcabc']);
  });
}
