/// Tải các file mô hình từ HuggingFace, có tải tiếp khi đứt mạng.
library;

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const _turbo = 'https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo/'
    'resolve/main/onnx_update';
const _codec = 'https://huggingface.co/OpenMOSS-Team/'
    'MOSS-Audio-Tokenizer-Nano-ONNX/resolve/main';

const Map<String, String> kModelFiles = {
  'config.json': _turbo,
  'tokenizer.json': _turbo,
  'vieneu_prefill.onnx': _turbo,
  'vieneu_decode_step.onnx': _turbo,
  'vieneu_acoustic_cached.onnx': _turbo,
  'vieneu_backbone_shared.data': _turbo,
  'vieneu_v3_heads.npz': _turbo,
  'moss_audio_tokenizer_decode_full.onnx': _codec,
  'moss_audio_tokenizer_decode_shared.data': _codec,
};

const _turboRoot = 'https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo/'
    'resolve/main';

/// Chỉ cần khi nhân bản giọng, tải ở lần dùng đầu tiên.
const Map<String, String> kCloneFiles = {
  'speaker_encoder.onnx': _turboRoot,
  'moss_audio_tokenizer_encode.onnx': _codec,
  'moss_audio_tokenizer_encode.data': _codec,
};

class ModelStore {
  http.Client? _client;

  Future<Directory> directory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/vieneu_turbo_models')
        .create(recursive: true);
  }

  Future<bool> isReady() async {
    final dir = await directory();
    for (final name in kModelFiles.keys) {
      if (!await File('${dir.path}/$name').exists()) return false;
    }
    return true;
  }

  bool get isDownloading => _client != null;

  Future<void> download(
      void Function(double progress, String text) onProgress,
      [Map<String, String> files = kModelFiles]) async {
    final client = _client = http.Client();
    try {
      final dir = await directory();
      var index = 0;
      for (final entry in files.entries) {
        index++;
        final target = File('${dir.path}/${entry.key}');
        if (await target.exists()) continue;
        final part = File('${target.path}.part');
        var have = await part.exists() ? await part.length() : 0;
        final request = http.Request(
            'GET', Uri.parse('${entry.value}/${entry.key}'));
        if (have > 0) request.headers['Range'] = 'bytes=$have-';
        final response = await client.send(request);
        if (response.statusCode != 200 && response.statusCode != 206) {
          throw HttpException(
              'Máy chủ trả mã ${response.statusCode} khi tải ${entry.key}');
        }
        if (response.statusCode == 200) have = 0;
        final total = have + (response.contentLength ?? 0);
        final sink = part.openWrite(
            mode: have > 0 ? FileMode.append : FileMode.write);
        var shown = DateTime.now();
        try {
          await for (final chunk in response.stream) {
            sink.add(chunk);
            have += chunk.length;
            if (DateTime.now().difference(shown).inMilliseconds > 300) {
              shown = DateTime.now();
              final fraction = total > 0 ? have / total : 0.0;
              onProgress(
                  (index - 1 + fraction) / files.length,
                  'Đang tải $index/${files.length}: ${entry.key} '
                  '(${(have / 1048576).toStringAsFixed(1)} MB)');
            }
          }
        } finally {
          await sink.close();
        }
        if (response.contentLength != null && have < total) {
          throw HttpException('Tải dở ${entry.key}, bấm tải để tải tiếp');
        }
        await part.rename(target.path);
      }
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  void cancel() {
    _client?.close();
    _client = null;
  }

  Future<void> delete() async {
    cancel();
    final dir = await directory();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
