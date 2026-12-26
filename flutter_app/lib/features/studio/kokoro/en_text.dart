/// Phần chữ của giọng Kokoro tiếng Anh (thuần Dart, có test): nhận biết sách
/// tiếng Anh, đọc số và từ viết tắt, đổi IPA sang bộ ký hiệu của Kokoro.
library;

/// Chữ chỉ tiếng Việt mới có (chữ có dấu kiểu Pháp như "é" không tính).
final _vietnamese = RegExp(
    '[ăâđêôơưĂÂĐÊÔƠƯ\u1EA0-\u1EF9]');
final _cjk = RegExp('[\u3040-\u30FF\u3400-\u9FFF\uAC00-\uD7AF]');

const _common = {
  'the', 'and', 'of', 'to', 'a', 'in', 'is', 'that', 'it', 'was', 'he', 'she',
  'you', 'i', 'his', 'her', 'with', 'for', 'on', 'as', 'had', 'but', 'not',
  'at', 'be', 'this', 'have', 'from', 'they', 'we', 'my', 'are',
};

/// true = đoạn chữ thật sự là tiếng Anh; false = không phải;
/// null = quá ngắn, chưa kết luận được.
bool? looksEnglish(Iterable<String> paragraphs) {
  final buffer = StringBuffer();
  for (final p in paragraphs) {
    buffer
      ..write(p)
      ..write(' ');
    if (buffer.length >= 6000) break;
  }
  final text = buffer.toString();
  if (text.length < 200) return null;
  if (_cjk.allMatches(text).length > text.length * 0.02) return false;
  final words = RegExp(r'\p{L}+', unicode: true)
      .allMatches(text)
      .map((m) => m[0]!.toLowerCase())
      .toList();
  if (words.length < 40) return null;
  var vietnamese = 0;
  var common = 0;
  for (final w in words) {
    if (_vietnamese.hasMatch(w)) vietnamese++;
    if (_common.contains(w)) common++;
  }
  return vietnamese < words.length * 0.03 && common > words.length * 0.18;
}

/// 'zh', 'en' hoặc 'vi' (mọi thứ còn lại); null = quá ngắn, chưa kết luận.
String? detectLanguage(Iterable<String> paragraphs) {
  final buffer = StringBuffer();
  for (final p in paragraphs) {
    buffer
      ..write(p)
      ..write(' ');
    if (buffer.length >= 6000) break;
  }
  final text = buffer.toString().replaceAll(RegExp(r'\s+'), '');
  if (text.length >= 40 &&
      RegExp('[\u4E00-\u9FFF]').allMatches(text).length > text.length * 0.4 &&
      RegExp('[\u3040-\u30FF]').allMatches(text).length < text.length * 0.02) {
    return 'zh';
  }
  return switch (looksEnglish(paragraphs)) {
    true => 'en',
    false => 'vi',
    null => null,
  };
}

const _ones = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
  'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
  'sixteen', 'seventeen', 'eighteen', 'nineteen',
];
const _tens = [
  '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty',
  'ninety',
];

String numberWords(int n) {
  if (n < 20) return _ones[n];
  if (n < 100) {
    return n % 10 == 0 ? _tens[n ~/ 10] : '${_tens[n ~/ 10]} ${_ones[n % 10]}';
  }
  if (n < 1000) {
    final rest = n % 100;
    return '${_ones[n ~/ 100]} hundred${rest == 0 ? '' : ' ${numberWords(rest)}'}';
  }
  for (final (value, name) in const [
    (1000000000, 'billion'),
    (1000000, 'million'),
    (1000, 'thousand'),
  ]) {
    if (n >= value) {
      final rest = n % value;
      return '${numberWords(n ~/ value)} $name'
          '${rest == 0 ? '' : ' ${numberWords(rest)}'}';
    }
  }
  return '$n';
}

/// Năm đọc theo hai cặp số: 1984 -> "nineteen eighty four".
String _year(int y) {
  if (y >= 2000 && y < 2010) return numberWords(y);
  final high = y ~/ 100, low = y % 100;
  if (low == 0) return '${numberWords(high)} hundred';
  return '${numberWords(high)} ${low < 10 ? 'oh ' : ''}${numberWords(low)}';
}

String _ordinal(int n) {
  final words = numberWords(n).split(' ');
  const irregular = {
    'one': 'first', 'two': 'second', 'three': 'third', 'five': 'fifth',
    'eight': 'eighth', 'nine': 'ninth', 'twelve': 'twelfth',
  };
  final last = words.removeLast();
  words.add(irregular[last] ??
      (last.endsWith('y')
          ? '${last.substring(0, last.length - 1)}ieth'
          : '${last}th'));
  return words.join(' ');
}

const _abbreviations = {
  'Mr.': 'Mister', 'Mrs.': 'Missus', 'Ms.': 'Miz', 'Dr.': 'Doctor',
  'Prof.': 'Professor', 'St.': 'Saint', 'vs.': 'versus', 'etc.': 'et cetera',
  'Lt.': 'Lieutenant', 'Capt.': 'Captain', 'Sgt.': 'Sergeant',
};

/// Số, tiền, phần trăm, từ viết tắt -> chữ đọc được.
String normalizeEnglish(String input) {
  var text = input.replaceAll('’', "'").replaceAll('‘', "'");
  for (final e in _abbreviations.entries) {
    text = text.replaceAll(
        RegExp('\\b${RegExp.escape(e.key)}(?=\\s|\$)'), e.value);
  }
  int? read(String s) {
    final digits = s.replaceAll(',', '');
    return digits.length > 12 ? null : int.tryParse(digits);
  }

  String spellDigits(String s) =>
      s.split('').map((c) => _ones[int.tryParse(c) ?? 0]).join(' ');

  return text.replaceAllMapped(
      RegExp(r'(\$)?(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d+))?(st|nd|rd|th|%)?'),
      (m) {
    final dollar = m[1] != null;
    final whole = read(m[2]!);
    final fraction = m[3];
    final suffix = m[4];
    if (whole == null) return ' ${spellDigits(m[2]!.replaceAll(',', ''))} ';
    if (suffix != null && suffix != '%') return ' ${_ordinal(whole)} ';
    var out = !dollar &&
            suffix == null &&
            fraction == null &&
            m[2]!.length == 4 &&
            whole >= 1100 &&
            whole < 2100
        ? _year(whole)
        : numberWords(whole);
    if (dollar) {
      out = '$out ${whole == 1 ? 'dollar' : 'dollars'}';
      if (fraction != null && fraction.length == 2) {
        out = '$out ${numberWords(int.parse(fraction))} cents';
      }
    } else if (fraction != null) {
      out = '$out point ${spellDigits(fraction)}';
    }
    if (suffix == '%') out = '$out percent';
    return ' $out ';
  });
}

/// Bảng ký hiệu của Kokoro v1.0 (tokenizer.json).
const kKokoroVocab = <String, int>{
  ';': 1, ':': 2, ',': 3, '.': 4, '!': 5, '?': 6, '—': 9, '…': 10, '"': 11,
  '(': 12, ')': 13, '“': 14, '”': 15, ' ': 16, '\u0303': 17, 'ʣ': 18, 'ʥ': 19,
  'ʦ': 20, 'ʨ': 21, 'ᵝ': 22, '\uAB67': 23, 'A': 24, 'I': 25, 'O': 31,
  'Q': 33, 'S': 35, 'T': 36, 'W': 39, 'Y': 41, 'ᵊ': 42, 'a': 43, 'b': 44,
  'c': 45, 'd': 46, 'e': 47, 'f': 48, 'h': 50, 'i': 51, 'j': 52, 'k': 53,
  'l': 54, 'm': 55, 'n': 56, 'o': 57, 'p': 58, 'q': 59, 'r': 60, 's': 61,
  't': 62, 'u': 63, 'v': 64, 'w': 65, 'x': 66, 'y': 67, 'z': 68, 'ɑ': 69,
  'ɐ': 70, 'ɒ': 71, 'æ': 72, 'β': 75, 'ɔ': 76, 'ɕ': 77, 'ç': 78, 'ɖ': 80,
  'ð': 81, 'ʤ': 82, 'ə': 83, 'ɚ': 85, 'ɛ': 86, 'ɜ': 87, 'ɟ': 90, 'ɡ': 92,
  'ɥ': 99, 'ɨ': 101, 'ɪ': 102, 'ʝ': 103, 'ɯ': 110, 'ɰ': 111, 'ŋ': 112,
  'ɳ': 113, 'ɲ': 114, 'ɴ': 115, 'ø': 116, 'ɸ': 118, 'θ': 119, 'œ': 120,
  'ɹ': 123, 'ɾ': 125, 'ɻ': 126, 'ʁ': 128, 'ɽ': 129, 'ʂ': 130, 'ʃ': 131,
  'ʈ': 132, 'ʧ': 133, 'ʊ': 135, 'ʋ': 136, 'ʌ': 138, 'ɣ': 139, 'ɤ': 140,
  'χ': 142, 'ʎ': 143, 'ʒ': 147, 'ʔ': 148, 'ˈ': 156, 'ˌ': 157, 'ː': 158,
  'ʰ': 162, 'ʲ': 164, '↓': 169, '→': 171, '↗': 172, '↘': 173, 'ᵻ': 177,
};

/// IPA kiểu eSpeak (từ điển eng_us.txt) -> cách ghi Kokoro được huấn luyện.
String toKokoroPhonemes(String ipa) {
  var out = ipa;
  for (final (from, to) in const [
    ('eɪ', 'A'), ('aɪ', 'I'), ('aʊ', 'W'), ('ɔɪ', 'Y'), ('oʊ', 'O'),
    ('əʊ', 'O'), ('tʃ', 'ʧ'), ('dʒ', 'ʤ'), ('ɝ', 'ɜɹ'), ('ɜːɹ', 'ɜɹ'),
    ('ɜː', 'ɜɹ'), ('ɚ', 'əɹ'), ('ɪə', 'iə'), ('n̩', 'ᵊn'), ('l̩', 'ᵊl'),
    ('ɐ', 'ə'), ('ɬ', 'l'), ('r', 'ɹ'), ('x', 'k'), ('ç', 'k'), ('ː', ''),
    ('\u0329', ''),
  ]) {
    out = out.replaceAll(from, to);
  }
  return out;
}

final _token =
    RegExp(r"[\p{L}\p{M}]+(?:'[\p{L}\p{M}]+)*|[,.!?;:—…()“”]|--+", unicode: true);

/// Cả câu -> chuỗi âm vị. [word] tra một từ (giữ nguyên hoa thường) ra IPA.
String englishPhonemes(String text, String Function(String word) word) {
  final out = StringBuffer();
  var open = false;
  for (final m in _token.allMatches(normalizeEnglish(text))) {
    var t = m[0]!;
    if (t.startsWith('--')) t = '—';
    if (kKokoroVocab.containsKey(t) && !RegExp(r'^\p{L}$', unicode: true).hasMatch(t)) {
      if (t == '(' || t == '“') {
        if (out.isNotEmpty) out.write(' ');
        out.write(t);
        open = true;
      } else if (out.isNotEmpty) {
        out.write(t);
        if (t == '—') open = false;
      }
      continue;
    }
    final ipa = toKokoroPhonemes(word(t));
    if (ipa.isEmpty) continue;
    if (out.isNotEmpty && !open) out.write(' ');
    open = false;
    out.write(ipa);
  }
  return out.toString();
}

/// Cắt chuỗi âm vị thành các đoạn vừa mô hình (tối đa [limit] ký hiệu).
List<List<int>> kokoroTokens(String phonemes, {int limit = 500}) {
  final ids = [
    for (final rune in phonemes.runes)
      if (kKokoroVocab[String.fromCharCode(rune)] case final int id) id,
  ];
  final out = <List<int>>[];
  var from = 0;
  while (ids.length - from > limit) {
    var cut = ids.lastIndexOf(16, from + limit); // ngắt ở khoảng trắng
    if (cut <= from) cut = from + limit;
    out.add(ids.sublist(from, cut));
    from = cut;
  }
  if (from < ids.length) out.add(ids.sublist(from));
  return out;
}
