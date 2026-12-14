/// Nhân bản giọng từ một đoạn ghi âm và lưu các giọng đã tạo.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'ref_audio.dart';

/// Trả về dữ liệu giọng cùng khuôn với giọng có sẵn (`speaker_emb`, `codes`).
Future<Map<String, dynamic>> cloneVoice(
    String modelDir, String path, bool denoise) async {
  final audio = decodeWav(await File(path).readAsBytes());
  if (audio.seconds < 1) {
    throw const FormatException('Đoạn ghi âm quá ngắn, hãy dùng 3–8 giây');
  }
  final clean =
      prepareReference(audio.samples, audio.rate, denoise: denoise);
  return {
    'speaker_emb': await _speaker(modelDir, resample(clean, audio.rate, 16000)),
    'codes': await _codes(modelDir, resample(clean, audio.rate, 48000)),
  };
}

Future<List<double>> _speaker(String dir, Float32List wav) async {
  final session =
      await OnnxRuntime().createSession('$dir/speaker_encoder.onnx');
  try {
    final name = session.inputNames.first;
    // iOS không cung cấp kích thước đầu vào: mặc định [1, khung, 80].
    final info = await session.getInputInfo();
    final shape = (info.first['shape'] as List<dynamic>?) ?? const [];
    final (features, frames) = fbank80(wav);
    OrtValue input;
    if (shape.length == 2) {
      input = await OrtValue.fromList(wav, [1, wav.length]);
    } else if (shape.length == 3 && shape[1] == 80 && shape[2] != 80) {
      final turned = Float32List(features.length);
      for (var t = 0; t < frames; t++) {
        for (var m = 0; m < 80; m++) {
          turned[m * frames + t] = features[t * 80 + m];
        }
      }
      input = await OrtValue.fromList(turned, [1, 80, frames]);
    } else {
      input = await OrtValue.fromList(features, [1, frames, 80]);
    }
    final out = await session.run({name: input});
    final values = await out[session.outputNames.first]!.asFlattenedList();
    await input.dispose();
    for (final v in out.values) {
      await v.dispose();
    }
    return [for (final v in values.take(192)) (v as num).toDouble()];
  } finally {
    await session.close();
  }
}

Future<List<int>> _codes(String dir, Float32List wav) async {
  const perFrame = 3840;
  final frames = (wav.length + perFrame - 1) ~/ perFrame;
  final samples = frames * perFrame;
  final stereo = Float32List(samples * 2)
    ..setAll(0, wav)
    ..setAll(samples, wav);
  final session = await OnnxRuntime()
      .createSession('$dir/moss_audio_tokenizer_encode.onnx');
  try {
    final input = await OrtValue.fromList(stereo, [1, 2, samples]);
    final length =
        await OrtValue.fromList(Int32List.fromList([samples]), [1]);
    final out =
        await session.run({'waveform': input, 'input_lengths': length});
    final value = out[session.outputNames.first]!;
    final shape = value.shape;
    final data = await value.asFlattenedList();
    final nvq = shape.length >= 3 ? shape[2] : 16;
    var keep = shape.length >= 3 && shape[1] < frames ? shape[1] : frames;
    // Bỏ khung đệm cuối của bộ mã hóa (mã 455).
    if (keep > 1 && (data[(keep - 1) * nvq] as num).toInt() == 455) keep--;
    await input.dispose();
    await length.dispose();
    for (final v in out.values) {
      await v.dispose();
    }
    return [for (final v in data.take(keep * nvq)) (v as num).toInt()];
  } finally {
    await session.close();
  }
}

/// Giọng tự tạo, lưu trong một file JSON.
class CustomVoices {
  CustomVoices(this.file);
  final File file;

  Future<Map<String, dynamic>> load() async => await file.exists()
      ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
      : <String, dynamic>{};

  Future<void> save(Map<String, dynamic> voices) =>
      file.writeAsString(jsonEncode(voices), flush: true);
}
