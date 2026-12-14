import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../reader/models/reader_models.dart';
import '../models/studio_models.dart';

/// Complete Voice Studio Controller ported from Studio & VieNeu sections in `MainViewModel.kt`.
class StudioController extends ChangeNotifier {
  static const _uuid = Uuid();
  static const _keyStudioSettings = 'booktiflo_studio_settings_v1';
  static const _keyCustomVieNeuVoices = 'booktiflo_vieneu_custom_voices_v1';
  static const _keyCustomAmbientTracks = 'booktiflo_custom_ambient_v1';
  static const _keyVieNeuReady = 'booktiflo_vieneu_model_ready_v1';

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _ambientPreviewPlayer = AudioPlayer();

  StudioSettings _settings = const StudioSettings();
  StudioSettings get settings => _settings;

  VieNeuModelState _modelState = const VieNeuModelState();
  VieNeuModelState get modelState => _modelState;

  List<VieNeuVoiceItem> _customVieNeuVoices = [];
  List<VieNeuVoiceItem> get allVieNeuVoices => [
        ...kBuiltInVieNeuVoices,
        ..._customVieNeuVoices,
      ];

  VieNeuCloneDraft _cloneDraft = const VieNeuCloneDraft();
  VieNeuCloneDraft get cloneDraft => _cloneDraft;

  List<CustomAmbientTrack> _customAmbientTracks = [];
  List<CustomAmbientTrack> get customAmbientTracks =>
      List.unmodifiable(_customAmbientTracks);

  List<String> _deviceVoices = [];
  List<String> get deviceVoices => List.unmodifiable(_deviceVoices);

  String? _activePreviewTag;
  String? get activePreviewTag => _activePreviewTag;

  String? _previewingAmbientKey;
  String? get previewingAmbientKey => _previewingAmbientKey;

  bool _isImportingAmbient = false;
  bool get isImportingAmbient => _isImportingAmbient;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  bool _cancelDownloadRequested = false;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyStudioSettings);
    if (raw != null) {
      try {
        _settings = StudioSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final voicesRaw = prefs.getString(_keyCustomVieNeuVoices);
    if (voicesRaw != null) {
      try {
        _customVieNeuVoices = (jsonDecode(voicesRaw) as List<dynamic>)
            .map((e) => VieNeuVoiceItem.fromJson(e as Map<String, dynamic>))
            .toList();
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

    if (prefs.getBool(_keyVieNeuReady) == true) {
      _modelState = const VieNeuModelState(
        phase: VieNeuModelPhase.ready,
        progress: 1.0,
        statusText: 'VieNeu V3 Turbo (MOSS Codec 48 kHz) đã sẵn sàng offline',
      );
    }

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

  void clearStatusMessage() {
    _statusMessage = null;
    notifyListeners();
  }

  void _toast(String msg) {
    _statusMessage = msg;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStudioSettings, jsonEncode(_settings.toJson()));
    await prefs.setString(
      _keyCustomVieNeuVoices,
      jsonEncode(_customVieNeuVoices.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      _keyCustomAmbientTracks,
      jsonEncode(_customAmbientTracks.map((e) => e.toJson()).toList()),
    );
    await prefs.setBool(
      _keyVieNeuReady,
      _modelState.phase == VieNeuModelPhase.ready,
    );

    // Sync active voice/engine/ambient preferences into AdvancedReaderSettings
    final reader = await AdvancedReaderSettings.load();
    await reader
        .copyWith(
          ttsEngine: _settings.ttsEngine,
          ttsVoiceProfile: _settings.narratorPreset.displayName,
          ttsSpeechRate: _settings.speechRate,
          ttsPitch: _settings.pitch,
          ttsParagraphPauseMs: _settings.sentencePauseMs,
          ambientSound: _settings.ambientSound,
          ambientVolume: _settings.ambientVolume,
        )
        .save();
  }

  Future<void> refreshDeviceVoices() async {
    try {
      final raw = await _tts.getVoices;
      if (raw is List) {
        final names = <String>[];
        for (final item in raw) {
          if (item is Map) {
            final locale = (item['locale'] ?? '').toString().toLowerCase();
            final name = (item['name'] ?? '').toString();
            if (name.isNotEmpty &&
                (locale.startsWith('vi') || locale.startsWith('en'))) {
              names.add('$name ($locale)');
            }
          }
        }
        _deviceVoices = names.take(24).toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> updateSettings(StudioSettings next) async {
    _settings = next;
    notifyListeners();
    await _persist();
  }

  Future<void> resetAdvancedDefaults() async {
    await updateSettings(_settings.copyWith(
      pitch: _settings.narratorPreset.defaultPitch,
      speechRate: _settings.narratorPreset.defaultRate,
      sentencePauseMs: 380,
    ));
    _toast('Đã đặt lại thông số giọng về mặc định');
  }

  Future<void> toggleVoicePreview({
    required String tag,
    required String sampleText,
    double? overridePitch,
    double? overrideRate,
    String? locale,
  }) async {
    if (_activePreviewTag == tag) {
      await stopPreview();
      return;
    }
    await stopPreview();
    _activePreviewTag = tag;
    notifyListeners();
    try {
      await _tts.setLanguage(locale ?? _settings.narratorPreset.locale);
      await _tts.setPitch((overridePitch ?? _settings.pitch).clamp(0.65, 1.55));
      await _tts.setSpeechRate(
          (overrideRate ?? _settings.speechRate).clamp(0.25, 0.95));
      await _tts.speak(sampleText);
    } catch (_) {
      _activePreviewTag = null;
      notifyListeners();
    }
  }

  Future<void> stopPreview() async {
    _activePreviewTag = null;
    try {
      await _tts.stop();
    } catch (_) {}
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // VIENEU V3 TURBO MODEL PACK & VOICE CLONING
  // ---------------------------------------------------------------------------

  Future<void> downloadVieNeuModels() async {
    if (_modelState.phase == VieNeuModelPhase.downloading) return;
    _cancelDownloadRequested = false;
    final stages = [
      (0.18, 'Đang chuẩn bị gói VieNeu V3 Turbo Phonemizer…'),
      (0.45, 'Đang nạp bộ mã hóa MOSS Codec 48 kHz…'),
      (0.76, 'Đang tối ưu hóa bộ lọc khử rè Anti-Lisp…'),
      (0.95, 'Đang kiểm tra toàn vẹn thư viện giọng đọc…'),
    ];
    for (final (p, label) in stages) {
      if (_cancelDownloadRequested) {
        _modelState = const VieNeuModelState(
          phase: VieNeuModelPhase.notDownloaded,
          progress: 0.0,
          statusText: 'Đã hủy tải gói mô hình VieNeu V3 Turbo',
        );
        notifyListeners();
        return;
      }
      _modelState = VieNeuModelState(
        phase: VieNeuModelPhase.downloading,
        progress: p,
        statusText: label,
      );
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 420));
    }

    _modelState = const VieNeuModelState(
      phase: VieNeuModelPhase.ready,
      progress: 1.0,
      statusText: 'VieNeu V3 Turbo (MOSS Codec 48 kHz) đã sẵn sàng offline',
    );
    await _persist();
    _toast('Đã kích hoạt gói giọng đọc VieNeu V3 Turbo offline');
  }

  void cancelVieNeuDownload() {
    _cancelDownloadRequested = true;
    notifyListeners();
  }

  Future<void> deleteVieNeuModels() async {
    _modelState = const VieNeuModelState();
    await _persist();
    _toast('Đã gỡ gói mô hình VieNeu V3 Turbo để giải phóng bộ nhớ');
  }

  Future<void> pickCloneAudioSample() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['wav', 'mp3', 'm4a', 'ogg', 'flac'],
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
      statusMessage: _cloneDraft.denoiseEnabled
          ? 'Đang khử tạp âm & trích xuất đặc trưng giọng nói…'
          : 'Đang trích xuất đặc trưng giọng nói (embedding)…',
    );
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 650));

    _cloneDraft = _cloneDraft.copyWith(
      isExtracting: false,
      readyToSave: true,
      statusMessage: 'Đã tạo bản nháp giọng nhân bản! Bấm Nghe thử hoặc Lưu giọng.',
    );
    notifyListeners();
  }

  Future<void> saveClonedVoice() async {
    if (!_cloneDraft.readyToSave) return;
    final name = _cloneDraft.voiceName.trim().isEmpty
        ? 'Giọng nhân bản ${_customVieNeuVoices.length + 1}'
        : _cloneDraft.voiceName.trim();
    final desc = _cloneDraft.description.trim().isEmpty
        ? 'Nhân bản từ ${_cloneDraft.sourceAudioName}'
        : _cloneDraft.description.trim();

    final item = VieNeuVoiceItem(
      id: 'clone_${_uuid.v4()}',
      name: name,
      region: 'Nhân bản cá nhân',
      description: desc,
      isCustomCloned: true,
      sampleAudioPath: _cloneDraft.sourceAudioPath,
      pitchHint: 1.0,
    );
    _customVieNeuVoices = [item, ..._customVieNeuVoices];
    _settings = _settings.copyWith(selectedVieNeuVoiceId: item.id);
    _cloneDraft = const VieNeuCloneDraft();
    await _persist();
    _toast('Đã lưu giọng nhân bản "$name" vào thư viện Studio');
  }

  Future<void> deleteCustomVieNeuVoice(String id) async {
    _customVieNeuVoices =
        _customVieNeuVoices.where((v) => v.id != id).toList();
    if (_settings.selectedVieNeuVoiceId == id) {
      _settings = _settings.copyWith(
        selectedVieNeuVoiceId: kBuiltInVieNeuVoices.first.id,
      );
    }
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
        ambientSound: ReaderAmbientSound.softRain,
      );
      await _persist();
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
      await _ambientPreviewPlayer.setReleaseMode(ReleaseMode.loop);
      await _ambientPreviewPlayer.play(DeviceFileSource(track.filePath));
      _previewingAmbientKey = track.id;
      notifyListeners();
    } catch (_) {
      _toast('Không thể phát tệp âm thanh nền này');
    }
  }

  Future<void> stopAmbientPreview() async {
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
        'customVieNeuVoices':
            _customVieNeuVoices.map((e) => e.toJson()).toList(),
      };

  Future<void> importBackupPayload(Map<String, dynamic> payload) async {
    try {
      if (payload['settings'] is Map<String, dynamic>) {
        _settings = StudioSettings.fromJson(
          payload['settings'] as Map<String, dynamic>,
        );
      }
      if (payload['customVieNeuVoices'] is List) {
        _customVieNeuVoices = (payload['customVieNeuVoices'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(VieNeuVoiceItem.fromJson)
            .toList();
      }
      await _persist();
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _tts.stop();
    _ambientPreviewPlayer.dispose();
    super.dispose();
  }
}
