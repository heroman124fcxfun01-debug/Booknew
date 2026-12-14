/// Phép nhân ma trận và lấy mẫu token (chuyển từ `VieNeuTurboOnnxEngine.kt`).
library;

import 'dart:math';
import 'dart:typed_data';

/// out[r] = tích vô hướng của [vec] với hàng r trong [mat] (bắt đầu ở [offset]).
/// [cols] chia hết cho 4 và [offset] chia hết cho 4 để dùng SIMD.
void matVec(Float32List vec, Float32List mat, int offset, int rows, int cols,
    Float32List out) {
  final v = Float32x4List.view(vec.buffer, vec.offsetInBytes, cols ~/ 4);
  final m = Float32x4List.view(mat.buffer, mat.offsetInBytes);
  var at = offset ~/ 4;
  final step = cols ~/ 4;
  for (var r = 0; r < rows; r++) {
    var acc = Float32x4.zero();
    for (var j = 0; j < step; j++) {
      acc += v[j] * m[at++];
    }
    out[r] = acc.x + acc.y + acc.z + acc.w;
  }
}

int argMax(Float32List values) {
  var best = 0;
  for (var i = 1; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  return best;
}

/// Phạt lặp -> nhiệt độ -> top-k -> softmax -> top-p -> bốc ngẫu nhiên.
int sampleLogits(
  Float32List logits, {
  required Random rng,
  Iterable<int> seen = const [],
  double temperature = 0.65,
  int topK = 20,
  double topP = 0.92,
  double repetitionPenalty = 1.12,
}) {
  for (final i in seen) {
    final v = logits[i];
    logits[i] = v < 0 ? v * repetitionPenalty : v / repetitionPenalty;
  }
  final k = min(topK, logits.length);
  final indices = List<int>.filled(k, 0);
  final values = List<double>.filled(k, double.negativeInfinity);
  for (var i = 0; i < logits.length; i++) {
    final scaled = logits[i] / temperature;
    if (scaled > values[k - 1]) {
      var pos = k - 1;
      while (pos > 0 && scaled > values[pos - 1]) {
        values[pos] = values[pos - 1];
        indices[pos] = indices[pos - 1];
        pos--;
      }
      values[pos] = scaled;
      indices[pos] = i;
    }
  }
  final probs = [for (final v in values) exp(v - values[0])];
  final sum = probs.fold(0.0, (a, b) => a + b);
  var active = 0;
  var cum = 0.0;
  var kept = 0.0;
  for (var i = 0; i < k; i++) {
    final p = probs[i] / sum;
    if (cum >= topP && i > 0) break;
    cum += p;
    kept += probs[i];
    active = i + 1;
  }
  final u = rng.nextDouble() * kept;
  var acc = 0.0;
  for (var i = 0; i < active; i++) {
    acc += probs[i];
    if (u <= acc) return indices[i];
  }
  return indices[active - 1];
}
