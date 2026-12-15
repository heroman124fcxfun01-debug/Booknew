import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';

class _MediaSource {
  _MediaSource(this.title, this.subtitle, this.playing, this.onAction);
  final String title;
  final String subtitle;
  final bool playing;
  final void Function(String action) onAction;
}

/// Nút trên thông báo, màn khóa, tai nghe -> lệnh cho nguồn đang phát.
class _MediaHandler extends BaseAudioHandler {
  @override
  Future<void> play() async {
    if (!playbackState.value.playing) MediaBridge._send('toggle');
  }

  @override
  Future<void> pause() async {
    if (playbackState.value.playing) MediaBridge._send('toggle');
  }

  @override
  Future<void> skipToNext() async => MediaBridge._send('next');

  @override
  Future<void> skipToPrevious() async => MediaBridge._send('prev');

  @override
  Future<void> stop() async {
    MediaBridge._send('stop');
    await super.stop();
  }

  /// Quét app khỏi danh sách tác vụ thì tắt hẳn, không đọc ngầm nữa.
  @override
  Future<void> onTaskRemoved() async {
    MediaBridge._stopAll();
    // Chờ lệnh dừng tới được bộ phát rồi mới tắt dịch vụ.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    MediaBridge._push();
  }
}

/// Đưa trạng thái đang nghe (đọc sách, sách nói) lên thanh thông báo và màn
/// khóa bằng audio_service (dùng chung cho Android và iOS).
class MediaBridge {
  MediaBridge._();

  /// Chỉ còn để đưa app ra sau (riêng Android).
  // [KOTLIN-IOS-1] Gọi mã Kotlin trong MainActivity.kt.
  static const _channel = MethodChannel('booknew/media');
  static final Map<String, _MediaSource> _sources = {};
  static _MediaHandler? _handler;
  static String? _current;
  static String _shown = '';

  static bool get active => _sources.isNotEmpty;

  /// Gọi một lần trước runApp.
  static Future<void> init() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      _handler = await AudioService.init(
        builder: () => _MediaHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'booknew_media',
          androidNotificationChannelName: 'Đang nghe',
          androidNotificationIcon: 'drawable/audio_service_play_arrow',
        ),
      );
    } catch (_) {
      // Không có thanh điều khiển thì vẫn nghe được.
    }
  }

  static void update(
    String owner, {
    required bool active,
    bool playing = false,
    String title = 'Booknew',
    String subtitle = '',
    void Function(String action)? onAction,
  }) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (active) {
      final wasPlaying = _sources[owner]?.playing ?? false;
      _sources[owner] =
          _MediaSource(title, subtitle, playing, onAction ?? (_) {});
      // Nguồn vừa bắt đầu phát chiếm thanh điều khiển.
      if (_current == null || (playing && !wasPlaying)) _current = owner;
    } else {
      if (_sources.remove(owner) == null) return;
      if (_current == owner) {
        _current = _sources.isEmpty ? null : _sources.keys.first;
      }
    }
    _push();
  }

  /// Đưa app ra sau thay vì đóng, để đang nghe không bị tắt khi bấm Back.
  static Future<void> moveToBack() => _channel.invokeMethod<void>('toBack');

  static void _send(String action) => _sources[_current]?.onAction(action);

  static void _stopAll() {
    for (final source in _sources.values.toList()) {
      source.onAction('stop');
    }
  }

  static void _push() {
    final handler = _handler;
    if (handler == null) return;
    final s = _sources[_current];
    final signature =
        s == null ? '' : '$_current|${s.title}|${s.subtitle}|${s.playing}';
    if (signature == _shown) return;
    _shown = signature;
    if (s == null) {
      // idle: audio_service tắt dịch vụ và gỡ thông báo.
      handler.playbackState.add(handler.playbackState.value.copyWith(
        playing: false,
        processingState: AudioProcessingState.idle,
      ));
      return;
    }
    handler.mediaItem
        .add(MediaItem(id: 'booknew', title: s.title, artist: s.subtitle));
    handler.playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        s.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      processingState: AudioProcessingState.ready,
      playing: s.playing,
    ));
  }
}
