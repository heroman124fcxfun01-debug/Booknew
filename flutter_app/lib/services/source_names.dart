import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Nhớ tên tệp gốc của sách (bản trong Thư viện bị đổi tên thành `source.epub`)
/// để gợi ý tên khi lưu ra máy.
class SourceNames {
  SourceNames._();

  static const _key = 'booknew_source_names_v1';

  static Future<Map<String, dynamic>> _all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> remember(String localPath, String name) async {
    try {
      final all = await _all();
      all[localPath] = name;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(all));
    } catch (_) {}
  }

  /// Bản sao [to] của [from] thì vẫn mang tên tệp gốc đó.
  static Future<void> alias(String from, String to) async {
    final name = (await _all())[from];
    if (name is String) await remember(to, name);
  }

  /// Tên gợi ý khi lưu: "@" + tên tệp cũ (không đuôi), không rõ thì lấy tên sách.
  static Future<String> suggested(String sourcePath, String title) async {
    var name = (await _all())[sourcePath] as String?;
    if (name == null && sourcePath.isNotEmpty) {
      final base = sourcePath.split('/').last;
      if (!base.startsWith('source.')) name = base;
    }
    name ??= title;
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (const {'epub', 'pdf', 'txt', 'mobi', 'azw3', 'fb2'}.contains(ext)) {
      name = name.substring(0, dot);
    }
    return name.startsWith('@') ? name : '@$name';
  }
}
