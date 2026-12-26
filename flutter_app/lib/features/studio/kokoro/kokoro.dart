/// Giọng Kokoro tiếng Anh (Apache-2.0): tải gói và chạy bằng ONNX Runtime.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

import '../vieneu/model_store.dart';

const _base =
    'https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main';
const _model = 'model_quantized.onnx';

/// Tên giọng bắt đầu bằng tiền tố này là giọng Kokoro tiếng Anh.
const kEnglishPrefix = 'en:';
const kDefaultEnglishVoice = 'en:af_heart';
const kEnglishVoiceKey = 'booknew_english_voice';

/// Giọng Anh - Mỹ: af_ = nữ, am_ = nam.
const kEnglishVoices = <String>[
  'en:af_heart', 'en:af_bella', 'en:af_nicole', 'en:af_sarah', 'en:af_nova',
  'en:af_sky', 'en:af_alloy', 'en:af_aoede', 'en:af_jessica', 'en:af_kore',
  'en:af_river', 'en:am_michael', 'en:am_adam', 'en:am_eric', 'en:am_liam',
  'en:am_onyx', 'en:am_fenrir', 'en:am_echo', 'en:am_puck', 'en:am_santa',
];

bool isEnglishVoice(String? name) => name?.startsWith(kEnglishPrefix) ?? false;

/// "en:af_heart" -> "Heart".
String englishVoiceName(String id) {
  final name = id.split('_').last;
  return name.isEmpty ? id : '${name[0].toUpperCase()}${name.substring(1)}';
}

bool englishVoiceIsFemale(String id) => id.startsWith('${kEnglishPrefix}af_');

class KokoroStore {
  final ModelStore _loader = ModelStore();

  Future<Directory> directory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/kokoro_en').create(recursive: true);
  }

  Map<String, String> get _files => {
        _model: '$_base/onnx',
        for (final v in kEnglishVoices)
          '${v.substring(kEnglishPrefix.length)}.bin': '$_base/voices',
      };

  Future<bool> isReady() async {
    final dir = await directory();
    for (final name in _files.keys) {
      if (!await File('${dir.path}/$name').exists()) return false;
    }
    return true;
  }

  bool get isDownloading => _loader.isDownloading;

  Future<void> download(
          void Function(double progress, String text) onProgress) async =>
      _loader.download(onProgress, _files, await directory());

  void cancel() => _loader.cancel();

  Future<void> delete() async {
    cancel();
    final dir = await directory();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

class KokoroEngine {
  KokoroEngine._(this._dir, this._session);

  final String _dir;
  final OrtSession _session;
  final Map<String, Float32List> _voices = {};

  static Future<KokoroEngine> load(String dir, {int threads = 2}) async {
    final session = await OnnxRuntime().createSession('$dir/$_model',
        options: OrtSessionOptions(
            intraOpNumThreads: threads, interOpNumThreads: 1));
    return KokoroEngine._(dir, session);
  }

  /// Tạo sóng 48 kHz (mô hình ra 24 kHz, nhân đôi cho khớp luồng phát).
  Future<Float32List> synthesize(List<int> tokens, String voice) async {
    final id = voice.substring(kEnglishPrefix.length);
    final style = _voices[id] ??= (await File('$_dir/$id.bin').readAsBytes())
        .buffer
        .asFloat32List();
    // Mỗi độ dài câu có một vector giọng riêng (510 hàng x 256).
    final row = tokens.length.clamp(0, style.length ~/ 256 - 1);
    final inputs = <String, OrtValue>{
      'input_ids': await OrtValue.fromList(
          Int64List.fromList([0, ...tokens, 0]), [1, tokens.length + 2]),
      'style': await OrtValue.fromList(
          Float32List.fromList(
              Float32List.sublistView(style, row * 256, (row + 1) * 256)),
          [1, 256]),
      'speed': await OrtValue.fromList(Float32List.fromList([1]), [1]),
    };
    final outputs = await _session.run(inputs);
    final list =
        await outputs[_session.outputNames.first]!.asFlattenedList();
    for (final v in [...inputs.values, ...outputs.values]) {
      await v.dispose();
    }
    final wave = Float32List(list.length * 2);
    for (var i = 0; i < list.length; i++) {
      final a = (list[i] as num).toDouble();
      final b = i + 1 < list.length ? (list[i + 1] as num).toDouble() : a;
      wave[2 * i] = a;
      wave[2 * i + 1] = (a + b) / 2;
    }
    return wave;
  }

  Future<void> close() => _session.close();
}
