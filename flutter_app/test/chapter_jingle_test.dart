import 'dart:io';

import 'package:booknew/features/reader/data/chapter_jingle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chọn đúng tệp và đủ tệp nhạc', () {
    expect(jingleTrack('intro', kJingleOff, 'lofi'), isNull);
    expect(jingleTrack('intro', kJingleAuto, 'lofi'),
        'asset:jingles/intro_lofi.mp3');
    expect(jingleTrack('outro', kJingleAuto, 'none'),
        'asset:jingles/outro_co_trang.mp3');
    expect(jingleTrack('intro', 'file:/a.mp3', null), 'file:/a.mp3');
    for (final style in kJingleStyles.keys) {
      for (final path in [
        'assets/jingles/intro_$style.mp3',
        'assets/jingles/outro_$style.mp3',
        'assets/ambient/ambient_$style.mp3',
      ]) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    }
  });

  test('bỏ qua chương ngắn', () {
    expect(longEnoughForJingle(['ngắn']), isFalse);
    expect(longEnoughForJingle(['a' * 800, 'b' * 800]), isTrue);
  });
}
