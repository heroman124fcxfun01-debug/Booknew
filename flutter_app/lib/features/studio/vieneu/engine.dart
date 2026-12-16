/// Chạy mô hình VieNeu v3 Turbo bằng ONNX Runtime (Android và iOS).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'npz.dart';
import 'sampling.dart';
import 'tokenizer.dart';

class VoiceData {
  VoiceData(this.speakerEmb, this.refCodes, this.refFrames);
  final Float32List speakerEmb;

  /// Mã âm thanh mẫu, trải phẳng [refFrames * 16].
  final List<int> refCodes;
  final int refFrames;
}

class VieNeuEngine {
  VieNeuEngine._();

  static const sampleRate = 48000;

  /// Android: vòng tạo giọng chạy trong `VieNeuNative.kt`, nhanh hơn hẳn việc
  /// gửi từng bước qua lại Dart. Máy khác (hoặc khi lỗi) dùng bản Dart.
  // [KOTLIN-IOS-3] Gọi mã Kotlin trong VieNeuNative.kt.
  static const _channel = MethodChannel('booknew/vieneu');
  bool _native = false;

  /// Dừng câu đang tạo bên Android.
  static Future<void> cancelNative() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancel');
    } catch (_) {}
  }

  late final Map<String, dynamic> _cfg;
  late final VieNeuTokenizer _tok;
  late final Map<String, NpyArray> _heads;
  late final OrtSession _prefill;
  late final OrtSession _decode;
  late final OrtSession _acoustic;
  late final OrtSession _codec;

  int _c(String key, int fallback) => (_cfg[key] as int?) ?? fallback;
  int get _h => _c('hidden_size', 768);
  int get _nVq => _c('n_vq', 16);

  static Future<VieNeuEngine> load(String dir, {int threads = 2}) async {
    final e = VieNeuEngine._();
    e._cfg = jsonDecode(await File('$dir/config.json').readAsString())
        as Map<String, dynamic>;
    e._tok = VieNeuTokenizer.fromJson(
        await File('$dir/tokenizer.json').readAsString());
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<bool>('load', {'dir': dir, 'threads': threads});
        e._native = true;
        return e;
      } catch (_) {}
    }
    e._heads = parseNpz(await File('$dir/vieneu_v3_heads.npz').readAsBytes());
    final ort = OnnxRuntime();
    threads = threads.clamp(2, 3).toInt();
    Future<OrtSession> open(String file) => ort.createSession('$dir/$file',
        options: OrtSessionOptions(
            intraOpNumThreads: threads, interOpNumThreads: 1));
    e._prefill = await open('vieneu_prefill.onnx');
    e._decode = await open('vieneu_decode_step.onnx');
    e._acoustic = await open('vieneu_acoustic_cached.onnx');
    e._codec = await open('moss_audio_tokenizer_decode_full.onnx');
    return e;
  }

  /// Tensor vị trí dùng đi dùng lại, khỏi tạo mới ở mỗi bước.
  final Map<int, OrtValue> _positions = {};

  Future<OrtValue> _position(int p) async => _positions[p] ??=
      await OrtValue.fromList(Int64List.fromList([p]), [1, 1]);

  Future<void> close() async {
    if (_native) {
      await _channel.invokeMethod<void>('close');
      return;
    }
    for (final v in _positions.values) {
      await v.dispose();
    }
    for (final s in [_prefill, _decode, _acoustic, _codec]) {
      await s.close();
    }
  }

  Float32List _anchor(Float32List speaker) {
    final w = _heads['xvec_w']!;
    final b = _heads['xvec_b']!.data;
    final lnW = _heads['xvec_ln_w']!.data;
    final lnB = _heads['xvec_ln_b']!.data;
    final eps = _heads['xvec_ln_eps']?.data.first ?? 1e-5;
    final spk = w.shape[1];
    final v = Float32List(_h);
    var sum = 0.0;
    for (var i = 0; i < _h; i++) {
      var acc = b[i].toDouble();
      for (var j = 0; j < min(spk, speaker.length); j++) {
        acc += speaker[j] * w.data[i * spk + j];
      }
      v[i] = acc;
      sum += v[i];
    }
    final mean = sum / _h;
    var variance = 0.0;
    for (var i = 0; i < _h; i++) {
      variance += (v[i] - mean) * (v[i] - mean);
    }
    final inv = 1 / sqrt(variance / _h + eps);
    for (var i = 0; i < _h; i++) {
      v[i] = (v[i] - mean) * inv * lnW[i] + lnB[i];
    }
    return v;
  }

  /// Cộng các bảng nhúng của một hàng [chữ, 16 mã âm thanh] + đặc trưng giọng.
  void _embedRow(int textId, List<int>? codes, int codeOffset,
      Float32List anchor, Float32List out, int at) {
    final text = _heads['text_emb']!.data;
    final audio = _heads['audio_emb']!;
    final vocab = audio.shape[1];
    final textRow = textId.clamp(0, _heads['text_emb']!.shape[0] - 1);
    for (var i = 0; i < _h; i++) {
      out[at + i] = text[textRow * _h + i] + anchor[i];
    }
    if (codes == null) return;
    final pad = _c('audio_pad_token_id', 1024);
    for (var ch = 0; ch < _nVq; ch++) {
      final code = codes[codeOffset + ch];
      if (code == pad || code < 0 || code >= vocab) continue;
      final base = (ch * vocab + code) * _h;
      for (var i = 0; i < _h; i++) {
        out[at + i] += audio.data[base + i];
      }
    }
  }

  static Future<Float32List> _floats(OrtValue v) async {
    final list = await v.asFlattenedList();
    if (list is Float32List) return list;
    final out = Float32List(list.length);
    for (var i = 0; i < list.length; i++) {
      out[i] = (list[i] as num).toDouble();
    }
    return out;
  }

  /// Lệnh trên kênh chạy theo thứ tự nên không cần chờ việc giải phóng.
  static Future<void> _dispose(Iterable<OrtValue> values) async {
    for (final v in values) {
      v.dispose().ignore();
    }
  }

  static int _maxFrames(String phonemes) {
    var cap = 24 + phonemes.length * 2;
    final words = phonemes.split(' ').length;
    if (words <= 4 && phonemes.length <= 24 * words) {
      cap = min(cap, 13 + 5 * (words - 1));
    }
    return min(cap, 300);
  }

  /// Số đợt phát âm trong sóng âm (dùng để phát hiện đọc thừa tiếng).
  static int _bursts(Float32List wave) {
    const hop = sampleRate ~/ 100;
    final levels = <double>[];
    for (var at = 0; at + hop <= wave.length; at += hop) {
      var sum = 0.0;
      for (var i = at; i < at + hop; i++) {
        sum += wave[i] * wave[i];
      }
      levels.add(sqrt(sum / hop));
    }
    final threshold = levels.fold(0.0, max) * 0.126; // -18 dB
    var count = 0;
    var start = -1;
    var last = -1;
    for (var i = 0; i < levels.length; i++) {
      if (levels[i] <= threshold) continue;
      if (start < 0) {
        start = i;
      } else if (i - last > 6) {
        if (last - start >= 2) count++;
        start = i;
      }
      last = i;
    }
    if (start >= 0 && last - start >= 2) count++;
    return count;
  }

  /// Trả về sóng âm mono 48 kHz; câu 1–3 tiếng bị đọc thừa sẽ được tạo lại.
  Future<Float32List> synthesize(
    String phonemes,
    VoiceData voice, {
    int seed = 42,
    bool Function()? cancelled,
    bool cancellable = true,
  }) async {
    final syllables =
        phonemes.split(' ').where((w) => w.contains(RegExp('[ˈˌ]'))).length;
    var best =
        await _generate(phonemes, voice, seed, cancelled, cancellable);
    if (syllables < 1 || syllables > 3 || best.isEmpty) return best;
    var bursts = _bursts(best);
    for (var i = 1; i <= 1 && bursts > syllables; i++) {
      final next =
          await _generate(
              phonemes, voice, seed + i * 1009, cancelled, cancellable);
      if (next.isEmpty) break;
      final n = _bursts(next);
      if (n < bursts) {
        best = next;
        bursts = n;
      }
    }
    return best;
  }

  Future<Float32List> _generate(
    String phonemes,
    VoiceData voice,
    int seed,
    bool Function()? cancelled,
    bool cancellable,
  ) async {
    bool stop() => cancelled?.call() ?? false;
    final phoneIds = _tok.encode(phonemes);
    if (phoneIds.isEmpty || stop()) return Float32List(0);
    if (_native) {
      final wave = await _channel.invokeMethod<Float32List>('synthesize', {
        'ids': Int32List.fromList(phoneIds),
        'speaker': voice.speakerEmb,
        'codes': Int32List.fromList(voice.refCodes),
        'frames': voice.refFrames,
        'maxFrames': _maxFrames(phonemes),
        'seed': seed,
        'cancellable': cancellable,
      });
      return stop() || wave == null ? Float32List(0) : wave;
    }
    final anchor = _anchor(voice.speakerEmb);
    final textRows = [
      _c('default_style_token_id', 16),
      _c('text_prompt_start_token_id', 3),
      ...phoneIds,
      _c('text_prompt_end_token_id', 4),
    ];
    // Bỏ khung đệm cuối của bộ mã hóa (mã 455).
    var refFrames = voice.refFrames;
    if (refFrames > 1 && voice.refCodes[(refFrames - 1) * _nVq] == 455) {
      refFrames--;
    }
    final promptLen = textRows.length + refFrames;
    final prompt = Float32List(promptLen * _h);
    for (var t = 0; t < textRows.length; t++) {
      _embedRow(textRows[t], null, 0, anchor, prompt, t * _h);
    }
    for (var r = 0; r < refFrames; r++) {
      _embedRow(_c('audio_ref_slot_token_id', 7), voice.refCodes, r * _nVq,
          anchor, prompt, (textRows.length + r) * _h);
    }

    final layers = _c('num_hidden_layers', 12);
    final local = _c('local_num_hidden_layers', 1);
    final heads = _c('local_num_attention_heads', 8);
    final sgs = _c('speech_generation_start_token_id', 5);
    final eosId = _c('speech_generation_end_token_id', 6);
    final textEmb = _heads['text_emb']!;
    final audioEmb = _heads['audio_emb']!;
    final vocab = audioEmb.shape[1];
    final rng = Random(seed);
    final history = List.generate(_nVq, (_) => ListQueue<int>());
    final textLogits = Float32List(textEmb.shape[0]);
    final audioLogits = Float32List(vocab);
    final frames = <int>[];
    final emptyPast = await OrtValue.fromList(
        Float32List(0), [1, heads, 0, _h ~/ heads]);
    Map<String, OrtValue>? backbone;

    Future<int> pick(Float32List vec, int ch) async {
      matVec(vec, audioEmb.data, ch * vocab * _h, vocab, _h, audioLogits);
      final code = sampleLogits(audioLogits,
          rng: rng, seen: history[ch].toSet());
      history[ch].add(code);
      if (history[ch].length > 32) history[ch].removeFirst();
      return code;
    }

    try {
      final input =
          await OrtValue.fromList(prompt, [1, promptLen, _h]);
      backbone = await _prefill.run({'inputs_embeds': input});
      await input.dispose();
      var all = await _floats(backbone[_prefill.outputNames.first]!);
      var hidden = Float32List.fromList(
          Float32List.sublistView(all, (promptLen - 1) * _h, promptLen * _h));
      final frameLimit = _maxFrames(phonemes);

      for (var t = 0; t < frameLimit && !stop(); t++) {
        // Đầu âm thanh: 16 mã RVQ + ô dự đoán kết thúc.
        final two = Float32List(2 * _h)..setAll(0, hidden);
        two.setRange(_h, 2 * _h, textEmb.data, sgs * _h);
        final tok = await OrtValue.fromList(two, [1, 2, _h]);
        final pos = await OrtValue.fromList(Int64List.fromList([0, 1]), [1, 2]);
        var ac = await _acoustic.run({
          'token_emb': tok,
          'position_ids': pos,
          for (var i = 0; i < local; i++) 'past_k_$i': emptyPast,
          for (var i = 0; i < local; i++) 'past_v_$i': emptyPast,
        });
        await _dispose([tok, pos]);
        final names = _acoustic.outputNames;
        final first = await _floats(ac[names[0]]!);
        final slot = Float32List.fromList(Float32List.sublistView(first, 0, _h));
        final codes = List<int>.filled(_nVq, 0);
        codes[0] = await pick(
            Float32List.fromList(Float32List.sublistView(first, _h, 2 * _h)),
            0);
        for (var ch = 1; ch < _nVq; ch++) {
          final base = ((ch - 1) * vocab + codes[ch - 1]) * _h;
          final emb = Float32List.fromList(
              Float32List.sublistView(audioEmb.data, base, base + _h));
          final stepTok = await OrtValue.fromList(emb, [1, 1, _h]);
          final stepPos = await _position(ch + 1);
          final next = await _acoustic.run({
            'token_emb': stepTok,
            'position_ids': stepPos,
            for (var i = 0; i < local; i++) 'past_k_$i': ac[names[1 + i]]!,
            for (var i = 0; i < local; i++)
              'past_v_$i': ac[names[1 + local + i]]!,
          });
          await _dispose([stepTok, ...ac.values]);
          ac = next;
          codes[ch] = await pick(
              Float32List.fromList(Float32List.sublistView(
                  await _floats(ac[names[0]]!), 0, _h)),
              ch);
        }
        await _dispose(ac.values);
        frames.addAll(codes);

        matVec(slot, textEmb.data, 0, textEmb.shape[0], _h, textLogits);
        if (argMax(textLogits) == eosId || t == frameLimit - 1) break;

        // Bước giải mã tiếp theo của mạng chính.
        final row = Float32List(_h);
        _embedRow(sgs, codes, 0, anchor, row, 0);
        final emb = await OrtValue.fromList(row, [1, 1, _h]);
        final at = await OrtValue.fromList(
            Int64List.fromList([promptLen + t]), [1, 1]);
        final outs = _prefill.outputNames;
        final previous = backbone!;
        final prevNames = t == 0 ? outs : _decode.outputNames;
        backbone = await _decode.run({
          'inputs_embeds': emb,
          'position_ids': at,
          for (var i = 0; i < layers; i++)
            'past_k_$i': previous[prevNames[1 + i]]!,
          for (var i = 0; i < layers; i++)
            'past_v_$i': previous[prevNames[1 + layers + i]]!,
        });
        await _dispose([emb, at, ...previous.values]);
        all = await _floats(backbone[_decode.outputNames.first]!);
        hidden = Float32List.fromList(Float32List.sublistView(all, 0, _h));
      }
    } finally {
      if (backbone != null) await _dispose(backbone.values);
      await emptyPast.dispose();
    }
    if (frames.isEmpty || stop()) return Float32List(0);

    // Giải mã mã âm thanh thành sóng 48 kHz.
    final count = frames.length ~/ _nVq;
    final codes = await OrtValue.fromList(
        Int32List.fromList(frames), [1, count, _nVq]);
    final lens =
        await OrtValue.fromList(Int32List.fromList([count]), [1]);
    final out = await _codec
        .run({'audio_codes': codes, 'audio_code_lengths': lens});
    final value = out[_codec.outputNames.first]!;
    final data = await _floats(value);
    final shape = value.shape;
    await _dispose([codes, lens, ...out.values]);
    if (shape.length != 3 || shape[1] <= 1) return data;
    final channels = shape[1];
    final samples = shape[2];
    final mono = Float32List(samples);
    for (var c = 0; c < channels; c++) {
      for (var i = 0; i < samples; i++) {
        mono[i] += data[c * samples + i] / channels;
      }
    }
    return mono;
  }
}

/// Bỏ khoảng lặng dài ở đầu và cuối, chừa lại một ít cho tự nhiên.
Float32List trimSilence(Float32List wave) {
  var peak = 0.0;
  for (final s in wave) {
    peak = max(peak, s.abs());
  }
  final threshold = peak * 0.02;
  var first = 0;
  var last = wave.length - 1;
  while (first < last && wave[first].abs() <= threshold) {
    first++;
  }
  while (last > first && wave[last].abs() <= threshold) {
    last--;
  }
  return Float32List.sublistView(wave, max(0, first - 1920),
      min(wave.length, last + 2880));
}

/// Rút ngắn khoảng lặng dài hơn 180 ms nằm giữa câu xuống còn 80 ms. Chỉ dùng
/// cho đoạn không có dấu câu bên trong, nơi model tự nghỉ giữa các tiếng.
Float32List tightenPauses(Float32List wave) {
  const frame = VieNeuEngine.sampleRate ~/ 100; // 10 ms
  var peak = 0.0;
  for (final s in wave) {
    peak = max(peak, s.abs());
  }
  final threshold = peak * 0.02;
  bool silent(int at) {
    for (var i = at; i < at + frame; i++) {
      if (wave[i].abs() > threshold) return false;
    }
    return true;
  }

  final cuts = <(int, int)>[];
  final frames = wave.length ~/ frame;
  var start = -1;
  for (var f = 0; f < frames; f++) {
    if (silent(f * frame)) {
      if (start < 0) start = f;
    } else {
      // Bỏ qua khoảng lặng ở đầu tệp (start == 0).
      if (start > 0 && f - start > 18) cuts.add(((start + 4) * frame, (f - 4) * frame));
      start = -1;
    }
  }
  if (cuts.isEmpty) return wave;
  final removed = cuts.fold<int>(0, (n, c) => n + c.$2 - c.$1);
  final out = Float32List(wave.length - removed);
  var from = 0;
  var to = 0;
  for (final (a, b) in cuts) {
    out.setRange(to, to + a - from, wave, from);
    to += a - from;
    from = b;
  }
  out.setRange(to, out.length, wave, from);
  return out;
}

/// Đóng gói thành file WAV PCM16, thêm khoảng lặng [pauseMs] ở cuối.
Uint8List encodeWav(Float32List input, {int pauseMs = 0}) {
  const rate = VieNeuEngine.sampleRate;
  final wave = trimSilence(input);
  final samples = wave.length + rate * pauseMs ~/ 1000;
  final bytes = ByteData(44 + samples * 2);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      bytes.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  bytes.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  bytes.setUint32(40, samples * 2, Endian.little);

  var mean = 0.0;
  for (final s in wave) {
    mean += s;
  }
  if (wave.isNotEmpty) mean /= wave.length;
  var peak = 0.0;
  for (final s in wave) {
    peak = max(peak, (s - mean).abs());
  }
  final gain = peak > 0.95 ? 0.95 / peak : 1.0;
  final fade = min(rate ~/ 100, wave.length ~/ 2);
  for (var i = 0; i < wave.length; i++) {
    var s = (wave[i] - mean) * gain;
    if (i < fade) s *= i / fade;
    if (i >= wave.length - fade) s *= (wave.length - 1 - i) / fade;
    bytes.setInt16(
        44 + i * 2, (s * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  return bytes.buffer.asUint8List();
}
