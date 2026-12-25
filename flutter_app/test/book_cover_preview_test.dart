import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:booknew/features/library/models/library_models.dart';
import 'package:booknew/features/library/widgets/library_book_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vẽ thử 15 mẫu bìa hoa văn (bắt lỗi vẽ) và xuất một ảnh để xem trước.
void main() {
  testWidgets('15 mẫu bìa hoa văn vẽ được', (tester) async {
    await tester.runAsync(() async {
      for (final (family, file) in const [
        ('EBGaramond', 'assets/reader_fonts/eb_garamond.ttf'),
        ('BeVietnamPro', 'assets/fonts/be_vietnam_pro_bold.ttf'),
      ]) {
        final bytes = File(file).readAsBytesSync();
        await (FontLoader(family)
              ..addFont(Future.value(ByteData.sublistView(bytes))))
            .load();
      }
    });
    final templates = BookCoverTemplate.values
        .skipWhile((t) => t != BookCoverTemplate.goldFiligree)
        .take(15)
        .toList();
    expect(templates.length, 15);

    tester.view.physicalSize = const Size(1000, 870);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: Material(
          child: Wrap(
            children: [
              for (final t in templates)
                SizedBox(
                  width: 200,
                  height: 290,
                  child: BookCoverArt(
                    template: t,
                    title: 'Truyện Kiều và những đêm trăng',
                    author: 'Nguyễn Du',
                    // Ảnh bìa giả cho các mẫu khung.
                    image: t.keepsImage
                        ? const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF8FB8C9), Color(0xFF3B5A55)],
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/cover_preview/covers.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
