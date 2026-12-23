import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../reader/state/reader_audio_session.dart';
import '../../reader/models/reader_models.dart';
import '../data/system_voices.dart';
import '../models/studio_models.dart';
import '../services/vieneu_bridge.dart';

/// Complete Voice Studio Controller ported from Studio & VieNeu sections in `MainViewModel.kt`.
class StudioController extends ChangeNotifier {
  StudioController() {
    current = this;
  }

  /// Để màn đọc sách dùng chung danh sách nhạc nền đã nhập.
  static StudioController? current;

  static const _uuid = Uuid();
  static const _keyStudioSettings = 'booknew_studio_settings_v1';
  static const _keyCustomAmbientTracks = 'booknew_custom_ambient_v1';

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _ambientPreviewPlayer = AudioPlayer();

  StudioSettings _settings = const StudioSettings();
  StudioSettings get settings => _settings;

  VieNeuModelState _modelState = const VieNeuModelState();
  VieNeuModelState get modelState => _modelState;

  List<VieNeuVoiceItem> _vieNeuVoices = [];
  List<VieNeuVoiceItem> get allVieNeuVoices => _vieNeuVoices;

  /// Tên giọng VieNeu đang chọn (mặc định Hải Đăng nếu chưa chọn).
  String get selectedVieNeuVoice {
    final id = _settings.selectedVieNeuVoiceId;
    return _vieNeuVoices.any((v) => v.id == id)
        ? id
        : VieNeuBridge.defaultVoice;
  }

  StreamSubscription<Map<Object?, Object?>>? _vieNeuSub;

  VieNeuCloneDraft _cloneDraft = const VieNeuCloneDraft();
  VieNeuCloneDraft get cloneDraft => _cloneDraft;

  List<CustomAmbientTrack> _customAmbientTracks = [];
  List<CustomAmbientTrack> get customAmbientTracks =>
      List.unmodifiable(_customAmbientTracks);

  List<SystemVoice> _deviceVoices = const [];
  List<SystemVoice> get deviceVoices => _deviceVoices;

  String? _activePreviewTag;
  String? get activePreviewTag => _activePreviewTag;

  String? _previewingAmbientKey;
  String? get previewingAmbientKey => _previewingAmbientKey;

  bool _isImportingAmbient = false;
  bool get isImportingAmbient => _isImportingAmbient;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyStudioSettings);
    if (raw != null) {
      try {
        _settings = StudioSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        VieNeuBridge.setThreads(_settings.vieNeuThreads);
      } catch (_) {}
    }

    final ambRaw = prefs.getString(_keyCustomAmbientTracks);
    if (ambRaw != null) {
      try {
        _customAmbientTracks = (jsonDecode(ambRaw) as List<dynamic>)
            .map((e) => CustomAmbientTrack.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    await _initVieNeu();

    try {
      await _tts.setLanguage('vi-VN');
      _tts.setCompletionHandler(() {
        _activePreviewTag = null;
        notifyListeners();
      });
    } catch (_) {}

    await refreshDeviceVoices();
    notifyListeners();
  }

  bool _vieNeuInt8 = false;
  bool get vieNeuInt8 => _vieNeuInt8;

  bool _vieNeuFullOnDisk = false;
  bool get vieNeuFullOnDisk => _vieNeuFullOnDisk;

  bool _vieNeuInt8OnDisk = false;
  bool get vieNeuInt8OnDisk => _vieNeuInt8OnDisk;

  Future<void> _refreshFullOnDisk() async {
    _vieNeuFullOnDisk =
        await VieNeuBridge.call<bool>('fullOnDisk') ?? false;
    _vieNeuInt8OnDisk =
        await VieNeuBridge.call<bool>('int8OnDisk') ?? false;
    notifyListeners();
  }

  /// Gỡ đúng gói đã tải của bản 8-bit hoặc bản gốc.
  Future<void> deleteVieNeuVariant({required bool int8}) async {
    await VieNeuBridge.call<void>('deleteVariant', {'int8': int8});
    await _refreshFullOnDisk();
    _toast(int8 ? 'Đã gỡ bản 8-bit' : 'Đã gỡ bản gốc');
  }

  Future<void> setVieNeuInt8(bool value) async {
    _vieNeuInt8 = value;
    notifyListeners();
    await VieNeuBridge.call<void>('setInt8', {'value': value});
    await _refreshFullOnDisk();
  }

  Future<void> deleteVieNeuFullModel() async {
    await VieNeuBridge.call<void>('deleteFull');
    await _refreshFullOnDisk();
    _toast('Đã gỡ bản đầy đủ, giải phóng khoảng 475 MB');
  }

  Future<void> _initVieNeu() async {
    try {
      _vieNeuInt8 = await VieNeuBridge.call<bool>('getInt8') ?? false;
      await _refreshFullOnDisk();
      _vieNeuSub = VieNeuBridge.events.listen(_onVieNeuEvent);
      final status = await VieNeuBridge.call<Map<Object?, Object?>>('status');
      if (status != null) _applyModelState(status);
      await _reloadVieNeuVoices();
    } catch (_) {
      _modelState = const VieNeuModelState(
        phase: VieNeuModelPhase.error,
        statusText: VieNeuBridge.notReady,
      );
    }
  }

  Future<void> _reloadVieNeuVoices() async {
    final voices = await VieNeuBridge.voices();
    _vieNeuVoices = voices
        .map((v) => VieNeuVoiceItem(
              id: v.name,
              name: v.name,
              region: v.tag,
              description: v.description,
              isCustomCloned: v.isCustom,
            ))
        .toList();
    notifyListeners();
  }

  void _applyModelState(Map<Object?, Object?> m) {
    _modelState = VieNeuModelState(
      phase: VieNeuModelPhase.values.firstWhere(
        (p) => p.name == m['phase'],
        orElse: () => VieNeuModelPhase.notDownloaded,
      ),
      progress: ((m['progress'] as num?) ?? 0).toDouble(),
      statusText: (m['text'] as String?) ?? '',
    );
    notifyListeners();
  }

  void _onVieNeuEvent(Map<Object?, Object?> e) {
    switch (e['type']) {
      case 'model':
        _applyModelState(e['model'] as Map<Object?, Object?>);
        if (_modelState.phase != VieNeuModelPhase.downloading) {
          unawaited(_refreshFullOnDisk());
        }
      case 'clone':
        _cloneDraft =
            _cloneDraft.copyWith(statusMessage: e['text'] as String?);
        notifyListeners();
      case 'info':
        _toast(e['message'] as String);
      case 'previewDone':
        _activePreviewTag = null;
        notifyListeners();
      case 'error':
        if (_activePreviewTag != null) {
          _activePreviewTag = null;
          _toast((e['message'] as String?) ?? 'Lỗi giọng VieNeu');
        }
    }
  }

  /// Nghe thử một giọng VieNeu (hoặc bản nháp giọng nhân bản).
  Future<void> previewVieNeu(String tag,
      {String? voice, bool draft = false}) async {
    if (_activePreviewTag == tag) {
      await stopPreview();
      return;
    }
    await stopPreview();
    await ReaderAudioSession.instance.pause();
    _activePreviewTag = tag;
    notifyListeners();
    try {
      await VieNeuBridge.call<void>('preview', {
        'voice': voice,
        'draft': draft,
        'speed': _settings.speechRate * 2,
      });
    } on PlatformException catch (e) {
      _activePreviewTag = null;
      _toast(e.message ?? 'Không nghe thử được');
    }
  }

  void clearStatusMessage() {
    _statusMessage = null;
    notifyListeners();
  }

  void _toast(String msg) {
    _statusMessage = msg;
    notifyListeners();
  }

  String? get _selectedAmbientPath {
    for (final t in _customAmbientTracks) {
      if (t.id == _settings.selectedCustomAmbientId) return t.filePath;
    }
    return null;
  }

  Future<void> _persist({bool syncAmbient = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStudioSettings, jsonEncode(_settings.toJson()));
    await prefs.setString(
      _keyCustomAmbientTracks,
      jsonEncode(_customAmbientTracks.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(VieNeuBridge.prefVoiceKey, selectedVieNeuVoice);

    // Sync active voice/engine/ambient preferences into AdvancedReaderSettings
    final reader = await AdvancedReaderSettings.load();
    final synced = reader.copyWith(
          ttsEngine: _settings.ttsEngine,
          ttsVoiceProfile: _settings.selectedDeviceVoiceName ?? '',
          ttsSpeechRate: _settings.speechRate,
          ttsPitch: _settings.pitch,
          ttsParagraphPauseMs: _settings.sentencePauseMs,
          // Chỉ ghi đè âm nền khi vừa đổi ở Studio, giữ lựa chọn trong sách.
          ambientSound: !syncAmbient
              ? null
              : _settings.autoPlayAmbient
                  ? _settings.ambientSound
                  : ReaderAmbientSound.none,
          ambientVolume: syncAmbient ? _settings.ambientVolume : null,
          ambientCustomPath: syncAmbient ? _selectedAmbientPath : null,
        );
    await synced.save();
    await ReaderAudioSession.instance.apply(synced);
  }

  /// Trình đọc vừa đổi giọng: Studio nhớ theo để lần lưu sau không ghi đè ngược.
  Future<void> adoptReader(AdvancedReaderSettings reader) async {
    final voice = reader.ttsVoiceProfile;
    _settings = _settings.copyWith(
      ttsEngine: reader.ttsEngine,
      selectedDeviceVoiceName: voice.isEmpty ? null : voice,
      clearDeviceVoice: voice.isEmpty,
      speechRate: reader.ttsSpeechRate,
      pitch: reader.ttsPitch,
      sentencePauseMs: reader.ttsParagraphPauseMs,
    );
    await _saveOwn();
  }

  Future<void> adoptVieNeuVoice(String name) async {
    _settings = _settings.copyWith(selectedVieNeuVoiceId: name);
    await _saveOwn();
  }

  Future<void> _saveOwn() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStudioSettings, jsonEncode(_settings.toJson()));
  }

  Future<void> refreshDeviceVoices() async {
    _deviceVoices = await SystemVoices.load(_tts, refresh: true);
    notifyListeners();
  }

  /// Chọn giọng của máy (null là tự động); giọng nào cũng bắt đầu ở cao độ gốc.
  Future<void> selectDeviceVoice(String? key) => updateSettings(key == null
      ? _settings.copyWith(clearDeviceVoice: true, pitch: 1.0)
      : _settings.copyWith(selectedDeviceVoiceName: key, pitch: 1.0));

  Future<void> updateSettings(StudioSettings next) async {
    final old = _settings;
    var value = next;
    final picked = old.ambientSound != next.ambientSound ||
        old.selectedCustomAmbientId != next.selectedCustomAmbientId;
    // Chọn bản nhạc là bật luôn; bật mà chưa có bản nào thì lấy bản đầu.
    if (picked && next.ambientSound != ReaderAmbientSound.none) {
      value = value.copyWith(autoPlayAmbient: true);
    } else if (value.autoPlayAmbient &&
        value.ambientSound == ReaderAmbientSound.none) {
      value = value.copyWith(ambientSound: ReaderAmbientSound.eveningPiano);
    }
    _settings = value;
    if (old.vieNeuThreads != value.vieNeuThreads) {
      VieNeuBridge.setThreads(value.vieNeuThreads);
    }
    notifyListeners();
    if (_activePreviewTag != null &&
        (old.ttsEngine != value.ttsEngine ||
            old.selectedDeviceVoiceName != value.selectedDeviceVoiceName ||
            old.selectedVieNeuVoiceId != value.selectedVieNeuVoiceId)) {
      await stopPreview();
    }
    await _persist(
      syncAmbient: picked ||
          old.autoPlayAmbient != value.autoPlayAmbient ||
          old.ambientVolume != value.ambientVolume,
    );
  }

  Future<void> resetAdvancedDefaults() async {
    await updateSettings(_settings.copyWith(
      pitch: 1.0,
      speechRate: 0.5,
      sentencePauseMs: 380,
    ));
    _toast('Đã đặt lại thông số giọng về mặc định');
  }

  Future<void> toggleVoicePreview({
    required String tag,
    required String sampleText,
    double? overridePitch,
    double? overrideRate,
    String? deviceVoice,
  }) async {
    if (_activePreviewTag == tag) {
      await stopPreview();
      return;
    }
    await stopPreview();
    await ReaderAudioSession.instance.pause();
    _activePreviewTag = tag;
    notifyListeners();
    try {
      await SystemVoices.apply(
          _tts, deviceVoice ?? _settings.selectedDeviceVoiceName);
      await _tts.setPitch((overridePitch ?? _settings.pitch).clamp(0.65, 1.55));
      await _tts.setSpeechRate(
          (overrideRate ?? _settings.speechRate).clamp(0.25, 1.0));
      await _tts.speak(sampleText);
    } catch (_) {
      _activePreviewTag = null;
      notifyListeners();
    }
  }

  Future<void> stopPreview() async {
    // Không có nghe thử nào đang chạy thì đừng đụng tới giọng: lệnh dừng của
    // VieNeu cũng cắt luôn phần đọc sách đang nghe ở nền.
    if (_activePreviewTag == null) return;
    _activePreviewTag = null;
    try {
      await _tts.stop();
    } catch (_) {}
    try {
      await VieNeuBridge.call<void>('stop');
    } catch (_) {}
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // VIENEU V3 TURBO MODEL PACK & VOICE CLONING
  // ---------------------------------------------------------------------------

  Future<void> downloadVieNeuModels() async {
    try {
      await VieNeuBridge.call<void>('download');
    } on PlatformException catch (e) {
      _toast(e.message ?? VieNeuBridge.notReady);
    }
  }

  Future<void> cancelVieNeuDownload() async {
    await VieNeuBridge.call<void>('cancelDownload');
  }

  Future<void> deleteVieNeuModels() async {
    await VieNeuBridge.call<void>('deleteModels');
    _toast('Đã gỡ gói mô hình VieNeu V3 Turbo');
  }

  Future<void> pickCloneAudioSample() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'wav', 'mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'mp4', 'amr', '3gp'
      ],
    );
    if (res == null || res.files.single.path == null) return;
    final f = res.files.single;
    _cloneDraft = _cloneDraft.copyWith(
      sourceAudioPath: f.path!,
      sourceAudioName: f.name,
      readyToSave: false,
      statusMessage: 'Đã nạp mẫu âm thanh: ${f.name}',
    );
    notifyListeners();
  }

  void updateCloneDraft(VieNeuCloneDraft next) {
    _cloneDraft = next;
    notifyListeners();
  }

  Future<void> createClonedVoiceDraft() async {
    if (_cloneDraft.sourceAudioPath.isEmpty) {
      _toast('Vui lòng chọn tệp âm thanh mẫu (3–8 giây) trước');
      return;
    }
    _cloneDraft = _cloneDraft.copyWith(
      isExtracting: true,
      readyToSave: false,
      statusMessage: 'Đang chuẩn bị nhân bản giọng…',
    );
    notifyListeners();
    try {
      await VieNeuBridge.call<void>('clone', {
        'path': _cloneDraft.sourceAudioPath,
        'name': _cloneDraft.voiceName,
        'denoise': _cloneDraft.denoiseEnabled,
      });
      _cloneDraft = _cloneDraft.copyWith(
        isExtracting: false,
        readyToSave: true,
        statusMessage: 'Đã tạo bản nháp. Nghe thử rồi bấm Lưu giọng.',
      );
    } on PlatformException catch (e) {
      _cloneDraft = _cloneDraft.copyWith(
        isExtracting: false,
        statusMessage: e.message ?? 'Không nhân bản được giọng',
      );
    }
    notifyListeners();
  }

  Future<void> saveClonedVoice() async {
    if (!_cloneDraft.readyToSave) return;
    try {
      final name = await VieNeuBridge.call<String>('saveClone', {
        'name': _cloneDraft.voiceName,
        'description': _cloneDraft.description,
      });
      if (name == null) return;
      await _reloadVieNeuVoices();
      _settings = _settings.copyWith(selectedVieNeuVoiceId: name);
      _cloneDraft = const VieNeuCloneDraft();
      await _persist();
      _toast('Đã lưu giọng nhân bản "$name"');
    } on PlatformException catch (e) {
      _toast(e.message ?? 'Không lưu được giọng');
    }
  }

  Future<void> deleteCustomVieNeuVoice(String id) async {
    await VieNeuBridge.call<void>('deleteVoice', {'name': id});
    await _reloadVieNeuVoices();
    await _persist();
    _toast('Đã xóa giọng nhân bản');
  }

  // ---------------------------------------------------------------------------
  // CUSTOM AMBIENT AUDIO TRACKS
  // ---------------------------------------------------------------------------

  Future<void> importCustomAmbientTrack() async {
    _isImportingAmbient = true;
    notifyListeners();
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'wav', 'm4a', 'ogg', 'aac'],
      );
      if (res == null || res.files.single.path == null) return;
      final picked = res.files.single;
      final docs = await getApplicationDocumentsDirectory();
      final ambDir = Directory('${docs.path}/studio_ambient');
      if (!await ambDir.exists()) await ambDir.create(recursive: true);

      final id = _uuid.v4();
      final ext = picked.extension ?? 'mp3';
      final dst = File('${ambDir.path}/$id.$ext');
      await File(picked.path!).copy(dst.path);

      final cleanTitle = picked.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      final track = CustomAmbientTrack(
        id: id,
        title: cleanTitle,
        filePath: dst.path,
      );
      _customAmbientTracks = [track, ..._customAmbientTracks];
      _settings = _settings.copyWith(
        selectedCustomAmbientId: track.id,
        ambientSound: ReaderAmbientSound.custom,
        autoPlayAmbient: true,
      );
      await _persist(syncAmbient: true);
      _toast('Đã thêm âm thanh nền "$cleanTitle"');
    } catch (e) {
      _toast('Không thể nhập âm thanh nền: $e');
    } finally {
      _isImportingAmbient = false;
      notifyListeners();
    }
  }

  Future<void> togglePreviewCustomAmbient(CustomAmbientTrack track) async {
    if (_previewingAmbientKey == track.id) {
      await stopAmbientPreview();
      return;
    }
    await stopAmbientPreview();
    try {
      await _ambientPreviewPlayer.setVolume(_settings.ambientVolume);
      await _ambientPreviewPlayer.setReleaseMode(ReleaseMode.stop);
      await _ambientPreviewPlayer.play(DeviceFileSource(track.filePath));
      _previewingAmbientKey = track.id;
      _armPreviewTimeout();
      notifyListeners();
    } catch (_) {
      _toast('Không thể phát tệp âm thanh nền này');
    }
  }

  Future<void> togglePreviewBuiltinAmbient(ReaderAmbientSound track) async {
    final key = track.assetKey;
    if (key == null) return;
    if (_previewingAmbientKey == key) {
      await stopAmbientPreview();
      return;
    }
    await stopAmbientPreview();
    try {
      await _ambientPreviewPlayer.setVolume(_settings.ambientVolume);
      await _ambientPreviewPlayer.setReleaseMode(ReleaseMode.stop);
      await _ambientPreviewPlayer
          .play(AssetSource('ambient/ambient_$key.mp3'));
      _previewingAmbientKey = key;
      _armPreviewTimeout();
      notifyListeners();
    } catch (_) {
      _toast('Không phát được âm nền này');
    }
  }

  Timer? _previewTimeout;

  /// Ẩn app thì dừng nghe thử.
  late final AppLifecycleListener _lifecycle =
      AppLifecycleListener(onHide: stopAmbientPreview);

  /// Nghe thử chỉ 15 giây rồi tự tắt.
  void _armPreviewTimeout() {
    _lifecycle;
    _previewTimeout?.cancel();
    _previewTimeout = Timer(const Duration(seconds: 15), stopAmbientPreview);
  }

  Future<void> stopAmbientPreview() async {
    _previewTimeout?.cancel();
    _previewingAmbientKey = null;
    try {
      await _ambientPreviewPlayer.stop();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> deleteCustomAmbientTrack(String id) async {
    final target = _customAmbientTracks.where((t) => t.id == id).toList();
    if (_previewingAmbientKey == id) {
      await stopAmbientPreview();
    }
    _customAmbientTracks =
        _customAmbientTracks.where((t) => t.id != id).toList();
    for (final t in target) {
      try {
        final f = File(t.filePath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    if (_settings.selectedCustomAmbientId == id) {
      _settings = _settings.copyWith(clearCustomAmbient: true);
    }
    await _persist();
    _toast('Đã xóa âm thanh nền tùy chỉnh');
  }

  Map<String, dynamic> exportBackupPayload() => {
        'settings': _settings.toJson(),
      };

  Future<void> importBackupPayload(Map<String, dynamic> payload) async {
    try {
      if (payload['settings'] is Map<String, dynamic>) {
        _settings = StudioSettings.fromJson(
          payload['settings'] as Map<String, dynamic>,
        );
      }
      await _persist();
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _vieNeuSub?.cancel();
    _tts.stop();
    _previewTimeout?.cancel();
    _ambientPreviewPlayer.dispose();
    super.dispose();
  }
}
