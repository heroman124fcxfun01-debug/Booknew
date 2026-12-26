/// Chia câu và chuyển chữ đã chuẩn hóa sang âm vị.
library;

import 'english_rules.dart';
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
    final stretched = _stretched(lower);
    if (stretched != null) return stretched;
    // Từ lạ: bỏ đuôi (-s, -ed, -ing…), ghép từ những từ quen, không được thì đánh vần.
    return _inflected(lower) ??
        _american(lower) ??
        _compound(lower) ??
        guessEnglish(lower) ??
        _spell(lower);
  }

  /// Tiếng kêu kéo dài hoặc lặp ("aaaa", "ôiiii", "hahaha", "huhu"): đọc như
  /// âm tiết tiếng Việt chứ không đánh vần từng chữ cái kiểu Anh ("ây ây ây").
  String? _stretched(String w) {
    final collapsed = w.replaceAllMapped(
        RegExp(r'(\p{L})\1+', unicode: true), (m) => m[1]!);
    if (collapsed != w) {
      final vi = phonemizeVietnameseSyllable(collapsed);
      if (vi != null) {
        // Kéo dài nhiều thì đọc hai nhịp cho có độ dài.
        return w.length - collapsed.length >= 3 ? '$vi $vi' : vi;
      }
      final en = _english[collapsed];
      if (en != null) return en;
    }
    final m = RegExp(r'^(\p{L}{2,3}?)\1+$', unicode: true).firstMatch(w);
    if (m != null) {
      final vi = phonemizeVietnameseSyllable(m[1]!);
      if (vi != null) {
        final times = (w.length ~/ m[1]!.length).clamp(2, 4).toInt();
        return List.filled(times, vi).join(' ');
      }
    }
    return null;
  }

  String? _stem(String stem, [List<String> extra = const ['']]) {
    for (final e in extra) {
      final ipa = _english[stem + e];
      if (ipa != null) return ipa;
    }
    return null;
  }

  /// Từ chia đuôi mà từ điển chưa có: lấy gốc rồi nối âm đuôi.
  String? _inflected(String w) {
    if (!_ascii(w)) return null;
    String? doubled(String stem) => stem.length >= 3 &&
            stem[stem.length - 1] == stem[stem.length - 2]
        ? _stem(stem.substring(0, stem.length - 1))
        : null;
    String? y(String stem) =>
        stem.endsWith('i') && stem.length > 2
            ? _stem('${stem.substring(0, stem.length - 1)}y')
            : null;
    String cut(int n) => w.substring(0, w.length - n);

    String? base;
    if (w.endsWith('ies') && w.length > 4) {
      base = _stem('${cut(3)}y');
      if (base != null) return '${base}z';
    }
    if (w.endsWith('es') && w.length > 3) {
      base = _stem(cut(2), ['', 'e']);
      if (base != null) return _plural(base);
    }
    if (w.endsWith('s') && !w.endsWith('ss') && w.length > 2) {
      base = _stem(cut(1));
      if (base != null) return _plural(base);
    }
    if (w.endsWith('ied') && w.length > 4) {
      base = _stem('${cut(3)}y');
      if (base != null) return '${base}d';
    }
    if (w.endsWith('ed') && w.length > 3) {
      base = _stem(cut(2), ['', 'e']) ?? doubled(cut(2));
      if (base != null) return _past(base);
    }
    if (w.endsWith('ing') && w.length > 4) {
      base = _stem(cut(3), ['', 'e']) ?? doubled(cut(3));
      if (base != null) return '${base}ɪŋ';
    }
    if (w.endsWith('er') && w.length > 4) {
      base = _stem(cut(2), ['', 'e']) ?? y(cut(2)) ?? doubled(cut(2));
      if (base != null) return '${base}ɚ';
    }
    if (w.endsWith('est') && w.length > 4) {
      base = _stem(cut(3), ['', 'e']) ?? y(cut(3));
      if (base != null) return '${base}əst';
    }
    if (w.endsWith('ly') && w.length > 4) {
      base = _stem(cut(2)) ?? y(cut(2));
      if (base != null) return '${base}li';
    }
    if (w.endsWith('ness') && w.length > 5) {
      base = _stem(cut(4)) ?? y(cut(4));
      if (base != null) return '${base}nəs';
    }
    if (w.endsWith('ment') && w.length > 5) {
      base = _stem(cut(4));
      if (base != null) return '${base}mənt';
    }
    if (w.endsWith('ful') && w.length > 4) {
      base = _stem(cut(3));
      if (base != null) return '${base}fəl';
    }
    if (w.endsWith('less') && w.length > 5) {
      base = _stem(cut(4));
      if (base != null) return '${base}ləs';
    }
    return null;
  }

  static String _plural(String ipa) {
    if (ipa.isEmpty) return 's';
    final last = ipa[ipa.length - 1];
    if ('szʃʒ'.contains(last) || ipa.endsWith('tʃ') || ipa.endsWith('dʒ')) {
      return '${ipa}ɪz';
    }
    return 'ptkfθ'.contains(last) ? '${ipa}s' : '${ipa}z';
  }

  static String _past(String ipa) {
    if (ipa.isEmpty) return 'd';
    final last = ipa[ipa.length - 1];
    if (last == 't' || last == 'd') return '${ipa}ɪd';
    if ('pkfsʃθ'.contains(last) || ipa.endsWith('tʃ')) return '${ipa}t';
    return '${ipa}d';
  }

  /// Chữ viết tắt tiếng Anh đọc từng chữ cái (AI, API, CEO, PDF…).
  static const _acronyms = {
    'AI', 'IT', 'US', 'UK', 'ID', 'IP', 'PC', 'CD', 'DVD', 'CI', 'USB', 'GPS',
    'SUV', 'CEO', 'CFO', 'CTO', 'FBI', 'CIA', 'NBA', 'DJ', 'IQ', 'EQ', 'MV',
    'EP', 'SEO', 'AM', 'PM', 'NY', 'HP', 'MIT', 'UCLA', 'NYU', 'USC', 'RMIT',
    'NUS', 'NTU', 'ANU', 'LSE', 'UN', 'IMF', 'WB', 'ADB', 'OECD', 'UNDP',
    'UNHCR', 'ILO', 'IAEA', 'IBM', 'BMW', 'LG', 'MSI', 'AMD', 'TSMC', 'VW',
    'GM', 'BBC', 'CNN', 'HBO', 'MTV', 'ESPN', 'NFL', 'MLB', 'UFC', 'PSG',
    'HSBC', 'ANZ', 'UOB', 'DBS', 'KFC', 'API', 'SDK', 'CPU', 'GPU', 'SSD',
    'HDD', 'OS', 'SSL', 'HTTP', 'HTTPS', 'HTML', 'CSS', 'SQL', 'XML', 'DNS',
    'LAN', 'HDMI', 'UI', 'UX', 'NFC', 'VR', 'AR', 'GPT', 'LLM', 'OCR', 'SMS',
    'MMS', 'CMS', 'CRM', 'ERP', 'KPI', 'OKR', 'IPO', 'NDA', 'MOU', 'SME', 'CV',
    'MBA', 'ROE', 'USD', 'EUR', 'GBP', 'JPY', 'CNY', 'PDF', 'URL', 'VPN',
    'TTS', 'ASR', 'CNC', 'PCR', 'LCD', 'RGB', 'IPS', 'VGA', 'FPS', 'FTP', 'MRI',
    'ECG', 'EEG', 'ICU', 'BMI', 'IVF', 'HPV', 'CPI', 'FDI', 'ODA', 'FTA', 'ETF',
    'ROA', 'EPS', 'AQI', 'CTR', 'ROAS', 'ML', 'DB', 'RTX', 'LSTM', 'RNN', 'NLP',
    'TPU', 'SLM', 'WER', 'CER', 'VAE', 'LGBT', 'OEM', 'ODM', 'SOP', 'VIP', 'DNA',
    'OK', //
  };

  String _acronym(String upper) {
    final names = [for (final c in upper.split('')) _letterNames[c.toLowerCase()]]
        .whereType<String>()
        .toList();
    // Chữ cuối nhấn chính, các chữ trước nhấn phụ.
    return [
      for (var i = 0; i < names.length; i++)
        i == names.length - 1 ? names[i] : names[i].replaceAll('ˈ', 'ˌ'),
    ].join(' ');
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

  String? _american(String w) {
    for (final spelling in americanSpellings(w)) {
      final ipa = _english[spelling] ?? _inflected(spelling);
      if (ipa != null) return ipa;
    }
    return null;
  }

  /// Chữ in hoa trùng từ thường: trong sách tiếng Anh hầu như là tiêu đề.
  static const _plainInCaps = {'IT', 'AM', 'UN', 'ID', 'AR'};

  /// Đọc một từ trong sách tiếng Anh: không thử đọc kiểu âm tiết Việt.
  String english(String word) {
    if (_acronyms.contains(word) && !_plainInCaps.contains(word)) {
      return _acronym(word);
    }
    final w = word.toLowerCase();
    final known = _english[w];
    if (known != null) return known;
    if (w.endsWith("'s")) {
      final base = _english[w.substring(0, w.length - 2)];
      if (base != null) return _plural(base);
    }
    final plain = plainLetters(w);
    return _english[plain] ??
        _inflected(w) ??
        _american(plain) ??
        _compound(w) ??
        guessEnglish(w) ??
        _spell(w.replaceAll("'", ''));
  }

  String phonemize(String normalized) {
    final raw = [for (final m in _token.allMatches(normalized)) m[0]!];
    final words = [for (final w in raw) w.toLowerCase()];
    final english = _englishContext(words);
    final pauses = _pauses(words);
    final out = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final t = words[i];
      if (',.!?;:'.contains(t)) {
        if (out.isNotEmpty) out.write(t == ';' || t == ':' ? ',' : t);
        continue;
      }
      final ipa = _acronyms.contains(raw[i])
          ? _acronym(raw[i])
          : english.contains(i)
              ? _english[t]!
              : _word(t);
      if (ipa.isEmpty) continue;
      if (out.isNotEmpty) out.write(' ');
      out.write(ipa);
      if (pauses.contains(i)) out.write(',');
    }
    return out.toString();
  }
}
