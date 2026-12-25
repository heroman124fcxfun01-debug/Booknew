import 'dart:io';

import 'package:booknew/features/reader/data/chapter_jingle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chọn đúng tệp và đủ tệp nhạc', () {
    expect(jingleTrack('intro', kJingleOff), isNull);
    // Giá trị 'auto' của bản trước: không đổi bài.
    expect(jingleTrack('intro', 'auto'), isNull);
    expect(jingleTrack('intro', 'lofi'), 'asset:jingles/intro_lofi.mp3');
    expect(jingleTrack('outro', 'file:/a.mp3'), 'file:/a.mp3');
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

  test('bài kết chỉ vào ở cuối chương đủ dài', () {
    expect(outroDelay(['ngắn'], 0), isNull);
    final chapter = ['a' * 1500, 'b' * 430, 'c' * 50];
    expect(outroDelay(chapter, 0), isNull);
    expect(outroDelay(chapter, 1), const Duration(seconds: 23, milliseconds: 333));
    expect(outroDelay(chapter, 2), Duration.zero);
  });
}
