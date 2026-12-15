/// Chia câu và chuyển chữ đã chuẩn hóa sang âm vị.
library;

import 'g2p_vi.dart';

export 'text_normalizer.dart';

/// Chia đoạn thành các cụm tối đa khoảng 32 từ, gộp câu quá ngắn.
/// [quickStart] cắt cụm đầu tại dấu phẩy để bắt đầu phát sớm hơn.
/// [compounds] là từ ghép 2 tiếng, không được cắt ngang khi câu quá dài.
List<String> splitIntoChunks(String text,
    {bool quickStart = false, Set<String> compounds = const {}}) {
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
      var i = 0;
      while (i < words.length) {
        var end = i + 32 > words.length ? words.length : i + 32;
        // Lùi điểm cắt để không xé đôi từ ghép như "nhân vật".
        while (end < words.length &&
            end > i + 24 &&
            compounds.contains('${words[end - 1]} ${words[end]}'.toLowerCase())) {
          end--;
        }
        final slice = words.sublist(i, end);
        i = end;
        current.add(slice.join(' '));
        count += slice.length;
        if (count >= 32 || i < words.length) {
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
  if (quickStart && merged.isNotEmpty) {
    final head = RegExp(r'^(.{15,60}?[,;:]) (.{15,})$').firstMatch(merged.first);
    if (head != null) merged.replaceRange(0, 1, [head[1]!, head[2]!]);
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
    // Từ lạ (tên riêng, từ ghép): ghép từ những từ quen, không được thì đánh vần.
    return _compound(lower) ?? _spell(lower);
  }

  /// "fireball" -> "fire" + "ball" khi từ điển không có sẵn cả từ.
  String? _compound(String w) {
    if (w.length < 6 || !_ascii(w)) return null;
    String? best;
    var bestScore = 0;
    for (var i = 3; i <= w.length - 3; i++) {
      final left = _english[w.substring(0, i)];
      final right = _english[w.substring(i)];
      if (left == null || right == null) continue;
      final score = i < w.length - i ? i : w.length - i;
      if (score > bestScore) {
        bestScore = score;
        best = '$left $right';
      }
    }
    return best;
  }

  /// Tên chữ cái tiếng Anh, dùng khi đánh vần.
  static const _letterNames = {
    'a': 'ˈeɪ', 'b': 'bˈiː', 'c': 'sˈiː', 'd': 'dˈiː', 'e': 'ˈiː',
    'f': 'ˈɛf', 'g': 'dʒˈiː', 'h': 'ˈeɪtʃ', 'i': 'ˈaɪ', 'j': 'dʒˈeɪ',
    'k': 'kˈeɪ', 'l': 'ˈɛl', 'm': 'ˈɛm', 'n': 'ˈɛn', 'o': 'ˈoʊ', 'p': 'pˈiː',
    'q': 'kjˈuː', 'r': 'ˈɑːɹ', 's': 'ˈɛs', 't': 'tˈiː', 'u': 'jˈuː',
    'v': 'vˈiː', 'w': 'dˈʌbəljˌuː', 'x': 'ˈɛks', 'y': 'wˈaɪ', 'z': 'zˈiː', //
  };

  String _spell(String w) => w
      .split('')
      .map((c) => _letterNames[c] ?? phonemizeVietnameseSyllable(c) ?? '')
      .where((x) => x.isNotEmpty)
      .join(' ');

  static bool _ascii(String w) => RegExp(r"^[a-z'-]+$").hasMatch(w);

  /// Từ ngắn của tiếng Anh, cũng viết được như âm tiết tiếng Việt không dấu.
  static const _function = {
    'a', 'an', 'the', 'i', 'it', 'in', 'on', 'at', 'to', 'he', 'me', 'be',
    'my', 'by', 'go', 'no', 'so', 'do', 'am', 'up', 'can', 'not', 'but', //
  };

  /// Chữ không dấu mà từ điển Anh có, hoặc không thể là âm tiết tiếng Việt.
  bool _mayBeEnglish(String w) =>
      _ascii(w) &&
      (_english.containsKey(w) || phonemizeVietnameseSyllable(w) == null);

  /// Từ nào nên đọc kiểu Anh dù cũng là âm tiết tiếng Việt ("a", "the", "to").
  /// Xét từng cụm chữ không dấu liền nhau (ngắt ở dấu câu và chữ có dấu): chữ
  /// Việt thật hầu như luôn có dấu nên cụm có từ Anh là đọc cả cụm kiểu Anh.
  Set<int> _englishContext(List<String> words) {
    final out = <int>{};
    var i = 0;
    while (i < words.length) {
      var j = i;
      while (j < words.length && _mayBeEnglish(words[j])) {
        j++;
      }
      if (j == i) {
        i++;
        continue;
      }
      _markRun(words, i, j, out);
      i = j;
    }
    return out;
  }

  void _markRun(List<String> words, int from, int to, Set<int> out) {
    final n = to - from;
    if (n < 2) return;
    bool strong(int k) => phonemizeVietnameseSyllable(words[k]) == null;
    var strongCount = 0;
    var functionCount = 0;
    for (var k = from; k < to; k++) {
      if (strong(k)) {
        strongCount++;
      } else if (_function.contains(words[k])) {
        functionCount++;
      }
    }
    final english = <int>{
      for (var k = from; k < to; k++)
        if (strong(k)) k,
    };
    final mostly = n >= 3 &&
        (strongCount > 0
            ? strongCount * 2 >= n
            : functionCount * 2 >= n);
    if (mostly) {
      english.addAll([for (var k = from; k < to; k++) k]);
    } else if (strongCount > 0) {
      // Từ ngắn kề chữ Anh thì theo chữ Anh; từ lọt giữa hai chữ Anh cũng vậy.
      var changed = true;
      while (changed) {
        changed = false;
        for (var k = from; k < to; k++) {
          if (english.contains(k)) continue;
          final left = k > from && english.contains(k - 1);
          final right = k + 1 < to && english.contains(k + 1);
          if ((left && right) ||
              ((left || right) && _function.contains(words[k]))) {
            english.add(k);
            changed = true;
          }
        }
      }
    }
    out.addAll(english.where((k) => _english.containsKey(words[k])));
  }

  static const _places = {
    'ngoài', 'trong', 'trên', 'dưới', 'giữa', 'bên', 'quanh', 'dọc', 'phía',
    'cạnh' //
  };
  static const _times = {
    'hôm nay', 'hôm qua', 'đêm qua', 'đêm nay', 'sáng nay', 'sáng sớm',
    'chiều nay', 'tối nay', 'lúc này', 'lúc đó', 'bây giờ', 'sau đó',
    'trước đây' //
  };
  static const _aspects = {'đang', 'đã', 'sẽ', 'vẫn', 'bỗng', 'chợt', 'liền', 'cứ'};
  static const _joiners = {
    'và', 'thì', 'mà', 'nên', 'nhưng', 'hay', 'hoặc', 'rồi', 'vì', 'nếu', 'tuy'
  };

  /// Nghỉ nhẹ sau trạng ngữ đầu câu: "Ngoài đồi, gió đang trở lạnh".
  Set<int> _pauses(List<String> words) {
    final out = <int>{};
    var start = 0;
    for (var i = 0; i <= words.length; i++) {
      if (i < words.length && !',.!?;:'.contains(words[i])) continue;
      final n = i - start;
      if (n >= 4) {
        final w = words.sublist(start, i);
        var cut = -1;
        if (_times.contains('${w[0]} ${w[1]}')) {
          cut = 1;
        } else if (_places.contains(w[0]) && !_aspects.contains(w[1])) {
          cut = 1;
        }
        if (cut > 0 &&
            !_joiners.contains(w[cut + 1]) &&
            !_aspects.contains(w[cut + 1]) &&
            w.skip(cut + 2).take(2).any(_aspects.contains)) {
          out.add(start + cut);
        }
      }
      start = i + 1;
    }
    return out;
  }

  String phonemize(String normalized) {
    final words = [
      for (final m in _token.allMatches(normalized)) m[0]!.toLowerCase()
    ];
    final english = _englishContext(words);
    final pauses = _pauses(words);
    final out = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final t = words[i];
      if (',.!?;:'.contains(t)) {
        if (out.isNotEmpty) out.write(t == ';' || t == ':' ? ',' : t);
        continue;
      }
      final ipa = english.contains(i) ? _english[t]! : _word(t);
      if (ipa.isEmpty) continue;
      if (out.isNotEmpty) out.write(' ');
      out.write(ipa);
      if (pauses.contains(i)) out.write(',');
    }
    return out.toString();
  }
}
