/// Nhạc mở đầu và kết chương: chỉ đổi bài nhạc nền, giọng đọc không dừng.
/// Các tệp nhạc do tool/gen_music.py tạo.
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

/// Không đổi bài: nhạc nền đang chọn chạy suốt chương.
const kJingleOff = 'off';
const kJingleFile = 'file:';

/// Chương ngắn hơn chừng này chữ thì không đổi bài.
const kJingleMinChars = 1500;

/// Còn chừng này chữ (khoảng 8 giây đọc) thì chuyển sang bài kết.
const kOutroChars = 130;
const _charsPerSecond = 15;

bool longEnoughForJingle(List<String> paragraphs) {
  var total = 0;
  for (final p in paragraphs) {
    total += p.length;
    if (total >= kJingleMinChars) return true;
  }
  return false;
}

/// Đang đọc đoạn [index] thì bao lâu nữa vào bài kết; null = chưa tới lúc.
Duration? outroDelay(List<String> paragraphs, int index) {
  if (!longEnoughForJingle(paragraphs)) return null;
  var after = 0;
  for (var i = index + 1; i < paragraphs.length; i++) {
    after += paragraphs[i].length;
    if (after >= kOutroChars) return null;
  }
  final early = paragraphs[index].length + after - kOutroChars;
  return Duration(
      milliseconds: early <= 0 ? 0 : early * 1000 ~/ _charsPerSecond);
}

/// Tệp nhạc cần phát: `asset:` trong assets/, `file:` trên máy, null = không đổi.
/// [part] là 'intro' hoặc 'outro'.
String? jingleTrack(String part, String choice) {
  if (choice.startsWith(kJingleFile)) return choice;
  if (!kJingleStyles.containsKey(choice)) return null;
  return 'asset:jingles/${part}_$choice.mp3';
}
