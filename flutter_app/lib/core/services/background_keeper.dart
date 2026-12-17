import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// Hỏi người dùng bỏ giới hạn pin cho app (một lần): máy như Samsung mặc định
  /// "tối ưu" nên khi tắt màn hình CPU bị hạ, nghe sách dễ bị ngưng vài giây.
  static Future<void> offerBatteryExemption(BuildContext context) async {
    if (!Platform.isAndroid) return;
    try {
      if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('booknew_battery_asked') ?? false) return;
      if (!context.mounted) return;
      await prefs.setBool('booknew_battery_asked', true);
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nghe mượt khi tắt màn hình',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          content: const Text(
              'Để đọc sách bằng giọng nói không bị ngưng vài giây khi tắt màn '
              'hình, hãy cho Booknew chạy "Không hạn chế" pin. Bấm Cho phép rồi '
              'chọn Có ở hộp thoại của Android.',
              style: TextStyle(fontSize: 13)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Để sau')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Cho phép')),
          ],
        ),
      );
      if (yes == true) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    } catch (_) {}
  }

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
