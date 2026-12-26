/// Đoán cách đọc một từ tiếng Anh không có trong từ điển (tên riêng, từ lạ)
/// theo quy tắc chính tả, để không phải đánh vần từng chữ cái.
library;

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e',
  'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o',
  'ô': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c',
  'ñ': 'n',
};

/// "café" -> "cafe".
String plainLetters(String w) =>
    w.split('').map((c) => _accents[c] ?? c).join();

/// Cách viết kiểu Anh-Anh -> các cách viết kiểu Mỹ để tra từ điển.
List<String> americanSpellings(String w) => [
      for (final (from, to) in const [
        ('isation', 'ization'),
        ('ising', 'izing'),
        ('ised', 'ized'),
        ('ise', 'ize'),
        ('yse', 'yze'),
        ('our', 'or'),
        ('tre', 'ter'),
        ('lled', 'led'),
        ('lling', 'ling'),
        ('ence', 'ense'),
        ('ogue', 'og'),
      ])
        if (w.contains(from)) w.replaceFirst(from, to),
    ];

/// Cụm chữ -> âm. Xét theo thứ tự: cụm dài đứng trước.
const _groups = <(String, String, bool)>[
  // (chữ, âm IPA, có phải nguyên âm)
  ('tion', 'ʃən', true), ('sion', 'ʒən', true), ('ture', 'tʃɚ', true),
  ('ough', 'oʊ', true), ('augh', 'ɔː', true), ('eigh', 'eɪ', true),
  ('igh', 'aɪ', true), ('air', 'ɛɹ', true), ('ear', 'ɪɹ', true),
  ('tch', 'tʃ', false), ('dge', 'dʒ', false), ('sch', 'sk', false),
  ('ch', 'tʃ', false), ('sh', 'ʃ', false), ('th', 'θ', false),
  ('ph', 'f', false), ('wh', 'w', false), ('ck', 'k', false),
  ('ng', 'ŋ', false), ('qu', 'kw', false), ('gh', '', false),
  ('ee', 'iː', true), ('ea', 'iː', true), ('oo', 'uː', true),
  ('ou', 'aʊ', true), ('ow', 'oʊ', true), ('oi', 'ɔɪ', true),
  ('oy', 'ɔɪ', true), ('ai', 'eɪ', true), ('ay', 'eɪ', true),
  ('au', 'ɔː', true), ('aw', 'ɔː', true), ('ei', 'eɪ', true),
  ('ey', 'eɪ', true), ('ie', 'iː', true), ('oa', 'oʊ', true),
  ('ue', 'uː', true), ('ew', 'juː', true), ('ar', 'ɑːɹ', true),
  ('or', 'ɔːɹ', true), ('er', 'ɜːɹ', true), ('ir', 'ɜːɹ', true),
  ('ur', 'ɜːɹ', true),
];

const _consonants = {
  'b': 'b', 'd': 'd', 'f': 'f', 'h': 'h', 'j': 'dʒ', 'k': 'k', 'l': 'l',
  'm': 'm', 'n': 'n', 'p': 'p', 'q': 'k', 'r': 'ɹ', 's': 's', 't': 't',
  'v': 'v', 'w': 'w', 'z': 'z',
};

bool _isVowel(String c) => 'aeiouy'.contains(c);

/// null = không đọc được thành tiếng (không có nguyên âm, có số, quá ngắn).
String? guessEnglish(String word) {
  final w = plainLetters(word.toLowerCase()).replaceAll("'", '');
  if (w.length < 3 || !RegExp(r'^[a-z]+$').hasMatch(w)) return null;
  if (!w.split('').any(_isVowel)) return null;

  final out = StringBuffer();
  var stressed = false;
  void vowel(String strong, [String? weak]) {
    if (!stressed) {
      out
        ..write('ˈ')
        ..write(strong);
      stressed = true;
    } else {
      out.write(weak ?? strong);
    }
  }

  var i = 0;
  if (w.startsWith('kn') || w.startsWith('wr')) i = 1;
  while (i < w.length) {
    final c = w[i];
    final rest = w.substring(i);
    // Đuôi "e" câm làm nguyên âm trước đó đọc dài: "Kade", "Bole".
    if (rest.length == 3 &&
        rest[2] == 'e' &&
        'aeiou'.contains(c) &&
        !_isVowel(rest[1]) &&
        !'rwx'.contains(rest[1])) {
      vowel(const {
        'a': 'eɪ', 'e': 'iː', 'i': 'aɪ', 'o': 'oʊ', 'u': 'uː'
      }[c]!);
      out.write(rest[1] == 'c'
          ? 's'
          : rest[1] == 'g'
              ? 'dʒ'
              : _consonants[rest[1]] ?? '');
      break;
    }
    var matched = false;
    for (final (letters, sound, isVowel) in _groups) {
      if (!rest.startsWith(letters)) continue;
      if (letters == 'gh' && i == 0) continue;
      if (isVowel) {
        vowel(sound, sound == 'ɜːɹ' ? 'ɚ' : null);
      } else {
        out.write(sound);
      }
      i += letters.length;
      matched = true;
      break;
    }
    if (matched) continue;

    final next = i + 1 < w.length ? w[i + 1] : '';
    final last = i == w.length - 1;
    switch (c) {
      case 'a':
        last ? vowel('ɑː', 'ə') : vowel('æ', 'ə');
      case 'e':
        // "e" cuối từ thường câm.
        if (!last || !stressed) vowel('ɛ', 'ə');
      case 'i':
        last ? vowel('iː', 'i') : vowel('ɪ');
      case 'o':
        last ? vowel('oʊ') : vowel('ɑː', 'ə');
      case 'u':
        vowel('ʌ', 'ə');
      case 'y':
        if (i == 0) {
          out.write('j');
        } else if (last) {
          stressed ? out.write('i') : vowel('aɪ');
        } else {
          vowel('ɪ');
        }
      case 'c':
        out.write(next.isNotEmpty && 'eiy'.contains(next) ? 's' : 'k');
      case 'g':
        out.write(next.isNotEmpty && 'ey'.contains(next) ? 'dʒ' : 'ɡ');
      case 'x':
        out.write(i == 0 ? 'z' : 'ks');
      default:
        // Phụ âm đôi chỉ đọc một lần.
        if (next != c) out.write(_consonants[c] ?? '');
    }
    i++;
  }
  return out.toString();
}
