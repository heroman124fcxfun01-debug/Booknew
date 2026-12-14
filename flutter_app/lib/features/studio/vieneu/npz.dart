/// Đọc file trọng số `.npz` (nén zip gồm các mảng `.npy`).
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';

class NpyArray {
  NpyArray(this.shape, this.data);
  final List<int> shape;
  final Float32List data;
}

NpyArray parseNpy(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final major = bytes[6];
  final headerStart = major == 1 ? 10 : 12;
  final headerLen = major == 1
      ? view.getUint16(8, Endian.little)
      : view.getUint32(8, Endian.little);
  final header = String.fromCharCodes(
      bytes, headerStart, headerStart + headerLen);
  final descr = RegExp(r"'descr'\s*:\s*'([^']+)'").firstMatch(header)![1]!;
  final shape = RegExp(r"'shape'\s*:\s*\(([^)]*)\)")
      .firstMatch(header)![1]!
      .split(',')
      .map((s) => int.tryParse(s.trim()))
      .whereType<int>()
      .toList();
  final offset = headerStart + headerLen;
  final size = int.parse(descr.substring(descr.length - 1));
  final count = (bytes.length - offset) ~/ size;
  final endian = descr.startsWith('>') ? Endian.big : Endian.little;
  final data = Float32List(count);
  for (var i = 0; i < count; i++) {
    final at = offset + i * size;
    data[i] = switch (size) {
      4 => view.getFloat32(at, endian),
      8 => view.getFloat64(at, endian),
      _ => _half(view.getUint16(at, endian)),
    };
  }
  return NpyArray(shape, data);
}

double _half(int bits) {
  final sign = (bits >> 15) == 0 ? 1.0 : -1.0;
  final exp = (bits >> 10) & 0x1F;
  final mant = bits & 0x3FF;
  if (exp == 0) return sign * mant / 16777216.0;
  if (exp == 31) return mant == 0 ? sign * double.infinity : double.nan;
  return sign * (1024 + mant) * (1 << exp) / 33554432.0;
}

Map<String, NpyArray> parseNpz(Uint8List bytes) {
  final out = <String, NpyArray>{};
  for (final file in ZipDecoder().decodeBytes(bytes).files) {
    if (!file.isFile) continue;
    final name = file.name.split('/').last.replaceAll('.npy', '');
    out[name] = parseNpy(Uint8List.fromList(file.content as List<int>));
  }
  return out;
}
