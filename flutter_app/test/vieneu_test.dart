import 'dart:convert';
import 'dart:io';

import 'package:booknew/features/reader/data/reader_cast.dart';
import 'package:booknew/features/studio/vieneu/g2p_vi.dart';
import 'package:booknew/features/studio/vieneu/text_frontend.dart';
import 'package:booknew/features/studio/vieneu/tokenizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('âm vị tiếng Việt khớp bản Kotlin trên toàn bộ âm tiết', () {
    final wrong = <String>[];
    for (final line in File('test/golden/g2p_vi.tsv').readAsLinesSync()) {
      final [word, ipa] = line.split('\t');
      final got = phonemizeVietnameseSyllable(word) ?? '-';
      if (got != ipa) wrong.add('$word: $got != $ipa');
    }
    expect(wrong.take(10).toList(), isEmpty);
  });

  test('tách token khớp thư viện gốc', () {
    final tok = VieNeuTokenizer.fromJson(
        File('assets/vieneu_turbo/tokenizer.json').readAsStringSync());
    final cases = jsonDecode(
        File('test/golden/tokens.json').readAsStringSync()) as List<dynamic>;
    for (final c in cases) {
      expect(tok.encode(c[0] as String), (c[1] as List<dynamic>).cast<int>(),
          reason: c[0] as String);
    }
  });

  test('đọc số và chia câu', () {
    expect(readVietnameseNumber('1650'), 'một nghìn sáu trăm năm mươi');
    expect(readVietnameseNumber('105'), 'một trăm linh năm');
    expect(readVietnameseNumber('24'), 'hai mươi tư');
    final chunks = splitIntoChunks(List.filled(100, 'từ').join(' '));
    expect(chunks.every((c) => c.split(' ').length <= 32), isTrue);
    expect(chunks.join(' ').split(' ').length, 100);
  });

  test('chuẩn hóa văn bản khớp bản Kotlin', () {
    final normalizer = TextNormalizer(
        File('assets/vieneu_turbo/brands.tsv').readAsStringSync());
    final cases = jsonDecode(
            File('test/golden/normalize.json').readAsStringSync())
        as List<dynamic>;
    for (final c in cases) {
      expect(normalizer.normalize(c[0] as String), c[1] as String,
          reason: c[0] as String);
    }
  });

  test('câu quá dài không xé đôi từ ghép, xuống dòng giữa câu không ngắt', () {
    final text = [...List.filled(31, 'a'), 'nhân', 'vật', ...List.filled(10, 'b')].join(' ');
    final chunks = splitIntoChunks(text, compounds: const {'nhân vật'});
    expect(chunks.length, 2);
    expect(chunks[1].startsWith('nhân vật'), isTrue);

    const wrapped = 'Hắn là một nhân\nvật quan trọng.';
    expect(splitSpeechPieces(wrapped, 0, wrapped.length).length, 1);
  });
}
