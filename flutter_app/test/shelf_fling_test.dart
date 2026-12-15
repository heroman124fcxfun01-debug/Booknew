import 'package:booknew/features/library/widgets/library_shelf3d.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int target(double velocity, {double moved = 0.3, int start = 10}) =>
      shelfTarget(start: start, moved: moved, velocity: velocity, last: 40);

  test('vuốt nhẹ và vuốt thường chỉ qua một cuốn', () {
    for (final v in [300.0, 900.0, 1600.0, 2500.0]) {
      expect(target(v), 11);
      expect(target(-v, moved: -0.3), 9);
    }
  });

  test('giật mạnh mới bay nhiều cuốn', () {
    expect(target(2600), 12);
    expect(target(4600), 16);
    expect(target(-6000, moved: -0.3), 2);
    expect(target(8000, start: 39), 40);
  });

  test('buông tay gần như đứng yên', () {
    expect(target(0, moved: 0.2), 10);
    expect(target(0, moved: 0.6), 11);
  });
}
