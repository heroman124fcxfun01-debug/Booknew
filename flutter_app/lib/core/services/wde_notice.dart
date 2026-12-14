import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/extensions/widgets/ext_job_dialog.dart';
import '../../features/extensions/state/ext_store.dart';
import '../../features/wde/screens/wde_browser_screen.dart';
import '../../features/wde/state/wde_controller.dart';
import '../../features/wde/state/wde_ocr_session.dart';
import '../../features/wde/widgets/wde_save_form.dart';
import '../../features/settings/widgets/reading_surface.dart';

const _portName = 'booknew_wde_actions';

/// Nút bấm trên thông báo chạy ở isolate riêng, chuyển về isolate chính.
@pragma('vm:entry-point')
void wdeNoticeAction(NotificationResponse response) {
  IsolateNameServer.lookupPortByName(_portName)?.send(response.actionId);
}

/// Thông báo tiến độ quét truyện: Tạm dừng / Quét tiếp, Lưu, chạm để xem.
/// Kèm thông báo tải truyện của Thư viện mở rộng: Hủy / Dừng, Lưu.
class WdeNotice {
  WdeNotice._();

  static const _id = 4720;
  static const _extId = 4721;
  static bool _extLive = false;
  static String _extShown = '';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _port = ReceivePort();
  static bool _live = false;
  static bool _asked = false;
  static String _shown = '';
  static Future<void> _queue = Future<void>.value();

  static void attach({
    required WdeController controller,
    required GlobalKey<NavigatorState> navigator,
  }) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final session = WdeOcrSession.shared;

    final store = ExtStore.instance;

    Future<void> handle(String action) async {
      switch (action) {
        case 'ext_stop':
          if (store.job?.phase == ExtJobPhase.downloading) {
            store.stopDownload();
          } else if (store.job?.phase == ExtJobPhase.scanning) {
            await store.discardJob();
          }
        case 'ext_open' || 'ext_save':
          final context = navigator.currentState?.overlay?.context;
          final library = store.job?.library;
          if (context == null || library == null) return;
          if (action == 'ext_save') {
            await openExtSaveForm(context, library);
          } else {
            await showExtJobDialog(context, library);
          }
        case 'pause':
          session.stop();
        case 'resume':
          session.resume();
        case 'save':
          if (session.busy) session.stop();
          while (session.busy) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          final context = navigator.currentState?.overlay?.context;
          final id = session.draftId;
          if (context == null || !context.mounted || id == null) return;
          await showWdeSaveForm(context, controller, id);
        case 'open':
          if (WdeBrowserScreen.openCount > 0) return;
          navigator.currentState?.push(ReadingPageRoute<void>(
            builder: (_) => WdeBrowserScreen(
              controller: controller,
              initialUrl: session.lastUrl.isEmpty
                  ? 'https://www.google.com'
                  : session.lastUrl,
            ),
          ));
      }
    }

    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(_port.sendPort, _portName);
    _port.listen((action) {
      if (action is String) handle(action);
    });

    // Mọi lệnh thông báo xếp hàng sau khi khởi tạo xong.
    _queue = _init(handle).catchError((_) {});

    store.addListener(() => _extChanged(store));

    session.addListener(() {
      // Chỉ hiện khi phiên này có quét, không nhắc bản tạm cũ lúc mở app.
      if (session.busy) _live = true;
      if (!_live) return;
      if (!session.busy && session.chapters.isEmpty) {
        _live = false;
        _shown = '';
        _enqueue(() => _plugin.cancel(_id));
        return;
      }
      final title = '${session.busy ? 'Đang quét' : 'Đã dừng'}'
          ' · ${session.chapters.length} chương';
      final text = session.status;
      final running = session.busy;
      final signature = '$title|$text|$running';
      if (signature == _shown) return;
      _shown = signature;
      // iOS không có thông báo cố định, cập nhật liên tục sẽ rung banner mãi.
      if (Platform.isIOS && running) return;
      _enqueue(() => _show(title, text, running));
    });
  }

  static void _enqueue(Future<void> Function() job) {
    _queue = _queue.then((_) => job()).catchError((_) {});
  }

  static Future<void> _init(Future<void> Function(String) handle) async {
    await _plugin.initialize(
      InitializationSettings(
        android: const AndroidInitializationSettings('ic_stat_scan'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory('wde_paused', actions: [
              DarwinNotificationAction.plain('resume', 'Quét tiếp',
                  options: {DarwinNotificationActionOption.foreground}),
              DarwinNotificationAction.plain('save', 'Lưu',
                  options: {DarwinNotificationActionOption.foreground}),
            ]),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) =>
          handle(r.actionId ?? (r.id == _extId ? 'ext_open' : 'open')),
      onDidReceiveBackgroundNotificationResponse: wdeNoticeAction,
    );
    // Thông báo còn sót từ lần chạy trước.
    await _plugin.cancel(_id);
    await _plugin.cancel(_extId);
  }

  static void _extChanged(ExtStore store) {
    final job = store.job;
    if (job != null && job.busy) _extLive = true;
    if (!_extLive) return;
    if (job == null) {
      _extLive = false;
      _extShown = '';
      _enqueue(() => _plugin.cancel(_extId));
      return;
    }
    final title = switch (job.phase) {
      ExtJobPhase.scanning => 'Đang quét mục lục',
      ExtJobPhase.choose => 'Quét xong, chạm để chọn chương',
      ExtJobPhase.downloading => 'Đang tải truyện',
      ExtJobPhase.done => 'Tải xong, bấm Lưu',
      ExtJobPhase.failed => 'Tải truyện bị lỗi',
    };
    final text = '${job.item.title} · ${job.message}';
    final signature = '$title|$text';
    if (signature == _extShown) return;
    _extShown = signature;
    // iOS không có thông báo cố định, chỉ báo khi một bước đã xong.
    if (Platform.isIOS && job.busy) return;
    final busy = job.busy;
    final done = job.done;
    final total = job.total;
    final phase = job.phase;
    _enqueue(() async {
      await _ask();
      await _plugin.show(
        _extId,
        title,
        text,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'booknew_ext',
            'Tải truyện',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: busy,
            autoCancel: false,
            onlyAlertOnce: true,
            showProgress: busy,
            indeterminate: busy && total == 0,
            maxProgress: total,
            progress: done,
            actions: [
              if (busy)
                AndroidNotificationAction(
                  'ext_stop',
                  phase == ExtJobPhase.scanning ? 'Hủy' : 'Dừng',
                  cancelNotification: false,
                ),
              if (phase == ExtJobPhase.done)
                const AndroidNotificationAction('ext_save', 'Lưu',
                    showsUserInterface: true, cancelNotification: false),
            ],
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    });
  }

  static Future<void> _ask() async {
    if (!_asked) {
      _asked = true;
      try {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        await _plugin
            .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true);
      } catch (_) {
        // Đang có hộp xin quyền khác.
      }
    }
  }

  static Future<void> _show(String title, String text, bool running) async {
    await _ask();
    await _plugin.show(
      _id,
      title,
      text,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'booknew_wde',
          'Quét truyện',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: running,
          autoCancel: false,
          onlyAlertOnce: true,
          actions: [
            AndroidNotificationAction(
              running ? 'pause' : 'resume',
              running ? 'Tạm dừng' : 'Quét tiếp',
              cancelNotification: false,
            ),
            const AndroidNotificationAction('save', 'Lưu',
                showsUserInterface: true, cancelNotification: false),
          ],
        ),
        iOS: const DarwinNotificationDetails(categoryIdentifier: 'wde_paused'),
      ),
    );
  }
}
