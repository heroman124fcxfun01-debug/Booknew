import 'dart:io';

import 'package:booknew/features/reader/data/reader_cast.dart';
import 'package:booknew/features/studio/kokoro/en_text.dart';
import 'package:booknew/features/studio/kokoro/zh_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final g2p = ChineseG2p.parse([
    for (final name in ['chars', 'words', 'syllables'])
      File('assets/zh/$name.tsv').readAsStringSync(),
  ]);

  test('chữ Hán ra âm vị, mọi ký hiệu mô hình đều hiểu', () {
    final out = g2p.phonemes('你好，世界。', (w) => w);
    expect(out, contains('ni↓'));
    expect(out, contains(','));
    expect(out.endsWith('.'), isTrue);
    expect(kokoroTokens(out).single.length, out.runes.length);
    expect(g2p.segment('我们今天很高兴').first, '我们');
  });

  test('đọc số tiếng Trung', () {
    expect(chineseNumber(15), '十五');
    expect(chineseNumber(105), '一百零五');
    expect(chineseNumber(20300), '二万零三百');
    expect(normalizeChinese('2024年有50%'), '二零二四年有百分之五十');
  });

  test('nhận biết sách tiếng Trung và ngắt câu', () {
    final text = '今天天气很好，我们一起去公园。他说他很喜欢那个地方！' * 3;
    expect(detectLanguage([text]), 'zh');
    final pieces = splitSpeechPieces(text, 0, text.length);
    expect(pieces.length, greaterThanOrEqualTo(6));
  });
}
