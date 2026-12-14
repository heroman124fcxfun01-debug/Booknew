import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/wde/screens/wde_browser_screen.dart';
import '../features/wde/state/wde_controller.dart';
import '../features/wde/state/wde_ocr_session.dart';

/// Thông báo tiến độ quét truyện: Tạm dừng / Quét tiếp, Lưu, chạm để xem.
class WdeNotice {
  WdeNotice._();

  static const _channel = MethodChannel('booknew/wde');
  static bool _live = false;
  static String _shown = '';

  static void attach({
    required WdeController controller,
    required GlobalKey<NavigatorState> navigator,
  }) {
    if (!Platform.isAndroid) return;
    final session = WdeOcrSession.shared;

    session.addListener(() {
      // Chỉ hiện khi phiên này có quét, không nhắc bản tạm cũ lúc mở app.
      if (session.busy) _live = true;
      if (!_live) return;
      if (!session.busy && session.chapters.isEmpty) {
        _live = false;
        _shown = '';
        _channel.invokeMethod<void>('hide').catchError((_) {});
        return;
      }
      final title = '${session.busy ? 'Đang quét' : 'Đã dừng'}'
          ' · ${session.chapters.length} chương';
      final text = session.status;
      final signature = '$title|$text|${session.busy}';
      if (signature == _shown) return;
      _shown = signature;
      _channel.invokeMethod<void>('show', {
        'title': title,
        'text': text,
        'running': session.busy,
      }).catchError((_) {});
    });

    _channel.setMethodCallHandler((call) async {
      if (call.method != 'action') return;
      switch (call.arguments as String) {
        case 'pause':
          session.stop();
        case 'resume':
          session.resume();
        case 'save':
          if (session.busy) session.stop();
          while (session.busy) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          await session.saveToLibrary(controller, session.bookTitle);
        case 'open':
          if (WdeBrowserScreen.openCount > 0) return;
          navigator.currentState?.push(MaterialPageRoute<void>(
            builder: (_) => WdeBrowserScreen(
              controller: controller,
              initialUrl: session.lastUrl.isEmpty
                  ? 'https://www.google.com'
                  : session.lastUrl,
            ),
          ));
      }
    });
  }
}
