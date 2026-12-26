/// Nhạc mở đầu và kết chương: chỉ đổi bài nhạc nền, giọng đọc không dừng.
/// Nguồn và giấy phép nhạc: assets/NHAC_NGUON.md.
library;

/// Khóa phong cách -> tên hiện cho người dùng.
const kJingleStyles = <String, String>{
  'co_trang': 'Cổ trang (đàn dây)',
  'tien_hiep': 'Huyền ảo (sáo, hạc cầm)',
  'sa_truong': 'Hùng tráng (dàn nhạc)',
  'lang_man': 'Lãng mạn (piano tươi)',
  'u_am': 'U ám, bí ẩn',
  'lofi': 'Jazz thư giãn',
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
