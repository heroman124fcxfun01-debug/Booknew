import 'package:booknew/features/extensions/data/ext_link_fix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const oldLink = 'https://s1.phatphapungdung.com/media2/bookspeak/sach-noi-new/'
      'truyen-ngan-van-hoc-nuoc-ngoai-phat-phap-ung-dung/'
      'Aq-Chinh-Truyen-02-phatphapungdung.com.mp3';
  const newLink =
      'https://media.phatphapungdung.com/data/sach-noi/sach-noi-new/'
      'truyen-ngan-van-hoc-nuoc-ngoai-phat-phap-ung-dung/'
      'Aq-Chinh-Truyen-02-phatphapungdung.com.mp3';

  test('link cũ s1.phatphapungdung.com đổi sang máy chủ media mới', () {
    expect(ExtLinkFix.apply(oldLink), newLink);
  });

  test('http hay hoa thường cũng đổi, phần sau giữ nguyên', () {
    expect(
      ExtLinkFix.apply(
          'http://S1.PhatPhapUngDung.com/media2/bookspeak/a/b.mp3?x=1'),
      'https://media.phatphapungdung.com/data/sach-noi/a/b.mp3?x=1',
    );
  });

  test('link khác hoặc link đã mới thì giữ nguyên', () {
    const archive = 'https://archive.org/download/sang-the/01.mp3';
    expect(ExtLinkFix.apply(archive), archive);
    expect(ExtLinkFix.apply(newLink), newLink);
    expect(ExtLinkFix.apply(''), '');
  });
}
