import 'package:booknew/features/studio/kokoro/en_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nhận biết sách tiếng Anh', () {
    final en = 'It was the best of times and it was the worst of times. '
            'He said that she had not been in the house for a week. ' *
        4;
    final vi = 'Hôm ấy trời mưa rất to, cả làng không ai ra đồng. '
            'Ông lão ngồi bên bếp lửa và kể chuyện ngày xưa. ' *
        4;
    expect(looksEnglish([en]), isTrue);
    expect(looksEnglish([vi]), isFalse);
    expect(looksEnglish(['Chapter 1']), isNull);
    expect(looksEnglish(['他们今天很高兴。' * 40]), isFalse);
  });

  test('đọc số và viết tắt', () {
    expect(numberWords(2345), 'two thousand three hundred forty five');
    expect(normalizeEnglish('In 1984 Mr. Smith paid \$2.50').split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .join(' '),
        'In nineteen eighty four Mister Smith paid two dollars fifty cents');
    expect(normalizeEnglish('the 21st').trim(), 'the  twenty first');
  });

  test('đổi âm vị và cắt đoạn', () {
    expect(toKokoroPhonemes('həlˈoʊ'), 'həlˈO');
    expect(toKokoroPhonemes('tʃˈɜːtʃ'), 'ʧˈɜɹʧ');
    expect(englishPhonemes('Go, go!', (_) => 'ɡˈoʊ'), 'ɡˈO, ɡˈO!');
    final parts = kokoroTokens('ab ' * 400);
    expect(parts.length, 3);
    expect(parts.every((p) => p.length <= 500), isTrue);
  });
}
