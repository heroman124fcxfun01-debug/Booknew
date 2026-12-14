import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nhớ tệp gốc trên máy của những tệp đã chọn (bộ chọn tệp chỉ trả về bản sao)
/// để "Lưu ghi đè" và "Lưu thành file mới" ghi được đúng chỗ.
class DeviceFiles {
  DeviceFiles._();

  static const _channel = MethodChannel('booknew/files');
  static const _key = 'booknew_origins_v1';

  static Future<Map<String, dynamic>> _all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _put(String localPath, Object record) async {
    try {
      final all = await _all();
      all[localPath] = record;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(all));
    } catch (_) {}
  }

  static Future<void> remember(String localPath,
          {String? uri, required String name, required int size}) =>
      _put(localPath, {'uri': uri, 'name': name, 'size': size});

  /// Bản sao [to] của [from] thì vẫn chung một tệp gốc.
  static Future<void> alias(String from, String to) async {
    final record = (await _all())[from];
    if (record != null) await _put(to, record as Object);
  }

  /// Đường dẫn thật của tệp gốc; null nếu không tìm được. Cần quyền trước.
  static Future<String?> originalPath(String localPath) async {
    final record = (await _all())[localPath];
    if (record is! Map) return null;
    final known = record['path'] as String?;
    if (known != null && await File(known).exists()) return known;
    try {
      final path = await _channel.invokeMethod<String>('path', {
        'uri': record['uri'],
        'name': record['name'],
        'size': record['size'],
      });
      // Sau khi ghi đè, kích thước đổi nên phải nhớ luôn đường dẫn.
      if (path != null) await _put(localPath, {...record, 'path': path});
      return path;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestAccess() async {
    try {
      return await _channel.invokeMethod<bool>('requestAccess') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> scan(String path) async {
    try {
      await _channel.invokeMethod<void>('scan', {'path': path});
    } catch (_) {}
  }
}
