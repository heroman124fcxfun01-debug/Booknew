/// Tách lời thoại, đoán người nói và giới tính (rút gọn từ
/// `DialogueVoiceSegmenter.kt` + `StoryCharacterScanner.kt`).
library;

enum CastGender { male, female, unknown }

class CastCharacter {
  const CastCharacter({
    required this.name,
    required this.lines,
    required this.gender,
    this.voice,
  });

  final String name;
  final int lines;
  final CastGender gender;

  /// Giọng gán riêng; null = theo giọng Nam/Nữ mặc định.
  final String? voice;

  CastCharacter withVoice(String? v) =>
      CastCharacter(name: name, lines: lines, gender: gender, voice: v);

  Map<String, Object?> toJson() =>
      {'name': name, 'lines': lines, 'gender': gender.name, 'voice': voice};

  static CastCharacter fromJson(Map<String, dynamic> j) => CastCharacter(
        name: j['name'] as String,
        lines: j['lines'] as int? ?? 0,
        gender: CastGender.values.firstWhere((g) => g.name == j['gender'],
            orElse: () => CastGender.unknown),
        voice: j['voice'] as String?,
      );
}

/// Một đoạn liền nhau trong câu văn: [start, end) và có phải lời thoại.
class VoiceSpan {
  const VoiceSpan(this.start, this.end,
      {this.dialogue = false, this.speaker, this.gender = CastGender.unknown});

  final int start;
  final int end;
  final bool dialogue;
  final String? speaker;
  final CastGender gender;
}

const _verbs =
    'nói|hỏi|đáp|bảo|quát|hét|kêu|thì thầm|lẩm bẩm|dặn|khuyên|mắng|gọi|cười|mỉm cười|thở dài|nhắc|reo|thốt|lên tiếng|cất tiếng';

final _speaker = RegExp(
  r'(?<![\p{L}\p{M}])(\p{Lu}[\p{Ll}\p{M}]+(?:\s+\p{Lu}[\p{Ll}\p{M}]+){0,2})'
          r'(?:\s+[\p{Ll}\p{M}]+){0,2}?\s+(?:' +
      _verbs +
      r')(?![\p{L}\p{M}])',
  unicode: true,
);

const _notNames = {
  'Tiếng', 'Rồi', 'Vừa', 'Hắn', 'Nàng', 'Chàng', 'Anh', 'Cô', 'Ông', 'Bà',
  'Chị', 'Em', 'Lão', 'Cậu', 'Nói', 'Lời', 'Sau', 'Nhưng', 'Người', 'Tôi',
  'Ta', 'Một', 'Cả', 'Thấy', 'Nghe', 'Lúc', 'Bỗng', 'Chợt', 'Nó', 'Họ',
};

const _femaleWords = [
  'cô ấy', 'cô ta', 'cô bé', 'cô gái', 'chị ấy', 'bà ấy', 'bà lão', 'nàng',
  'thiếu nữ', 'tiểu thư', 'công chúa', 'phụ nữ', 'mẹ', 'cô', 'chị', 'bà',
];
const _maleWords = [
  'anh ấy', 'anh ta', 'ông ấy', 'ông lão', 'cậu ấy', 'chàng', 'hắn', 'gã',
  'lão', 'đàn ông', 'thiếu niên', 'công tử', 'bố', 'ba', 'cha', 'anh', 'ông',
  'chú', 'bác',
];
const _femaleNames = {
  'Thị', 'Lan', 'Chi', 'Vy', 'Hương', 'Linh', 'Mai', 'Trang', 'Ngọc', 'Hoa',
  'Huyền', 'Thảo', 'Yến', 'Nhi', 'Hằng', 'Nga', 'Loan', 'Trúc', 'Quỳnh', 'Dung',
};
const _maleNames = {
  'Văn', 'Minh', 'Nam', 'Khang', 'Hoàng', 'Hùng', 'Dũng', 'Tuấn', 'Phong',
  'Long', 'Sơn', 'Đức', 'Quân', 'Khải', 'Bảo', 'Vũ', 'Thành', 'Trung',
};

int _count(String lower, List<String> words) {
  var n = 0;
  for (final w in words) {
    n += RegExp('(?<![\\p{L}\\p{M}])$w(?![\\p{L}\\p{M}])', unicode: true)
        .allMatches(lower)
        .length;
  }
  return n;
}

CastGender _genderFrom(String text) {
  final lower = text.toLowerCase();
  final f = _count(lower, _femaleWords);
  final m = _count(lower, _maleWords);
  if (f > m) return CastGender.female;
  if (m > f) return CastGender.male;
  return CastGender.unknown;
}

CastGender _genderOfName(String name, CastGender hint) {
  final parts = name.split(RegExp(r'\s+'));
  if (parts.first == 'Ông' || parts.first == 'Bác') return CastGender.male;
  if (parts.first == 'Bà' || parts.first == 'Cô') return CastGender.female;
  if (_femaleNames.contains(parts.last)) return CastGender.female;
  if (_maleNames.contains(parts.last)) return CastGender.male;
  return hint;
}

String? _speakerIn(String narration) {
  for (final m in _speaker.allMatches(narration)) {
    var name = m.group(1)!.trim();
    // "Ông Bảy" giữ cả hai tiếng; "Rồi Lan" bỏ tiếng đầu.
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length > 1 && !const {'Ông', 'Bà', 'Cô', 'Bác'}.contains(parts.first) &&
        _notNames.contains(parts.first)) {
      name = parts.skip(1).join(' ');
    }
    if (!_notNames.contains(name)) return name;
  }
  return null;
}

/// Tách một đoạn văn thành phần dẫn truyện và phần lời thoại.
List<VoiceSpan> splitVoiceSpans(String text) {
  final ranges = <(int, int)>[];
  final trimmed = text.trimLeft();
  final lead = text.length - trimmed.length;
  if (RegExp(r'^[—–-]\s*\S').hasMatch(trimmed)) {
    // "— Lời thoại — lời dẫn — lời thoại"
    var at = lead + 1;
    var speaking = true;
    for (final d in RegExp(r'\s+[—–-]\s+|(?<=[,!?.…])\s*[—–]\s*')
        .allMatches(text, lead + 1)) {
      if (speaking) ranges.add((at, d.start));
      at = d.end;
      speaking = !speaking;
    }
    if (speaking) ranges.add((at, text.length));
  } else {
    for (final m in RegExp(r'“[^”]+”|"[^"]+"|«[^»]+»|「[^」]+」').allMatches(text)) {
      final inner = m[0]!.substring(1, m[0]!.length - 1).trim();
      final spoken = RegExp(r'[.!?…,]$').hasMatch(inner) ||
          inner.split(RegExp(r'\s+')).length >= 4;
      if (spoken) ranges.add((m.start, m.end));
    }
  }
  if (ranges.isEmpty) return [VoiceSpan(0, text.length)];

  final narration = StringBuffer();
  var at = 0;
  for (final (s, e) in ranges) {
    narration.write('${text.substring(at, s)} ');
    at = e;
  }
  narration.write(text.substring(at));
  final story = narration.toString();
  final speaker = _speakerIn(story);
  var gender = _genderFrom(story);
  if (speaker != null) gender = _genderOfName(speaker, gender);

  final out = <VoiceSpan>[];
  at = 0;
  for (final (s, e) in ranges) {
    if (s > at) out.add(VoiceSpan(at, s));
    out.add(VoiceSpan(s, e, dialogue: true, speaker: speaker, gender: gender));
    at = e;
  }
  if (at < text.length) out.add(VoiceSpan(at, text.length));
  return out;
}

/// Quét cả sách: ai nói nhiều nhất và đoán giới tính.
List<CastCharacter> scanStoryCharacters(Iterable<String> paragraphs,
    {int limit = 7}) {
  final lines = <String, int>{};
  final male = <String, int>{};
  final female = <String, int>{};
  for (final p in paragraphs) {
    for (final span in splitVoiceSpans(p)) {
      final name = span.speaker;
      if (!span.dialogue || name == null) continue;
      lines[name] = (lines[name] ?? 0) + 1;
      if (span.gender == CastGender.male) male[name] = (male[name] ?? 0) + 1;
      if (span.gender == CastGender.female) {
        female[name] = (female[name] ?? 0) + 1;
      }
    }
  }
  final names = lines.keys.toList()
    ..sort((a, b) => lines[b]!.compareTo(lines[a]!));
  return [
    for (final n in names.take(limit))
      CastCharacter(
        name: n,
        lines: lines[n]!,
        gender: _genderOfName(
            n,
            (female[n] ?? 0) > (male[n] ?? 0)
                ? CastGender.female
                : (male[n] ?? 0) > 0
                    ? CastGender.male
                    : CastGender.unknown),
      ),
  ];
}

/// Cắt một khoảng thành các câu/vế ngắn (giữ vị trí trong đoạn) để VieNeu
/// tạo tiếng nhanh và bôi chữ khớp hơn.
List<(int, int)> splitSpeechPieces(String text, int start, int end) {
  // Chữ Hán viết liền: cứ hai chữ tính là một tiếng.
  int words(int a, int b) {
    final part = text.substring(a, b);
    final han = RegExp('[\u4E00-\u9FFF]').allMatches(part).length;
    return RegExp('[^\\s\u4E00-\u9FFF，。！？；：、]+').allMatches(part).length +
        han ~/ 2;
  }
  final cuts = <(int, int)>[];
  var at = start;
  // Xuống dòng giữa câu (chữ tiếp theo viết thường) không phải chỗ ngắt.
  final boundary =
      RegExp(
          r'[.!?…;:]+["”’»)]*\s+|[。！？；]+[”’」』）]*\s*|\n+(?!\s*\p{Ll})',
          unicode: true);
  for (final m in boundary.allMatches(text.substring(0, end), start)) {
    cuts.add((at, m.end));
    at = m.end;
  }
  if (at < end) cuts.add((at, end));

  // Câu dài quá thì cắt thêm ở dấu phẩy.
  final short = <(int, int)>[];
  for (final (a, b) in cuts) {
    var from = a;
    if (words(a, b) > 14) {
      for (final m
          in RegExp(r',\s+|[，、]').allMatches(text.substring(0, b), a)) {
        if (words(from, m.end) >= 6 && words(m.end, b) >= 4) {
          short.add((from, m.end));
          from = m.end;
        }
      }
    }
    short.add((from, b));
  }
  // Vế 1–2 tiếng dễ bị đọc thừa: gộp với vế sau.
  final out = <(int, int)>[];
  for (final (a, b) in short) {
    if (out.isNotEmpty && words(out.last.$1, out.last.$2) < 3) {
      out.last = (out.last.$1, b);
    } else {
      out.add((a, b));
    }
  }
  return [
    for (final (a, b) in out)
      if (text.substring(a, b).contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
        (a, b),
  ];
}
