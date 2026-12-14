/// Chuẩn hóa chữ, đổi số thành chữ, chia câu và chuyển sang âm vị.
/// Bản rút gọn của `VieNeuTextNormalizer.kt` (chưa xử lý ngày giờ, đơn vị...).
library;

import 'g2p_vi.dart';

const _digits = [
  'không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín' //
];

String _readTriple(int n, bool full) {
  final h = n ~/ 100;
  final t = (n % 100) ~/ 10;
  final u = n % 10;
  final out = <String>[];
  if (h > 0 || full) out.add('${_digits[h]} trăm');
  if (t == 0) {
    if (u > 0) {
      if (h > 0 || full) out.add('linh');
      out.add(_digits[u]);
    }
  } else {
    out.add(t == 1 ? 'mười' : '${_digits[t]} mươi');
    if (u == 1 && t > 1) {
      out.add('mốt');
    } else if (u == 5) {
      out.add('lăm');
    } else if (u > 0) {
      out.add(_digits[u]);
    }
  }
  return out.join(' ');
}

String readVietnameseNumber(String digits) {
  if (digits.length > 12 || (digits.length > 1 && digits.startsWith('0'))) {
    return digits.split('').map((d) => _digits[int.parse(d)]).join(' ');
  }
  var n = int.parse(digits);
  if (n == 0) return 'không';
  final groups = <int>[];
  while (n > 0) {
    groups.add(n % 1000);
    n ~/= 1000;
  }
  const units = ['', ' nghìn', ' triệu', ' tỷ'];
  final out = <String>[];
  for (var i = groups.length - 1; i >= 0; i--) {
    if (groups[i] == 0) continue;
    out.add('${_readTriple(groups[i], i < groups.length - 1)}${units[i]}');
  }
  return out.join(' ');
}

String normalizeText(String raw) {
  var s = composeVietnamese(raw)
      .replaceAll(RegExp('[“”"‘’«»()\\[\\]{}*_#]'), ' ')
      .replaceAll('…', '.')
      .replaceAll(RegExp(r'\.{2,}'), '.')
      .replaceAll(RegExp('[–—]'), ', ');
  s = s.replaceAll(RegExp(r'(?<=\d)\.(?=\d{3}(?!\d))'), '');
  s = s.replaceAllMapped(
      RegExp(r'(\d+),(\d+)'),
      (m) => '${readVietnameseNumber(m[1]!)} phẩy '
          '${readVietnameseNumber(m[2]!)}');
  s = s.replaceAll('%', ' phần trăm ');
  s = s.replaceAllMapped(
      RegExp(r'\d+'), (m) => ' ${readVietnameseNumber(m[0]!)} ');
  return s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s,]+'), '')
      .replaceAll(RegExp(r' (?=[,.!?;:])'), '')
      .trim();
}

/// Chia đoạn thành các cụm tối đa khoảng 32 từ, gộp câu quá ngắn.
List<String> splitIntoChunks(String text) {
  final sentences = RegExp(r'[^.!?]+[.!?]*')
      .allMatches(text)
      .map((m) => m[0]!.trim())
      .where((s) => s.isNotEmpty);
  final pieces = <String>[];
  for (final sentence in sentences) {
    var current = <String>[];
    var count = 0;
    for (final part in sentence.split(RegExp(r'(?<=[,;:]) '))) {
      final words = part.split(' ');
      if (count + words.length > 32 && current.isNotEmpty) {
        pieces.add(current.join(' '));
        current = [];
        count = 0;
      }
      for (var i = 0; i < words.length; i += 32) {
        final slice =
            words.sublist(i, i + 32 > words.length ? words.length : i + 32);
        current.add(slice.join(' '));
        count += slice.length;
        if (count >= 32) {
          pieces.add(current.join(' '));
          current = [];
          count = 0;
        }
      }
    }
    if (current.isNotEmpty) pieces.add(current.join(' '));
  }
  final merged = <String>[];
  for (final p in pieces) {
    if (merged.isNotEmpty &&
        merged.last.length < 20 &&
        merged.last.length + p.length < 170) {
      merged.last = '${merged.last} $p';
    } else {
      merged.add(p);
    }
  }
  return merged;
}

class Phonemizer {
  Phonemizer(this._english);

  /// Từ điển `eng_us.txt`: từ tiếng Anh -> IPA.
  final Map<String, String> _english;

  static Map<String, String> parseEnglish(String text) {
    final map = <String, String>{};
    for (final line in text.split('\n')) {
      final tab = line.indexOf('\t');
      if (tab <= 0 || line.startsWith('#')) continue;
      map[line.substring(0, tab)] = line.substring(tab + 1).trim();
    }
    return map;
  }

  static final RegExp _token =
      RegExp(r"[\p{L}\p{M}'-]+|[,.!?;:]", unicode: true);

  String _word(String word) {
    final lower = word.toLowerCase().replaceAll(RegExp(r"^['-]+|['-]+$"), '');
    if (lower.isEmpty) return '';
    final vi = phonemizeVietnameseSyllable(lower);
    if (vi != null) return vi;
    if (lower.contains('-')) {
      return lower.split('-').map(_word).where((w) => w.isNotEmpty).join(' ');
    }
    final en = _english[lower];
    if (en != null) return en;
    // Từ lạ: đánh vần từng chữ.
    return lower
        .split('')
        .map((c) => _english[c] ?? phonemizeVietnameseSyllable(c) ?? '')
        .where((w) => w.isNotEmpty)
        .join(' ');
  }

  String phonemize(String normalized) {
    final out = StringBuffer();
    for (final m in _token.allMatches(normalized)) {
      final t = m[0]!;
      if (',.!?;:'.contains(t)) {
        if (out.isNotEmpty) out.write(t == ';' || t == ':' ? ',' : t);
      } else {
        final ipa = _word(t);
        if (ipa.isEmpty) continue;
        if (out.isNotEmpty) out.write(' ');
        out.write(ipa);
      }
    }
    return out.toString();
  }
}
