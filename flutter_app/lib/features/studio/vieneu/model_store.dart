/// Tải các file mô hình từ HuggingFace, có tải tiếp khi đứt mạng.
library;

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _turboBase = 'https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo/'
    'resolve/main';
const _codec = 'https://huggingface.co/OpenMOSS-Team/'
    'MOSS-Audio-Tokenizer-Nano-ONNX/resolve/main';

/// Bản đầy đủ (onnx_update, ~475 MB) hoặc bản nén int8 (onnx_int8, ~165 MB).
Map<String, String> modelFiles(bool int8) {
  final turbo = '$_turboBase/${int8 ? 'onnx_int8' : 'onnx_update'}';
  return {
    'config.json': turbo,
    'tokenizer.json': turbo,
    'vieneu_prefill.onnx': turbo,
    'vieneu_decode_step.onnx': turbo,
    'vieneu_acoustic_cached.onnx': turbo,
    'vieneu_backbone_shared.data': turbo,
    'vieneu_v3_heads.npz': turbo,
    'moss_audio_tokenizer_decode_full.onnx': _codec,
    'moss_audio_tokenizer_decode_shared.data': _codec,
  };
}

const _turboRoot = _turboBase;

/// Chỉ cần khi nhân bản giọng, tải ở lần dùng đầu tiên.
const Map<String, String> kCloneFiles = {
  'speaker_encoder.onnx': _turboRoot,
  'moss_audio_tokenizer_encode.onnx': _codec,
  'moss_audio_tokenizer_encode.data': _codec,
};

class ModelStore {
  http.Client? _client;
  static const _int8Key = 'booknew_vieneu_int8';
  bool? _int8;

  /// Đang dùng bản nén int8 (lưu thư mục riêng, không đè bản đầy đủ).
  /// Chưa chọn lần nào: máy mới dùng int8, máy đã có bản đầy đủ thì giữ nguyên.
  Future<bool> int8() async {
    final cached = _int8;
    if (cached != null) return cached;
    final saved = (await SharedPreferences.getInstance()).getBool(_int8Key);
    return _int8 = saved ?? !await fullOnDisk();
  }

  Future<Directory> _baseDir(String name) async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/$name');
  }

  /// Bản đầy đủ (~475 MB) còn nằm trên máy.
  Future<bool> fullOnDisk() async {
    final dir = await _baseDir('vieneu_turbo_models');
    return File('${dir.path}/vieneu_backbone_shared.data').exists();
  }

  /// Bản nén int8 (~165 MB) còn nằm trên máy.
  Future<bool> int8OnDisk() async {
    final dir = await _baseDir('vieneu_turbo_models_int8');
    return File('${dir.path}/vieneu_backbone_shared.data').exists();
  }

  Future<void> deleteInt8() async {
    final dir = await _baseDir('vieneu_turbo_models_int8');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> deleteFull() async {
    final dir = await _baseDir('vieneu_turbo_models');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> setInt8(bool value) async {
    _int8 = value;
    await (await SharedPreferences.getInstance()).setBool(_int8Key, value);
  }

  Future<Directory> directory() async {
    final base = await getApplicationSupportDirectory();
    final name = await int8() ? 'vieneu_turbo_models_int8' : 'vieneu_turbo_models';
    return Directory('${base.path}/$name').create(recursive: true);
  }

  Future<bool> isReady() async {
    final dir = await directory();
    for (final name in modelFiles(await int8()).keys) {
      if (!await File('${dir.path}/$name').exists()) return false;
    }
    return true;
  }

  bool get isDownloading => _client != null;

  Future<void> download(
      void Function(double progress, String text) onProgress,
      [Map<String, String>? files, Directory? into]) async {
    files ??= modelFiles(await int8());
    final client = _client = http.Client();
    try {
      final dir = into ?? await directory();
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
