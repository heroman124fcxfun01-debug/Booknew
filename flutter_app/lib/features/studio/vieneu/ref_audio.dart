/// Xử lý âm thanh mẫu để nhân bản giọng: đọc WAV, đổi tần số lấy mẫu, cân âm
/// lượng và tính đặc trưng fbank 80 mel kiểu Kaldi.
library;

import 'dart:math';
import 'dart:typed_data';

class WavAudio {
  WavAudio(this.samples, this.rate);
  final Float32List samples;
  final int rate;
  double get seconds => samples.length / rate;
}

/// Đọc WAV PCM 8/16/24/32 bit hoặc float, trộn về mono, lấy tối đa [maxSeconds].
WavAudio decodeWav(Uint8List bytes, {double maxSeconds = 8}) {
  final data = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes, at, at + 4);
  if (bytes.length < 44 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Chỉ nhận file ghi âm định dạng WAV');
  }
  var format = 0, channels = 0, rate = 0, bits = 0;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final id = tag(at);
    final size = data.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ' && body + 16 <= bytes.length) {
      format = data.getUint16(body, Endian.little);
      channels = data.getUint16(body + 2, Endian.little);
      rate = data.getUint32(body + 4, Endian.little);
      bits = data.getUint16(body + 14, Endian.little);
      // WAVE_FORMAT_EXTENSIBLE: mã thật nằm trong phần mở rộng.
      if (format == 0xFFFE && size >= 26) {
        format = data.getUint16(body + 24, Endian.little);
      }
    } else if (id == 'data') {
      final step = bits ~/ 8;
      final supported = (format == 1 && const [8, 16, 24, 32].contains(bits)) ||
          (format == 3 && bits == 32);
      if (!supported || channels == 0 || rate == 0) break;
      final available = min(size, bytes.length - body) ~/ (step * channels);
      final frames = min(available, (maxSeconds * rate).toInt());
      final out = Float32List(frames);
      var p = body;
      for (var f = 0; f < frames; f++) {
        var sum = 0.0;
        for (var c = 0; c < channels; c++, p += step) {
          if (format == 3) {
            sum += data.getFloat32(p, Endian.little);
          } else if (bits == 8) {
            sum += (bytes[p] - 128) / 128;
          } else if (bits == 16) {
            sum += data.getInt16(p, Endian.little) / 32768;
          } else if (bits == 24) {
            var v = bytes[p] | (bytes[p + 1] << 8) | (bytes[p + 2] << 16);
            if (v >= 0x800000) v -= 0x1000000;
            sum += v / 8388608;
          } else {
            sum += data.getInt32(p, Endian.little) / 2147483648;
          }
        }
        out[f] = (sum / channels).clamp(-1.0, 1.0);
      }
      return WavAudio(out, rate);
    }
    at = body + size + (size & 1);
  }
  throw const FormatException('File WAV không đọc được');
}

/// Đổi tần số lấy mẫu bằng bộ lọc sinc có cửa sổ.
Float32List resample(Float32List input, int from, int to) {
  if (input.isEmpty || from == to) return Float32List.fromList(input);
  final ratio = to / from;
  final out = Float32List(max(1, (input.length * ratio).toInt()));
  final cutoff = min(1.0, ratio);
  final half = ratio < 1 ? max(12, min(32, (12 / ratio).toInt())) : 12;
  for (var i = 0; i < out.length; i++) {
    final pos = i / ratio;
    final center = pos.floor();
    var sum = 0.0;
    var weights = 0.0;
    final end = min(input.length - 1, center + half);
    for (var j = max(0, center - half); j <= end; j++) {
      final x = pos - j;
      final a = pi * x * cutoff;
      final sinc = a.abs() < 1e-8 ? 1.0 : sin(a) / a;
      final n = x / half;
      final window = n.abs() < 1 ? 0.5 * (1 + cos(pi * n)) : 0.0;
      final w = sinc * window * cutoff;
      sum += input[j] * w;
      weights += w;
    }
    out[i] = weights > 1e-9 ? (sum / weights).clamp(-1.0, 1.0) : 0.0;
  }
  return out;
}

/// Bỏ lệch DC, lọc ù dưới 90 Hz (nếu [denoise]), cắt lặng hai đầu, cân âm lượng.
Float32List prepareReference(Float32List input, int rate,
    {bool denoise = true}) {
  if (input.isEmpty) return input;
  final mean = input.fold(0.0, (a, b) => a + b) / input.length;
  final work = Float32List.fromList([for (final s in input) s - mean]);
  if (denoise) {
    final w0 = 2 * pi * 90 / rate;
    final alpha = sin(w0) / (2 * 0.70710678);
    final a0 = 1 + alpha;
    final b0 = (1 + cos(w0)) / 2 / a0;
    final b1 = -(1 + cos(w0)) / a0;
    final a1 = -2 * cos(w0) / a0;
    final a2 = (1 - alpha) / a0;
    var z1 = 0.0, z2 = 0.0;
    for (var i = 0; i < work.length; i++) {
      final x = work[i];
      final y = b0 * x + z1;
      z1 = b1 * x - a1 * y + z2;
      z2 = b0 * x - a2 * y;
      work[i] = y;
    }
  }
  var peak = 0.0;
  for (final s in work) {
    peak = max(peak, s.abs());
  }
  if (peak < 1e-4) {
    throw const FormatException('File ghi âm gần như im lặng');
  }
  final threshold = max(0.0025, peak * 0.015);
  var first = 0;
  var last = work.length - 1;
  while (first < last && work[first].abs() < threshold) {
    first++;
  }
  while (last > first && work[last].abs() < threshold) {
    last--;
  }
  final cut = work.sublist(max(0, first - rate ~/ 25),
      min(work.length, last + rate ~/ 25 + 1));
  var sum = 0.0;
  var count = 0;
  for (final s in cut) {
    if (s.abs() > 0.005) {
      sum += s * s;
      count++;
    }
  }
  final rms = count > 0 ? sqrt(sum / count) : peak * 0.35;
  final gain = min((0.11 / max(rms, 1e-4)).clamp(0.25, 8.0), 0.92 / peak);
  for (var i = 0; i < cut.length; i++) {
    cut[i] *= gain;
  }
  return cut;
}

void _fft(Float64List re, Float64List im) {
  final n = re.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final r = re[i];
      re[i] = re[j];
      re[j] = r;
      final m = im[i];
      im[i] = im[j];
      im[j] = m;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final half = len >> 1;
    for (var k = 0; k < half; k++) {
      final wr = cos(-2 * pi * k / len);
      final wi = sin(-2 * pi * k / len);
      for (var i = k; i < n; i += len) {
        final vr = re[i + half] * wr - im[i + half] * wi;
        final vi = re[i + half] * wi + im[i + half] * wr;
        re[i + half] = re[i] - vr;
        im[i + half] = im[i] - vi;
        re[i] += vr;
        im[i] += vi;
      }
    }
  }
}

/// fbank 80 mel của âm thanh 16 kHz, đã trừ trung bình; trải phẳng [khung * 80].
(Float32List, int) fbank80(Float32List wav) {
  const length = 400, shift = 160, nfft = 512, mels = 80;
  final input =
      wav.length < length ? (Float32List(length)..setAll(0, wav)) : wav;
  final frames = 1 + (input.length - length) ~/ shift;
  final window = [
    for (var i = 0; i < length; i++)
      pow(0.5 - 0.5 * cos(2 * pi * i / (length - 1)), 0.85).toDouble()
  ];
  double mel(double hz) => 1127 * log(1 + hz / 700);
  final low = mel(20);
  final delta = (mel(8000) - low) / (mels + 1);
  final filters = [
    for (var m = 0; m < mels; m++)
      [
        for (var k = 0; k < nfft ~/ 2; k++)
          max(
              0.0,
              min((mel(k * 16000 / nfft) - (low + m * delta)) / delta,
                  (low + (m + 2) * delta - mel(k * 16000 / nfft)) / delta))
      ]
  ];
  final out = Float32List(frames * mels);
  final sums = Float64List(mels);
  final re = Float64List(nfft), im = Float64List(nfft);
  final frame = Float64List(length);
  for (var t = 0; t < frames; t++) {
    var dc = 0.0;
    for (var i = 0; i < length; i++) {
      frame[i] = input[t * shift + i];
      dc += frame[i];
    }
    dc /= length;
    for (var i = 0; i < length; i++) {
      frame[i] -= dc;
    }
    for (var i = length - 1; i > 0; i--) {
      frame[i] -= 0.97 * frame[i - 1];
    }
    frame[0] *= 0.03;
    re.fillRange(0, nfft, 0);
    im.fillRange(0, nfft, 0);
    for (var i = 0; i < length; i++) {
      re[i] = frame[i] * window[i];
    }
    _fft(re, im);
    for (var m = 0; m < mels; m++) {
      var energy = 0.0;
      for (var k = 0; k < nfft ~/ 2; k++) {
        final w = filters[m][k];
        if (w > 0) energy += (re[k] * re[k] + im[k] * im[k]) * w;
      }
      final value = log(max(energy, 1.1920929e-7));
      out[t * mels + m] = value;
      sums[m] += value;
    }
  }
  for (var t = 0; t < frames; t++) {
    for (var m = 0; m < mels; m++) {
      out[t * mels + m] -= sums[m] / frames;
    }
  }
  return (out, frames);
}
