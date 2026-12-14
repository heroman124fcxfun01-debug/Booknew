import 'package:flutter/services.dart';

import '../models/cleanbook_models.dart';

/// Quét ngữ cảnh câu (Lớp 2): soi từng âm tiết theo từ điển tiếng Việt / Anh,
/// rút gọn từ `SentenceSemanticViterbiEngine.kt` (phần chấm điểm câu nghi lỗi).
class SemanticScanner {
  SemanticScanner._(this._syllables, this._english, this._words);

  final Set<String> _syllables;
  final Set<String> _english;
  final Set<String> _words;

  static SemanticScanner? _cached;

  static Future<SemanticScanner> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    Future<Set<String>> read(String name) async {
      final raw = await rootBundle.loadString('assets/$name');
      return raw
          .split('\n')
          .map((l) => l.trim().toLowerCase())
          .where((l) => l.isNotEmpty)
          .toSet();
    }

    return _cached = SemanticScanner._(
      await read('vi_syllables.txt'),
      await read('en_words.txt'),
      await read('vi_words.txt'),
    );
  }

  static final _wordRe = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static final _markRe = RegExp(r'\p{M}', unicode: true);
  static final _numberRe = RegExp(r'^\p{N}+\p{L}{0,3}$', unicode: true);
  static final _ocrRe = RegExp(r'^\p{L}+[01]+\p{L}+$', unicode: true);
  static final _repeatRe = RegExp(r'(\p{L})\1+', unicode: true);
  static const _loneOk = {'à', 'ạ', 'ơ', 'ư', 'ý', 'ô', 'á', 'ả', 'ổ', 'ở', 'ữ', 'ừ', 'ồ', 'ối', 'y'};
  static const _units = {'km', 'cm', 'mm', 'kg', 'ml', 'ha', 'gr', 'vnd', 'usd'};

  bool _isSyllable(String s) => _syllables.contains(s);

  bool _isFine(String raw, bool sentenceStart) {
    if (_markRe.hasMatch(raw) || _numberRe.hasMatch(raw)) return true;
    final lower = raw.toLowerCase();
    // Tên riêng viết hoa giữa câu và chữ viết tắt in hoa được giữ nguyên.
    final capital = raw[0] != lower[0];
    if (capital && !sentenceStart) return true;
    if (raw.length > 1 && raw == raw.toUpperCase()) return true;
    if (lower.length == 1) return _loneOk.contains(lower) || capital;
    return _isSyllable(lower) || _english.contains(lower) || _units.contains(lower);
  }

  String? _suggest(String lower) {
    if (_ocrRe.hasMatch(lower)) {
      final fixed = lower.replaceAll('0', 'o').replaceAll('1', 'l');
      if (_isSyllable(fixed) || _english.contains(fixed)) return fixed;
    }
    final single = lower.replaceAllMapped(_repeatRe, (m) => m.group(1)!);
    if (single != lower && _isSyllable(single)) return single;
    // Chữ dính liền: tách thành hai âm tiết, ưu tiên cặp có trong từ điển.
    String? split;
    for (var i = 2; i <= lower.length - 2; i++) {
      final a = lower.substring(0, i);
      final b = lower.substring(i);
      if (!_isSyllable(a) || !_isSyllable(b)) continue;
      if (_words.contains('$a $b')) return '$a $b';
      split ??= '$a $b';
    }
    return split;
  }

  SuspiciousSentenceEntry? scan({
    required int chapterIndex,
    required String chapterTitle,
    required int paragraphIndex,
    required String line,
    required Set<String> protectedProperNouns,
  }) {
    final matches = _wordRe.allMatches(line).toList();
    if (matches.length < 2) return null;
    final protected = protectedProperNouns
        .expand((n) => n.toLowerCase().split(' '))
        .toSet();

    final suspects = <String>[];
    final edits = <(int, int, String)>[];
    var lastEnd = 0;
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      if (m.start < lastEnd) continue;
      final raw = m.group(0)!;
      final before = line.substring(0, m.start).trimRight();
      final sentenceStart = before.isEmpty ||
          '.!?…:"“”-–—'.contains(before[before.length - 1]);
      final lower = raw.toLowerCase();
      if (protected.contains(lower) || _isFine(raw, sentenceStart)) continue;

      String? fix;
      var end = m.end;
      // Âm tiết bị cắt rời ("ngư ời"): thử ghép với mảnh đứng sau.
      if (i + 1 < matches.length &&
          line.substring(m.end, matches[i + 1].start) == ' ') {
        final merged = lower + matches[i + 1].group(0)!.toLowerCase();
        if (_isSyllable(merged)) {
          fix = merged;
          end = matches[i + 1].end;
        }
      }
      fix ??= _suggest(lower);
      suspects.add(raw);
      if (fix != null) {
        if (raw[0] != lower[0]) {
          fix = fix[0].toUpperCase() + fix.substring(1);
        }
        edits.add((m.start, end, fix));
        lastEnd = end;
      }
    }
    if (suspects.isEmpty) return null;

    var suggested = line;
    for (final (start, end, fix) in edits.reversed) {
      suggested = suggested.replaceRange(start, end, fix);
    }
    return SuspiciousSentenceEntry(
      id: 'sus_${chapterIndex}_$paragraphIndex',
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      paragraphIndex: paragraphIndex,
      flaggedToken: suspects.first,
      originalSentence: line,
      suggestedSentence: edits.isEmpty ? null : suggested,
      reason: 'Từ lạ / nghi sai: ${suspects.take(3).join(', ')}',
    );
  }
}
