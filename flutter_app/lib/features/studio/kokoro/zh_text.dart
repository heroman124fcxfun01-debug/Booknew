/// Chữ Hán -> âm vị cho giọng Kokoro tiếng Trung (thuần Dart, có test).
/// Bảng trong assets/zh sinh từ pypinyin (MIT), pinyin-to-ipa (MIT),
/// cách ghi của misaki (Apache-2.0) và tần suất từ của jieba (MIT).
library;

import 'dart:math';

final _han = RegExp('[\u4E00-\u9FFF]');

const _digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];

/// 0..9999 đọc theo hàng.
String _section(int n) {
  final out = StringBuffer();
  var zero = false;
  for (final (value, unit) in const [
    (1000, '千'),
    (100, '百'),
    (10, '十'),
    (1, ''),
  ]) {
    final d = n ~/ value % 10;
    if (d == 0) {
      if (out.isNotEmpty) zero = true;
      continue;
    }
    if (zero) out.write('零');
    zero = false;
    out
      ..write(_digits[d])
      ..write(unit);
  }
  return out.toString();
}

String chineseNumber(int n) {
  if (n == 0) return '零';
  final out = StringBuffer();
  var rest = n;
  if (rest >= 100000000) {
    out.write('${chineseNumber(rest ~/ 100000000)}亿');
    rest %= 100000000;
    if (rest > 0 && rest < 10000000) out.write('零');
  }
  if (rest >= 10000) {
    out.write('${_section(rest ~/ 10000)}万');
    rest %= 10000;
    if (rest > 0 && rest < 1000) out.write('零');
  }
  out.write(_section(rest));
  final s = out.toString();
  return s.startsWith('一十') ? s.substring(1) : s;
}

String _spellDigits(String s) =>
    s.split('').map((c) => _digits[int.parse(c)]).join();

/// Số trong câu tiếng Trung -> chữ Hán (năm đọc từng chữ số).
String normalizeChinese(String text) => text.replaceAllMapped(
        RegExp(r'(\d+)(?:\.(\d+))?([%％年])?'), (m) {
      final whole = m[1]!, fraction = m[2], suffix = m[3];
      if (suffix == '年' && whole.length == 4 && fraction == null) {
        return '${_spellDigits(whole)}年';
      }
      var out = whole.length > 12
          ? _spellDigits(whole)
          : chineseNumber(int.parse(whole));
      if (fraction != null) out = '$out点${_spellDigits(fraction)}';
      if (suffix == '%' || suffix == '％') return '百分之$out';
      return '$out${suffix ?? ''}';
    });

const _punctuation = {
  '。': '.', '．': '.', '，': ',', '、': ',', '！': '!', '？': '?', '：': ':',
  '；': ';', '（': '(', '）': ')', '《': '“', '》': '”', '「': '“', '」': '”',
  '『': '“', '』': '”', '“': '“', '”': '”', '…': '…', '—': '—', '.': '.',
  ',': ',', '!': '!', '?': '?', ':': ':', ';': ';',
};

class ChineseG2p {
  ChineseG2p(this._chars, this._words, this._pinyin, this._syllables)
      : _total = log(
            _words.values.fold<int>(0, (a, b) => a + b).toDouble() + 1);

  /// [files]: nội dung chars.tsv, words.tsv, syllables.tsv.
  static ChineseG2p parse(List<String> files) {
    Iterable<List<String>> rows(String text) => text
        .split('\n')
        .where((l) => l.isNotEmpty)
        .map((l) => l.trimRight().split('\t'));
    final words = <String, int>{};
    final pinyin = <String, String>{};
    for (final r in rows(files[1])) {
      words[r[0]] = int.parse(r[1]);
      if (r.length > 2 && r[2].isNotEmpty) pinyin[r[0]] = r[2];
    }
    return ChineseG2p(
      {for (final r in rows(files[0])) r[0]: r[1]},
      words,
      pinyin,
      {for (final r in rows(files[2])) r[0]: r[1]},
    );
  }

  final Map<String, String> _chars;
  final Map<String, int> _words;
  final Map<String, String> _pinyin;
  final Map<String, String> _syllables;
  final double _total;

  /// Tách từ: chọn cách chia có tổng tần suất cao nhất.
  List<String> segment(String run) {
    final n = run.length;
    final best = List<double>.filled(n + 1, 0);
    final next = List<int>.filled(n, 0);
    for (var i = n - 1; i >= 0; i--) {
      var score = double.negativeInfinity;
      for (var j = i + 1; j <= n && j - i <= 6; j++) {
        final freq = j - i == 1 ? 1 : _words[run.substring(i, j)];
        if (freq == null) continue;
        final s = log(freq) - _total + best[j];
        if (s > score) {
          score = s;
          next[i] = j;
        }
      }
      best[i] = score;
    }
    return [
      for (var i = 0; i < n; i = next[i]) run.substring(i, next[i]),
    ];
  }

  String _word(String word) {
    final pinyin = _pinyin[word]?.split(' ') ??
        [for (final c in word.split('')) _chars[c] ?? ''];
    return pinyin.map((p) => _syllables[p] ?? '').join();
  }

  /// [english] đọc chữ Latin lẫn trong câu (ra IPA).
  String phonemes(String text, String Function(String word) english) {
    final out = StringBuffer();
    var space = false;
    void add(String ipa) {
      if (ipa.isEmpty) return;
      if (space) out.write(' ');
      out.write(ipa);
      space = true;
    }

    for (final m in RegExp('[\u4E00-\u9FFF]+|[A-Za-z\']+|[^\\s]')
        .allMatches(normalizeChinese(text))) {
      final token = m[0]!;
      if (_han.hasMatch(token)) {
        for (final word in segment(token)) {
          add(_word(word));
        }
      } else if (RegExp('[A-Za-z]').hasMatch(token)) {
        add(english(token));
      } else {
        final mark = _punctuation[token];
        if (mark != null && out.isNotEmpty) out.write(mark);
      }
    }
    return out.toString();
  }
}
