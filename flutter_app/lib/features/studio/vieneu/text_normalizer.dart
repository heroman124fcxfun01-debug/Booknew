/// Chuẩn hóa văn bản trước khi đọc: ngày giờ, tiền, đơn vị, viết tắt, số La Mã,
/// số điện thoại, đường dẫn, tên thương hiệu. Chuyển từ `VieNeuTextNormalizer.kt`.
library;

import 'g2p_vi.dart';

const _digit = [
  'không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín' //
];

String _three(int n, bool full) {
  final h = n ~/ 100;
  final t = (n % 100) ~/ 10;
  final u = n % 10;
  final out = <String>[];
  if (h > 0 || full) out.add('${_digit[h]} trăm');
  if (t > 1) {
    out.add('${_digit[t]} mươi');
    if (u == 1) {
      out.add('mốt');
    } else if (u == 4) {
      out.add('tư');
    } else if (u == 5) {
      out.add('lăm');
    } else if (u > 1) {
      out.add(_digit[u]);
    }
  } else if (t == 1) {
    out.add('mười');
    if (u == 5) {
      out.add('lăm');
    } else if (u > 0) {
      out.add(_digit[u]);
    }
  } else if (u > 0) {
    if (h > 0 || full) out.add('linh');
    out.add(_digit[u]);
  }
  return out.join(' ');
}

String numberToVietnamese(int n) {
  if (n == 0) return 'không';
  if (n < 0) return 'âm ${numberToVietnamese(-n)}';
  const scales = [
    (1000000000000, 'nghìn tỷ'),
    (1000000000, 'tỷ'),
    (1000000, 'triệu'),
    (1000, 'nghìn'),
  ];
  final parts = <String>[];
  var rest = n;
  var higher = false;
  for (final (scale, label) in scales) {
    if (rest >= scale) {
      parts.add('${_three((rest ~/ scale) % 1000, higher)} $label');
      rest %= scale;
      higher = true;
    }
  }
  if (rest > 0) parts.add(_three(rest, higher));
  return parts.join(' ');
}

String _digitsOnly(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

String _readDigits(String s) =>
    _digitsOnly(s).split('').map((d) => _digit[int.parse(d)]).join(' ');

String _whole(String s) {
  final n = s.length <= 15 ? int.tryParse(s) : null;
  return n == null ? _readDigits(s) : numberToVietnamese(n);
}

String _fraction(String s) =>
    s.length <= 2 && !s.startsWith('0') ? _whole(s) : _readDigits(s);

/// Đọc một con số có thể kèm dấu nghìn hoặc dấu thập phân.
String readVietnameseNumber(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return s;
  if (RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(s)) {
    return _whole(s.replaceAll('.', ''));
  }
  if (RegExp(r'^\d{1,3}(?:\.\d{3})+,\d+$').hasMatch(s)) {
    final p = s.split(',');
    return '${_whole(p[0].replaceAll('.', ''))} phẩy ${_fraction(p[1])}';
  }
  if (RegExp(r'^\d{1,3}(?:,\d{3})+$').hasMatch(s)) {
    return _whole(s.replaceAll(',', ''));
  }
  final decimal = RegExp(r'^(\d+)[.,](\d+)$').firstMatch(s);
  if (decimal != null) {
    return '${_whole(decimal[1]!)} phẩy ${_fraction(decimal[2]!)}';
  }
  final digits = _digitsOnly(s);
  if (digits.length > 1 && digits.startsWith('0')) return _readDigits(digits);
  return _whole(digits);
}

// Ranh giới từ hiểu được chữ có dấu (\b của Dart chỉ tính chữ ASCII).
const _start = r'(?<![\p{L}\p{N}_])';
const _end = r'(?![\p{L}\p{N}_])';
const _num = r'\d+(?:[.,]\d+)*';

RegExp _re(String pattern, {bool ignoreCase = false}) =>
    RegExp(pattern, unicode: true, caseSensitive: !ignoreCase);

const _units = {
  'km/h': 'ki lô mét trên giờ', 'm/s': 'mét trên giây', 'km': 'ki lô mét',
  'cm': 'xen ti mét', 'mm': 'mi li mét', 'dm': 'đề xi mét', 'kg': 'ki lô gam',
  'mg': 'mi li gam', 'ml': 'mi li lít', 'tb': 'tê ra bai', 'gb': 'ghi ga bai',
  'mb': 'mê ga bai', 'kb': 'ki lô bai', 'ghz': 'ghi ga héc',
  'mhz': 'mê ga héc', 'khz': 'ki lô héc', 'hz': 'héc',
  'mah': 'mi li am pe giờ', 'kwh': 'ki lô oát giờ', 'kw': 'ki lô oát',
  'fps': 'khung hình trên giây', 'ms': 'mi li giây', 'ha': 'héc ta',
  'm': 'mét', 'g': 'gam', 'l': 'lít', 'w': 'oát', 'v': 'vôn', //
};

const _abbreviations = {
  'VN': 'việt nam', 'HCM': 'hồ chí minh', 'HN': 'hà nội',
  'UBND': 'ủy ban nhân dân', 'HĐND': 'hội đồng nhân dân',
  'CNTT': 'công nghệ thông tin', 'THPT': 'trung học phổ thông',
  'THCS': 'trung học cơ sở', 'ĐH': 'đại học', 'BV': 'bệnh viện',
  'TP': 'thành phố', 'NXB': 'nhà xuất bản', 'NSND': 'nghệ sĩ nhân dân',
  'NSƯT': 'nghệ sĩ ưu tú', 'PGS': 'phó giáo sư', 'GS': 'giáo sư',
  'TS': 'tiến sĩ', 'THS': 'thạc sĩ', 'BS': 'bác sĩ', 'KS': 'kỹ sư',
  'GDP': 'gi đi pi', 'VAT': 'vê a tê', 'WHO': 'vê kép hát ô',
  'UNESCO': 'u nét cô', 'ASEAN': 'a xê an', 'COVID': 'cô vít', 'MC': 'em xi',
  'TV': 'ti vi', 'ATM': 'a tê em', 'QR': 'quy rờ', 'SIM': 'sim', 'PIN': 'pin',
};

const _foreign = {
  'ä': 'a', 'Ä': 'A', 'å': 'a', 'Å': 'A', 'æ': 'ae', 'Æ': 'Ae', 'ç': 's',
  'Ç': 'S', 'ë': 'e', 'Ë': 'E', 'ï': 'i', 'Ï': 'I', 'ñ': 'nh', 'Ñ': 'Nh',
  'ö': 'o', 'Ö': 'O', 'ø': 'o', 'Ø': 'O', 'œ': 'oe', 'Œ': 'Oe', 'ü': 'u',
  'Ü': 'U', 'ÿ': 'y', 'ß': 'ss', //
};

class TextNormalizer {
  TextNormalizer([String brandsTsv = '']) {
    for (final line in brandsTsv.split('\n')) {
      if (line.trim().startsWith('#')) continue;
      final p = line.trim().split('\t');
      if (p.length < 2 || p[0].trim().isEmpty || p[1].trim().isEmpty) continue;
      final pattern =
          p[0].trim().split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
      _brands.add((
        p[0].trim().length,
        _re('(?<![\\p{L}\\p{N}])$pattern(?![\\p{L}\\p{N}])', ignoreCase: true),
        p[1].trim()
      ));
    }
    _brands.sort((a, b) => b.$1.compareTo(a.$1));
  }

  final List<(int, RegExp, String)> _brands = [];

  String normalize(String raw) {
    if (raw.trim().isEmpty) return '';
    var t = _typography(composeVietnamese(raw));
    t = t.split('').map((c) => _foreign[c] ?? c).join();
    t = _links(t);
    for (final b in _brands) {
      t = t.replaceAll(b.$2, b.$3);
    }
    t = _superscripts(t);
    t = _datesAndTimes(t);
    t = _phones(t);
    t = _money(t);
    t = _percentAndRanges(t);
    t = _measures(t);
    t = _roman(t);
    t = _abbrev(t);
    t = _symbols(t);
    t = _numbers(t);
    return _cleanup(t);
  }

  String _typography(String s) {
    var t = s
        .replaceAll(RegExp('[\u200B\u200C\u200D\uFEFF\u00AD]'), '')
        .replaceAll(RegExp('[\u00A0\u2002\u2003\u2009\u202F]'), ' ')
        .replaceAll(RegExp('[“”„«»]'), '"')
        .replaceAll(RegExp('[‘’‚´`]'), "'")
        .replaceAll(RegExp('[—–―]'), ' - ')
        .replaceAll('…', '...')
        .replaceAll(RegExp('[•·▪▫]'), ', ');
    t = t.replaceAll(RegExp(r'^\s*-\s*', multiLine: true), '');
    return t.replaceAll(RegExp(r'\.{2,}'), '.').replaceAll('"', ' ');
  }

  String _links(String s) {
    var t = s.replaceAllMapped(
        RegExp(r'([A-Za-z0-9._%+-]+)@([A-Za-z0-9.-]+\.[A-Za-z]{2,})'), (m) {
      final user =
          m[1]!.replaceAll('.', ' chấm ').replaceAll('_', ' gạch dưới ');
      return '$user a còng ${m[2]!.replaceAll('.', ' chấm ')}';
    });
    return t.replaceAllMapped(RegExp(r'https?://([^\s]+)'), (m) {
      var host = m[1]!;
      if (host.startsWith('www.')) host = host.substring(4);
      return host
          .replaceAll('.', ' chấm ')
          .replaceAll('/', ' xuyệt ')
          .replaceAll('-', ' ');
    });
  }

  String _superscripts(String s) {
    var t = s;
    const table = [
      ('km²', ' ki lô mét vuông '), ('cm²', ' xen ti mét vuông '),
      ('mm²', ' mi li mét vuông '), ('m²', ' mét vuông '),
      ('cm³', ' xen ti mét khối '), ('m³', ' mét khối '),
      ('²', ' bình phương '), ('³', ' lập phương '), ('°C', ' độ xê '),
      ('°c', ' độ xê '), ('°F', ' độ ép '), ('°', ' độ '), //
    ];
    for (final (from, to) in table) {
      t = t.replaceAll(from, to);
    }
    return t;
  }

  String? _date(String day, String month, [String? year]) {
    final d = int.parse(day);
    final m = int.parse(month);
    if (d < 1 || d > 31 || m < 1 || m > 12) return null;
    final dayWord =
        d <= 10 ? 'mùng ${numberToVietnamese(d)}' : numberToVietnamese(d);
    final monthWord = m == 4 ? 'tư' : numberToVietnamese(m);
    var out = 'ngày $dayWord tháng $monthWord';
    if (year != null) {
      final y = int.parse(year);
      if (y < 1000 || y > 2999) return null;
      out = '$out năm ${numberToVietnamese(y)}';
    }
    return out;
  }

  String _datesAndTimes(String s) {
    var t = s.replaceAllMapped(_re('${_start}T([2-7])$_end'), (m) {
      const days = ['hai', 'ba', 'tư', 'năm', 'sáu', 'bảy'];
      return 'thứ ${days[int.parse(m[1]!) - 2]}';
    });
    // "ngày 02/09/2026" không được thành "ngày ngày ...".
    t = t.replaceAll(
        _re('${_start}ngày\\s+(?=\\d{1,2}[/-]\\d{1,2}[/-]\\d{4})',
            ignoreCase: true),
        '');
    t = t.replaceAllMapped(
        _re('$_start(\\d{1,2})[/-](\\d{1,2})[/-](\\d{4})$_end'),
        (m) => _date(m[1]!, m[2]!, m[3]) ?? m[0]!);
    t = t.replaceAllMapped(
        _re('ngày\\s+(\\d{1,2})[/-](\\d{1,2})$_end', ignoreCase: true),
        (m) => _date(m[1]!, m[2]!) ?? m[0]!);
    t = t.replaceAllMapped(
        _re('$_start(\\d{1,2}):([0-5]\\d)(?::([0-5]\\d))?$_end'), (m) {
      final h = int.parse(m[1]!);
      if (h > 23) return m[0]!;
      final min = int.parse(m[2]!);
      final sec = m[3] == null ? 0 : int.parse(m[3]!);
      var out = '${numberToVietnamese(h)} giờ';
      if (min > 0) out = '$out ${numberToVietnamese(min)} phút';
      if (sec > 0) out = '$out ${numberToVietnamese(sec)} giây';
      return out;
    });
    return t.replaceAllMapped(
        _re("$_start(\\d{1,2})[hH](?:([0-5]\\d)(?:[pP]|')?)?$_end"), (m) {
      final h = int.parse(m[1]!);
      if (h > 24) return m[0]!;
      final min = m[2] == null ? 0 : int.parse(m[2]!);
      final out = '${numberToVietnamese(h)} giờ';
      return min > 0 ? '$out ${numberToVietnamese(min)} phút' : out;
    });
  }

  String _phones(String s) => s.replaceAllMapped(
          _re('$_start(?:0\\d{2,3}[\\s.\\-]?\\d{3}[\\s.\\-]?\\d{3,4}|'
              '1[89]00[\\s.\\-]?\\d{4,6})$_end'), (m) {
        final d = _digitsOnly(m[0]!);
        return d.length >= 8 && d.length <= 11 ? _readDigits(d) : m[0]!;
      });

  String _money(String s) {
    var t = s.replaceAllMapped(RegExp('\\\$\\s*($_num)'),
        (m) => '${readVietnameseNumber(m[1]!)} đô la');
    t = t.replaceAllMapped(RegExp('€\\s*($_num)'),
        (m) => '${readVietnameseNumber(m[1]!)} ơ rô');
    return t.replaceAllMapped(
        _re('($_num)\\s*(vnđ|vnd|usd|eur|jpy|gbp|đ|₫|tỷ|tr|k)$_end',
            ignoreCase: true), (m) {
      final unit = switch (m[2]!.toLowerCase()) {
        'đ' || '₫' || 'vnd' || 'vnđ' => 'đồng',
        'usd' => 'đô la',
        'eur' => 'ơ rô',
        'jpy' => 'yên',
        'gbp' => 'bảng anh',
        'k' => 'nghìn',
        'tr' => 'triệu',
        _ => 'tỷ',
      };
      return '${readVietnameseNumber(m[1]!)} $unit';
    });
  }

  String _percentAndRanges(String s) {
    final t = s.replaceAllMapped(RegExp('($_num)\\s*%'),
        (m) => '${readVietnameseNumber(m[1]!)} phần trăm');
    return t.replaceAllMapped(
        _re('$_start(\\d+(?:[.,]\\d+)?)\\s*-\\s*(\\d+(?:[.,]\\d+)?)$_end'),
        (m) =>
            '${readVietnameseNumber(m[1]!)} đến ${readVietnameseNumber(m[2]!)}');
  }

  String _measures(String s) => s.replaceAllMapped(
          _re(
              '$_start($_num)\\s*(km/h|m/s|kwh|mah|ghz|mhz|khz|fps|km|cm|mm|dm|'
              'kg|mg|ml|tb|gb|mb|kb|hz|kw|ms|ha|m|g|l|w|v)(?![\\p{L}])',
              ignoreCase: true), (m) {
        final unit = _units[m[2]!.toLowerCase()];
        return unit == null ? m[0]! : '${readVietnameseNumber(m[1]!)} $unit';
      });

  String _roman(String s) => s.replaceAllMapped(
          _re(
              '$_start(chương|phần|tập|quyển|mục|điều|thế kỷ|quận|loại|cấp|đời|'
              'lần)\\s+([IVXLC]{1,7})$_end',
              ignoreCase: true), (m) {
        const values = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100};
        var total = 0;
        var previous = 0;
        for (final c in m[2]!.split('').reversed) {
          final v = values[c];
          if (v == null) return m[0]!;
          total += v < previous ? -v : v;
          previous = v;
        }
        return total >= 1 && total <= 100
            ? '${m[1]} ${numberToVietnamese(total)}'
            : m[0]!;
      });

  String _abbrev(String s) {
    final t = s.replaceAll(_re('${_start}TP\\.?\\s*HCM$_end', ignoreCase: true),
        'thành phố hồ chí minh');
    return t.replaceAllMapped(
        _re('$_start(?:ThS|[A-ZĐƯƠ]{2,6})$_end'),
        (m) => _abbreviations[m[0]!.toUpperCase()] ?? m[0]!);
  }

  String _symbols(String s) {
    var t = s.replaceAllMapped(
        RegExp(r'(^|[\s(])-(\d)'), (m) => '${m[1]}âm ${m[2]}');
    const table = [
      (' ≥ ', ' lớn hơn hoặc bằng '), (' ≤ ', ' nhỏ hơn hoặc bằng '),
      (' ≠ ', ' khác '), (' ± ', ' cộng trừ '), (' × ', ' nhân '),
      (' ÷ ', ' chia '), (' + ', ' cộng '), (' = ', ' bằng '), (' & ', ' và '),
      (' → ', ' sang '), (' -> ', ' sang '), (' %', ' phần trăm'),
      ('%', ' phần trăm'), ('@', ' a còng '), ('#', ' thăng '), //
    ];
    for (final (from, to) in table) {
      t = t.replaceAll(from, to);
    }
    return t;
  }

  String _numbers(String s) {
    var t = s.replaceAllMapped(
        _re('$_start$_num$_end'), (m) => readVietnameseNumber(m[0]!));
    t = t.replaceAllMapped(_re(r'(\p{L}+)(\d+)'),
        (m) => '${m[1]} ${readVietnameseNumber(m[2]!)}');
    // Số dính trước chữ ("3D") cũng phải được đọc.
    return t.replaceAllMapped(
        RegExp(r'\d+'), (m) => ' ${readVietnameseNumber(m[0]!)} ');
  }

  String _cleanup(String s) {
    var t = s
        .replaceAll(RegExp(r'[()\[\]{}<>*/\\|_~^]'), ' ')
        .replaceAllMapped(RegExp(r'\s+([,.!?;:])'), (m) => m[1]!)
        .replaceAllMapped(
            RegExp(r'([,.!?;:])([^\s,.!?;:|])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll(RegExp(r'[;:]'), ',')
        .replaceAll(RegExp(r',{2,}'), ',')
        .replaceAll(RegExp(r'\.{2,}'), '.')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s,]+'), '')
        .trim();
    if (t.isNotEmpty && !'.!?,'.contains(t[t.length - 1])) t = '$t.';
    return t;
  }
}
