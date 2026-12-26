import 'dart:io';

import 'package:booknew/features/studio/vieneu/english_rules.dart';
import 'package:booknew/features/studio/vieneu/text_frontend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('từ lạ đọc thành tiếng theo quy tắc', () {
    expect(guessEnglish('gatsby'), 'ɡˈætsbi');
    expect(guessEnglish('kade'), 'kˈeɪd');
    expect(guessEnglish('xqz'), isNull);
    expect(guessEnglish('brr'), isNull);
  });

  test('sách tiếng Anh không đánh vần tên riêng và chính tả Anh', () {
    final dict = Phonemizer.parseEnglish(
        File('assets/vieneu_turbo/eng_us.txt').readAsStringSync());
    final p = Phonemizer(dict);
    expect(p.english('Dumbledore').split(' ').length, lessThan(3));
    expect(p.english('realise'), dict['realize']);
    expect(p.english('IT'), dict['it']);
  });
}
