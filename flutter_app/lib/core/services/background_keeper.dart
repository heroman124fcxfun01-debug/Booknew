import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Giữ app sống khi tắt màn hình (nghe sách, quét truyện) bằng dịch vụ
/// chạy nền có thông báo, giống ForegroundService của bản Kotlin.
/// iOS dùng chế độ nền "audio" khai báo trong Info.plist.
class BackgroundKeeper {
  BackgroundKeeper._();

  static final Set<String> _reasons = {};
  static Future<void> _queue = Future<void>.value();
  static bool _initialized = false;

  /// Còn việc đang chạy (nghe, quét, làm sạch) thì Back không được đóng app.
  static bool get busy => _reasons.isNotEmpty;

  static void set(String reason, bool active) {
    final changed = active ? _reasons.add(reason) : _reasons.remove(reason);
    if (!changed || !Platform.isAndroid) return;
    _queue = _queue.then((_) => _apply()).catchError((_) {});
  }

  static Future<void> _apply() async {
    if (!_initialized) {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'booknew_background',
          channelName: 'Booknew chạy nền',
        ),
        iosNotificationOptions: const IOSNotificationOptions(),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          allowWakeLock: true,
          allowWifiLock: true,
        ),
      );
      await FlutterForegroundTask.requestNotificationPermission();
      _initialized = true;
    }
    final running = await FlutterForegroundTask.isRunningService;
    if (_reasons.isEmpty) {
      if (running) await FlutterForegroundTask.stopService();
    } else if (!running) {
      await FlutterForegroundTask.startService(
        serviceTypes: [
          ForegroundServiceTypes.dataSync,
          ForegroundServiceTypes.mediaPlayback,
        ],
        notificationTitle: 'Booknew đang chạy',
        notificationText: 'Đang đọc sách hoặc quét truyện',
      );
    }
  }
}
