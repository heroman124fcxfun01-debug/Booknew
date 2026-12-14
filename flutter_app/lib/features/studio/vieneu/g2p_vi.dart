/// Chuyển âm tiết tiếng Việt sang âm vị IPA (giọng Bắc) đúng bộ ký hiệu của
/// VieNeu v3 Turbo. Chuyển 1:1 từ `VieNeuPhonemizer.kt`.
library;

const Map<String, String> _toneGroups = {
  'a': 'aàáảãạ',
  'ă': 'ăằắẳẵặ',
  'â': 'âầấẩẫậ',
  'e': 'eèéẻẽẹ',
  'ê': 'êềếểễệ',
  'i': 'iìíỉĩị',
  'o': 'oòóỏõọ',
  'ô': 'ôồốổỗộ',
  'ơ': 'ơờớởỡợ',
  'u': 'uùúủũụ',
  'ư': 'ưừứửữự',
  'y': 'yỳýỷỹỵ',
};
const List<String> _toneCodes = ['', '2', 'ɜ', '4', '5', '6'];

final Map<String, (String, String)> _baseTone = {
  for (final e in _toneGroups.entries)
    for (var i = 0; i < 6; i++) e.value[i]: (e.key, _toneCodes[i]),
};

/// Ghép dấu rời (Unicode NFD) thành chữ dựng sẵn cho tiếng Việt.
String composeVietnamese(String input) {
  if (!input.contains(RegExp('[̀-̣]'))) return input;
  const shape = {
    '̂': {'a': 'â', 'e': 'ê', 'o': 'ô'},
    '̆': {'a': 'ă'},
    '̛': {'o': 'ơ', 'u': 'ư'},
  };
  const tones = {
    '̀': 1,
    '́': 2,
    '̉': 3,
    '̃': 4,
    '̣': 5,
  };
  final out = <String>[];
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (out.isNotEmpty && (shape.containsKey(ch) || tones.containsKey(ch))) {
      final prev = out.last;
      final low = prev.toLowerCase();
      final info = _baseTone[low];
      if (info != null) {
        var base = info.$1;
        var tone = _toneCodes.indexOf(info.$2);
        if (shape.containsKey(ch)) {
          base = shape[ch]![base] ?? base;
        } else {
          tone = tones[ch]!;
        }
        final composed = _toneGroups[base]![tone];
        out.last = prev == low ? composed : composed.toUpperCase();
        continue;
      }
    }
    out.add(ch);
  }
  return out.join();
}

const _validLetters = 'aăâbcdđeêghiklmnoôơpqrstuưvxy';
const _vowels = 'aăâeêioôơuưy';

const _singleOnset = {
  'b': 'b', 'c': 'k', 'd': 'z', 'đ': 'ɗ', 'g': 'ɣ', 'h': 'h', 'k': 'k',
  'l': 'l', 'm': 'm', 'n': 'n', 'p': 'p', 'r': 'z', 's': 's', 't': 't̪',
  'v': 'v', 'x': 's', //
};

const _singleCoda = {'m': 'm', 'n': 'n', 'p': 'p', 't': 't̪', 'c': 'k'};

const _functionWords = {
  'là', 'của', 'và', 'từ', 'trong', 'ngoài', 'giữa', 'bên', 'quanh', 'cạnh',
  'dọc', 'phía', 'với', 'cho', 'để', 'mà', 'thì', 'ở', 'đã', 'đang', 'sẽ',
  'cũng', 'nhưng', 'hay', 'hoặc', 'vì', 'nên', 'rằng', 'như', 'về', 'đến',
  'tới', 'bằng', 'theo', 'này', 'đó', 'ấy', 'kia', 'một', 'các', 'những', 'có',
  'được', 'bị', 'phải', 'lại', 'còn', 'đều', 'vẫn', 'bởi', 'tại', 'vào', 'ra',
  'lên', 'qua', 'rồi', 'nữa', 'khi', 'sau', 'trước', 'trên', 'dưới', 'cả',
  'mọi', 'nào', 'đây', 'đấy', 'vậy', 'thế', 'nếu', 'tuy', 'do', 'tôi', 'ta',
  'mình', 'hắn', 'nó', 'họ', //
};

/// Trả về null nếu [rawWord] không phải một âm tiết tiếng Việt hợp lệ.
String? phonemizeVietnameseSyllable(String rawWord) {
  final word = composeVietnamese(rawWord).toLowerCase();
  if (word.isEmpty) return null;

  var tone = '';
  final stripped = StringBuffer();
  for (var i = 0; i < word.length; i++) {
    final info = _baseTone[word[i]];
    if (info != null) {
      if (info.$2.isNotEmpty) tone = info.$2;
      stripped.write(info.$1);
    } else {
      stripped.write(word[i]);
    }
  }
  final plain = stripped.toString();
  for (var i = 0; i < plain.length; i++) {
    if (!_validLetters.contains(plain[i])) return null;
  }

  var onset = '';
  var rest = plain;
  var glide = '';
  String cut(int n) => plain.substring(n);

  if (plain.startsWith('ngh')) {
    onset = 'ŋ';
    rest = cut(3);
  } else if (plain.startsWith('ng')) {
    onset = 'ŋ';
    rest = cut(2);
  } else if (plain.startsWith('nh')) {
    onset = 'ɲ';
    rest = cut(2);
  } else if (plain.startsWith('ch') || plain.startsWith('tr')) {
    onset = 'tʃ';
    rest = cut(2);
  } else if (plain.startsWith('kh')) {
    onset = 'x';
    rest = cut(2);
  } else if (plain.startsWith('ph')) {
    onset = 'f';
    rest = cut(2);
  } else if (plain.startsWith('th')) {
    onset = 't';
    rest = cut(2);
  } else if (plain.startsWith('gh')) {
    onset = 'ɣ';
    rest = cut(2);
  } else if (plain.startsWith('qu') && plain.length > 2) {
    onset = 'k';
    glide = 'w';
    rest = cut(2);
  } else if (plain.startsWith('gi')) {
    onset = 'z';
    final after = cut(2);
    if (after.isEmpty) {
      rest = 'i';
    } else if (after[0] == 'ê') {
      rest = 'i$after';
    } else if (_vowels.contains(after[0])) {
      rest = after;
    } else {
      rest = 'i$after';
    }
  } else {
    final single = _singleOnset[plain[0]];
    if (single != null) {
      onset = single;
      rest = cut(1);
    }
  }
  if (rest.isEmpty) return null;

  var coda = '';
  var rhyme = rest;
  String drop(int n) => rhyme.substring(0, rhyme.length - n);
  if (rhyme.length >= 3 && rhyme.endsWith('ng')) {
    coda = 'ŋ';
    rhyme = drop(2);
  } else if (rhyme.length >= 3 && rhyme.endsWith('nh')) {
    coda = 'ɲ';
    rhyme = drop(2);
  } else if (rhyme.length >= 3 && rhyme.endsWith('ch')) {
    coda = 'c';
    rhyme = drop(2);
  } else if (rhyme.length >= 2 &&
      _singleCoda.containsKey(rhyme[rhyme.length - 1])) {
    coda = _singleCoda[rhyme[rhyme.length - 1]]!;
    rhyme = drop(1);
  }
  if (rhyme.isEmpty) return null;

  if (glide.isEmpty && rhyme.length >= 2) {
    final first = rhyme[0];
    final second = rhyme[1];
    final medial = (first == 'o' && 'aăe'.contains(second)) ||
        (first == 'u' && 'âêơyăe'.contains(second)) ||
        (first == 'u' && second == 'a' && coda.isNotEmpty) ||
        (first == 'u' && second == 'i' && rhyme.length > 2);
    if (medial) {
      glide = 'w';
      rhyme = rhyme.substring(1);
    }
  }

  final mapped = _mapRhyme(rhyme, coda);
  if (mapped == null || mapped.$1.isEmpty) return null;
  final stress = _functionWords.contains(word) ? 'ˌ' : 'ˈ';
  return '$onset$glide$stress${mapped.$1}$tone${mapped.$2}$coda';
}

(String, String)? _mapRhyme(String rhyme, String coda) {
  final open = coda.isEmpty;
  if (open) {
    switch (rhyme) {
      case 'iêu' || 'yêu':
        return ('iɛ', 'w');
      case 'ươi':
        return ('yə', 'j');
      case 'ươu':
        return ('yə', 'w');
      case 'uôi':
        return ('uə', 'j');
      case 'oai':
        return ('waː', 'j');
      case 'oay':
        return ('wa', 'j');
      case 'oao':
        return ('waː', 'w');
      case 'oeo':
        return ('wɛ', 'w');
      case 'uyê' || 'uya':
        return ('wiɛ', '');
      case 'uyu':
        return ('wi', 'w');
    }
  }
  switch (rhyme) {
    case 'iê' || 'yê':
      return ('iɛ', '');
    case 'ươ':
      return ('yə', '');
    case 'uô':
      return ('uə', '');
    case 'ia' || 'ya':
      if (open) return ('iɛ', '');
    case 'ưa':
      if (open) return ('yə', '');
    case 'ua':
      if (open) return ('uə', '');
    case 'uy':
      return ('wi', '');
  }
  if (open) {
    switch (rhyme) {
      case 'ai':
        return ('aː', 'j');
      case 'ay':
        return ('a', 'j');
      case 'ây':
        return ('əɪ', '');
      case 'ao':
        return ('aː', 'w');
      case 'au':
        return ('a', 'w');
      case 'âu':
        return ('ə', 'w');
      case 'eo':
        return ('ɛ', 'w');
      case 'êu':
        return ('e', 'w');
      case 'iu' || 'yu':
        return ('i', 'w');
      case 'oi':
        return ('ɔ', 'j');
      case 'ôi':
        return ('o', 'j');
      case 'ơi':
        return ('əː', 'j');
      case 'ui':
        return ('u', 'j');
      case 'ưi':
        return ('y', 'j');
      case 'ưu':
        return ('y', 'w');
      case 'oe':
        return ('wɛ', '');
      case 'oa':
        return ('waː', '');
    }
  }
  if (rhyme.length == 1) {
    final ipa = switch (rhyme) {
      'a' => (coda == 'ɲ' || coda == 'c') ? 'e-' : 'aː',
      'ă' => 'a',
      'â' => 'ə',
      'e' => 'ɛ',
      'ê' => 'e',
      'i' || 'y' => 'i',
      'o' => 'ɔ',
      'ô' => 'o',
      'ơ' => 'əː',
      'u' => 'u',
      'ư' => 'y',
      _ => null,
    };
    return ipa == null ? null : (ipa, '');
  }
  if (rhyme == 'oo') return ('ɔː', '');
  return null;
}
