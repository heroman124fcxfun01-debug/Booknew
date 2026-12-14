/// Bộ tách token ByteLevel BPE đọc từ `tokenizer.json` của VieNeu v3 Turbo.
library;

import 'dart:convert';

class VieNeuTokenizer {
  VieNeuTokenizer._(this._vocab, this._merges, this._added, this._unk)
      : _addedRe = _added.isEmpty
            ? null
            : RegExp((_added.keys.toList()
                  ..sort((a, b) => b.length.compareTo(a.length)))
                .map(RegExp.escape)
                .join('|'));

  factory VieNeuTokenizer.fromJson(String jsonText) {
    final root = jsonDecode(jsonText) as Map<String, dynamic>;
    final model = root['model'] as Map<String, dynamic>;
    final vocab = <String, int>{
      for (final e in (model['vocab'] as Map<String, dynamic>).entries)
        e.key: e.value as int,
    };
    final unk = vocab[model['unk_token'] ?? '<|unk|>'] ?? 43;
    final merges = <String, int>{};
    final rawMerges = (model['merges'] as List<dynamic>?) ?? const [];
    for (var i = 0; i < rawMerges.length; i++) {
      final m = rawMerges[i];
      if (m is List) {
        merges['${m[0]}\u0001${m[1]}'] = i;
      } else if (m is String) {
        final sp = m.indexOf(' ');
        if (sp > 0 && sp < m.length - 1) {
          merges['${m.substring(0, sp)}\u0001${m.substring(sp + 1)}'] = i;
        }
      }
    }
    final added = <String, int>{};
    for (final a in (root['added_tokens'] as List<dynamic>?) ?? const []) {
      final content = (a as Map<String, dynamic>)['content'] as String;
      added[content] = a['id'] as int;
      vocab.putIfAbsent(content, () => a['id'] as int);
    }
    return VieNeuTokenizer._(vocab, merges, added, unk);
  }

  final Map<String, int> _vocab;
  final Map<String, int> _merges;
  final Map<String, int> _added;
  final int _unk;
  final RegExp? _addedRe;

  static final RegExp _split = RegExp(
    r"'[sS]|'[tT]|'[rR][eE]|'[vV][eE]|'[mM]|'[lL][lL]|'[dD]|[^\r\n\p{L}\p{N}]?\p{L}+|\p{N}| ?[^\s\p{L}\p{N}]+[\r\n]*|\s*[\r\n]+|\s+(?!\S)|\s+",
    unicode: true,
  );

  static final List<String> _byteChar = () {
    var extra = 256;
    return List<String>.generate(256, (b) {
      final direct = (b >= 33 && b <= 126) ||
          (b >= 161 && b <= 172) ||
          (b >= 174 && b <= 255);
      return String.fromCharCode(direct ? b : extra++);
    });
  }();

  List<int> encode(String text) {
    final out = <int>[];
    var cursor = 0;
    for (final m in _addedRe?.allMatches(text) ?? const <RegExpMatch>[]) {
      if (m.start > cursor) _segment(text.substring(cursor, m.start), out);
      out.add(_added[m.group(0)]!);
      cursor = m.end;
    }
    if (cursor < text.length) _segment(text.substring(cursor), out);
    return out;
  }

  void _segment(String s, List<int> out) {
    var cursor = 0;
    for (final m in _split.allMatches(s)) {
      if (m.start > cursor) _piece(s.substring(cursor, m.start), out);
      _piece(m.group(0)!, out);
      cursor = m.end;
    }
    if (cursor < s.length) _piece(s.substring(cursor), out);
  }

  void _piece(String piece, List<int> out) {
    final symbols = [for (final b in utf8.encode(piece)) _byteChar[b]];
    while (symbols.length > 1) {
      var best = -1;
      var left = '';
      var right = '';
      for (var i = 0; i < symbols.length - 1; i++) {
        final rank = _merges['${symbols[i]}\u0001${symbols[i + 1]}'];
        if (rank != null && (best < 0 || rank < best)) {
          best = rank;
          left = symbols[i];
          right = symbols[i + 1];
        }
      }
      if (best < 0) break;
      for (var i = 0; i < symbols.length - 1; i++) {
        if (symbols[i] == left && symbols[i + 1] == right) {
          symbols[i] = '$left$right';
          symbols.removeAt(i + 1);
        }
      }
    }
    for (final s in symbols) {
      out.add(_vocab[s] ?? _unk);
    }
  }
}
