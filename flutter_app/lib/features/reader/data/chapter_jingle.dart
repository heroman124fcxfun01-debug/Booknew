/// Nhạc mở đầu và kết chương. Ảnh nhạc do tool/gen_music.py tạo.
library;

/// Khóa phong cách -> tên hiện cho người dùng.
const kJingleStyles = <String, String>{
  'co_trang': 'Cổ trang (đàn tranh)',
  'tien_hiep': 'Tiên hiệp (sáo, chuông)',
  'sa_truong': 'Sa trường (trống, kèn)',
  'lang_man': 'Lãng mạn (piano)',
  'u_am': 'U ám (chuông trầm)',
  'lofi': 'Lo-fi',
};

const kJingleOff = 'off';
const kJingleAuto = 'auto';
const kJingleFile = 'file:';

/// Chương ngắn hơn chừng này chữ thì không chèn nhạc cho đỡ phiền.
const kJingleMinChars = 1500;

bool longEnoughForJingle(List<String> paragraphs) {
  var total = 0;
  for (final p in paragraphs) {
    total += p.length;
    if (total >= kJingleMinChars) return true;
  }
  return false;
}

/// Tệp nhạc cần phát: `asset:` trong assets/, `file:` trên máy, null = không phát.
/// [part] là 'intro' hoặc 'outro'; [ambient] là khóa nhạc nền đang chọn.
String? jingleTrack(String part, String choice, String? ambient) {
  if (choice == kJingleOff) return null;
  if (choice.startsWith(kJingleFile)) return choice;
  var style = choice;
  if (choice == kJingleAuto) {
    // Theo nhạc nền: cùng phong cách nếu có, tắt nhạc nền thì cổ trang.
    style = kJingleStyles.containsKey(ambient)
        ? ambient!
        : (ambient == 'none' ? 'co_trang' : 'lang_man');
  }
  if (!kJingleStyles.containsKey(style)) return null;
  return 'asset:jingles/${part}_$style.mp3';
}
