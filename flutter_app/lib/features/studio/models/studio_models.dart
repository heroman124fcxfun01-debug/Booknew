import '../../reader/models/reader_models.dart';

enum StudioVoicePreset {
  ngocHuyen('Ngọc Huyền (Nữ Miền Bắc)', 1.04, 0.50, 'vi-VN'),
  minhQuan('Minh Quân (Nam Trầm Ấm)', 0.86, 0.48, 'vi-VN'),
  thaoVy('Thảo Vy (Nữ Miền Nam)', 1.08, 0.52, 'vi-VN'),
  hoangNam('Hoàng Nam (Kể Chuyện Đêm)', 0.90, 0.45, 'vi-VN'),
  linhChi('Linh Chi (Nữ Miền Trung)', 1.02, 0.50, 'vi-VN'),
  emmaUs('Emma US (English Bilingual)', 1.00, 0.50, 'en-US');

  const StudioVoicePreset(
    this.displayName,
    this.defaultPitch,
    this.defaultRate,
    this.locale,
  );

  final String displayName;
  final double defaultPitch;
  final double defaultRate;
  final String locale;
}

enum VieNeuModelPhase {
  notDownloaded,
  downloading,
  ready,
  error,
}

class VieNeuModelState {
  const VieNeuModelState({
    this.phase = VieNeuModelPhase.notDownloaded,
    this.progress = 0.0,
    this.statusText = 'Chưa tải gói mô hình VieNeu V3 Turbo (~185 MB)',
    this.sizeMb = 185,
  });

  final VieNeuModelPhase phase;
  final double progress;
  final String statusText;
  final int sizeMb;

  VieNeuModelState copyWith({
    VieNeuModelPhase? phase,
    double? progress,
    String? statusText,
  }) =>
      VieNeuModelState(
        phase: phase ?? this.phase,
        progress: progress ?? this.progress,
        statusText: statusText ?? this.statusText,
        sizeMb: sizeMb,
      );
}

class VieNeuVoiceItem {
  const VieNeuVoiceItem({
    required this.id,
    required this.name,
    required this.region,
    required this.description,
    this.isCustomCloned = false,
    this.sampleAudioPath,
    this.pitchHint = 1.0,
  });

  final String id;
  final String name;
  final String region;
  final String description;
  final bool isCustomCloned;
  final String? sampleAudioPath;
  final double pitchHint;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'region': region,
        'description': description,
        'isCustomCloned': isCustomCloned,
        'sampleAudioPath': sampleAudioPath,
        'pitchHint': pitchHint,
      };

  factory VieNeuVoiceItem.fromJson(Map<String, dynamic> j) => VieNeuVoiceItem(
        id: (j['id'] as String?) ?? '',
        name: (j['name'] as String?) ?? 'Giọng AI',
        region: (j['region'] as String?) ?? 'Tùy chỉnh',
        description: (j['description'] as String?) ?? '',
        isCustomCloned: (j['isCustomCloned'] as bool?) ?? false,
        sampleAudioPath: j['sampleAudioPath'] as String?,
        pitchHint: ((j['pitchHint'] as num?) ?? 1.0).toDouble(),
      );
}

class VieNeuCloneDraft {
  const VieNeuCloneDraft({
    this.sourceAudioPath = '',
    this.sourceAudioName = '',
    this.voiceName = '',
    this.description = '',
    this.denoiseEnabled = true,
    this.cloneSteps = 8,
    this.isExtracting = false,
    this.readyToSave = false,
    this.statusMessage = '',
  });

  final String sourceAudioPath;
  final String sourceAudioName;
  final String voiceName;
  final String description;
  final bool denoiseEnabled;
  final int cloneSteps;
  final bool isExtracting;
  final bool readyToSave;
  final String statusMessage;

  VieNeuCloneDraft copyWith({
    String? sourceAudioPath,
    String? sourceAudioName,
    String? voiceName,
    String? description,
    bool? denoiseEnabled,
    int? cloneSteps,
    bool? isExtracting,
    bool? readyToSave,
    String? statusMessage,
  }) =>
      VieNeuCloneDraft(
        sourceAudioPath: sourceAudioPath ?? this.sourceAudioPath,
        sourceAudioName: sourceAudioName ?? this.sourceAudioName,
        voiceName: voiceName ?? this.voiceName,
        description: description ?? this.description,
        denoiseEnabled: denoiseEnabled ?? this.denoiseEnabled,
        cloneSteps: cloneSteps ?? this.cloneSteps,
        isExtracting: isExtracting ?? this.isExtracting,
        readyToSave: readyToSave ?? this.readyToSave,
        statusMessage: statusMessage ?? this.statusMessage,
      );
}

class CustomAmbientTrack {
  const CustomAmbientTrack({
    required this.id,
    required this.title,
    required this.filePath,
  });

  final String id;
  final String title;
  final String filePath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'filePath': filePath,
      };

  factory CustomAmbientTrack.fromJson(Map<String, dynamic> j) =>
      CustomAmbientTrack(
        id: (j['id'] as String?) ?? '',
        title: (j['title'] as String?) ?? 'Âm nền tùy chỉnh',
        filePath: (j['filePath'] as String?) ?? '',
      );
}

class StudioSettings {
  const StudioSettings({
    this.ttsEngine = ReaderTtsEngine.systemTts,
    this.narratorPreset = StudioVoicePreset.ngocHuyen,
    this.selectedDeviceVoiceName,
    this.advancedCustomEnabled = false,
    this.pitch = 1.0,
    this.speechRate = 0.50,
    this.sentencePauseMs = 380,
    this.selectedVieNeuVoiceId = 'vieneu_ngoc_huyen',
    this.vieNeuSteps = 8,
    this.vieNeuCfgScale = 2.0,
    this.vieNeuClarityBoost = true,
    this.ambientSound = ReaderAmbientSound.none,
    this.selectedCustomAmbientId,
    this.ambientVolume = 0.28,
    this.autoPlayAmbient = false,
  });

  final ReaderTtsEngine ttsEngine;
  final StudioVoicePreset narratorPreset;
  final String? selectedDeviceVoiceName;
  final bool advancedCustomEnabled;
  final double pitch;
  final double speechRate;
  final int sentencePauseMs;
  final String selectedVieNeuVoiceId;
  final int vieNeuSteps;
  final double vieNeuCfgScale;
  final bool vieNeuClarityBoost;
  final ReaderAmbientSound ambientSound;
  final String? selectedCustomAmbientId;
  final double ambientVolume;
  final bool autoPlayAmbient;

  StudioSettings copyWith({
    ReaderTtsEngine? ttsEngine,
    StudioVoicePreset? narratorPreset,
    String? selectedDeviceVoiceName,
    bool clearDeviceVoice = false,
    bool? advancedCustomEnabled,
    double? pitch,
    double? speechRate,
    int? sentencePauseMs,
    String? selectedVieNeuVoiceId,
    int? vieNeuSteps,
    double? vieNeuCfgScale,
    bool? vieNeuClarityBoost,
    ReaderAmbientSound? ambientSound,
    String? selectedCustomAmbientId,
    bool clearCustomAmbient = false,
    double? ambientVolume,
    bool? autoPlayAmbient,
  }) =>
      StudioSettings(
        ttsEngine: ttsEngine ?? this.ttsEngine,
        narratorPreset: narratorPreset ?? this.narratorPreset,
        selectedDeviceVoiceName: clearDeviceVoice
            ? null
            : (selectedDeviceVoiceName ?? this.selectedDeviceVoiceName),
        advancedCustomEnabled:
            advancedCustomEnabled ?? this.advancedCustomEnabled,
        pitch: pitch ?? this.pitch,
        speechRate: speechRate ?? this.speechRate,
        sentencePauseMs: sentencePauseMs ?? this.sentencePauseMs,
        selectedVieNeuVoiceId:
            selectedVieNeuVoiceId ?? this.selectedVieNeuVoiceId,
        vieNeuSteps: vieNeuSteps ?? this.vieNeuSteps,
        vieNeuCfgScale: vieNeuCfgScale ?? this.vieNeuCfgScale,
        vieNeuClarityBoost: vieNeuClarityBoost ?? this.vieNeuClarityBoost,
        ambientSound: ambientSound ?? this.ambientSound,
        selectedCustomAmbientId: clearCustomAmbient
            ? null
            : (selectedCustomAmbientId ?? this.selectedCustomAmbientId),
        ambientVolume: ambientVolume ?? this.ambientVolume,
        autoPlayAmbient: autoPlayAmbient ?? this.autoPlayAmbient,
      );

  Map<String, dynamic> toJson() => {
        'ttsEngine': ttsEngine.name,
        'narratorPreset': narratorPreset.name,
        'selectedDeviceVoiceName': selectedDeviceVoiceName,
        'advancedCustomEnabled': advancedCustomEnabled,
        'pitch': pitch,
        'speechRate': speechRate,
        'sentencePauseMs': sentencePauseMs,
        'selectedVieNeuVoiceId': selectedVieNeuVoiceId,
        'vieNeuSteps': vieNeuSteps,
        'vieNeuCfgScale': vieNeuCfgScale,
        'vieNeuClarityBoost': vieNeuClarityBoost,
        'ambientSound': ambientSound.name,
        'selectedCustomAmbientId': selectedCustomAmbientId,
        'ambientVolume': ambientVolume,
        'autoPlayAmbient': autoPlayAmbient,
      };

  static T _enumByName<T extends Enum>(List<T> vals, String? name, T fallback) {
    if (name == null) return fallback;
    for (final v in vals) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  factory StudioSettings.fromJson(Map<String, dynamic> j) => StudioSettings(
        ttsEngine: _enumByName(
          ReaderTtsEngine.values,
          j['ttsEngine'] as String?,
          ReaderTtsEngine.systemTts,
        ),
        narratorPreset: _enumByName(
          StudioVoicePreset.values,
          j['narratorPreset'] as String?,
          StudioVoicePreset.ngocHuyen,
        ),
        selectedDeviceVoiceName: j['selectedDeviceVoiceName'] as String?,
        advancedCustomEnabled: (j['advancedCustomEnabled'] as bool?) ?? false,
        pitch: ((j['pitch'] as num?) ?? 1.0).toDouble(),
        speechRate: ((j['speechRate'] as num?) ?? 0.50).toDouble(),
        sentencePauseMs: (j['sentencePauseMs'] as int?) ?? 380,
        selectedVieNeuVoiceId:
            (j['selectedVieNeuVoiceId'] as String?) ?? 'vieneu_ngoc_huyen',
        vieNeuSteps: (j['vieNeuSteps'] as int?) ?? 8,
        vieNeuCfgScale: ((j['vieNeuCfgScale'] as num?) ?? 2.0).toDouble(),
        vieNeuClarityBoost: (j['vieNeuClarityBoost'] as bool?) ?? true,
        ambientSound: _enumByName(
          ReaderAmbientSound.values,
          j['ambientSound'] as String?,
          ReaderAmbientSound.none,
        ),
        selectedCustomAmbientId: j['selectedCustomAmbientId'] as String?,
        ambientVolume: ((j['ambientVolume'] as num?) ?? 0.28).toDouble(),
        autoPlayAmbient: (j['autoPlayAmbient'] as bool?) ?? false,
      );
}

const List<VieNeuVoiceItem> kBuiltInVieNeuVoices = [
  VieNeuVoiceItem(
    id: 'vieneu_ngoc_huyen',
    name: 'Ngọc Huyền Turbo',
    region: 'Miền Bắc · Nữ',
    description: 'Ấm áp, tự nhiên, phù hợp truyện văn học & tiểu thuyết',
    pitchHint: 1.04,
  ),
  VieNeuVoiceItem(
    id: 'vieneu_minh_quan',
    name: 'Minh Quân Turbo',
    region: 'Miền Bắc · Nam',
    description: 'Trầm ấm, rõ nhịp ngắt nghỉ, hợp kiếm hiệp & lịch sử',
    pitchHint: 0.86,
  ),
  VieNeuVoiceItem(
    id: 'vieneu_thao_vy',
    name: 'Thảo Vy Turbo',
    region: 'Miền Nam · Nữ',
    description: 'Nhẹ nhàng, mượt mà, đọc truyện đêm khuya dễ chịu',
    pitchHint: 1.08,
  ),
  VieNeuVoiceItem(
    id: 'vieneu_quoc_bao',
    name: 'Quốc Bảo Turbo',
    region: 'Miền Nam · Nam',
    description: 'Mạnh mẽ, rõ chữ, khử âm gió anti-lisp 48 kHz',
    pitchHint: 0.90,
  ),
  VieNeuVoiceItem(
    id: 'vieneu_linh_chi',
    name: 'Linh Chi Turbo',
    region: 'Miền Trung · Nữ',
    description: 'Truyền cảm, biểu cảm lời thoại tự nhiên',
    pitchHint: 1.02,
  ),
];
