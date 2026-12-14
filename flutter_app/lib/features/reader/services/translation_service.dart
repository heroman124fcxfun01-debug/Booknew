import 'dart:convert';
import 'dart:io';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:path_provider/path_provider.dart';

/// Dịch ngay trên máy bằng Google ML Kit (cần mạng ở lần tải gói đầu tiên),
/// lưu bản dịch theo từng sách để lần sau mở ra có ngay.
class BookTranslator {
  /// [source] cố định tiếng gốc; bỏ trống thì tự đoán.
  BookTranslator(this.bookId, {String? source}) : _source = source;

  final String bookId;
  final Map<String, String> _cache = {};
  final Map<String, OnDeviceTranslator> _translators = {};
  Future<void> _queue = Future<void>.value();
  Future<void>? _loading;
  String? _source;
  bool _dirty = false;

  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/translations_$bookId.json');
  }

  Future<void> _load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        _cache.addAll(Map<String, String>.from(
            jsonDecode(await f.readAsString()) as Map));
      }
    } catch (_) {}
  }

  Future<void> save() async {
    if (!_dirty) return;
    _dirty = false;
    try {
      await (await _file()).writeAsString(jsonEncode(_cache));
    } catch (_) {}
  }

  String? cached(String text, String target) => _cache['$target|$text'];

  /// Trả về bản dịch; chạy lần lượt để không tải trùng gói ngôn ngữ.
  Future<String> translate(String text, String target) {
    final result = _queue.then((_) => _translate(text, target));
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<String> _translate(String text, String target) async {
    await (_loading ??= _load());
    final hit = cached(text, target);
    if (hit != null) return hit;
    final source = await _detect(text);
    if (source == target) return text;
    final from = _language(source);
    final to = _language(target);
    if (from == null || to == null) return text;

    var translator = _translators['$source>$target'];
    if (translator == null) {
      final models = OnDeviceTranslatorModelManager();
      for (final code in [from.bcpCode, to.bcpCode]) {
        if (!await models.isModelDownloaded(code) &&
            !await models.downloadModel(code, isWifiRequired: false)) {
          throw StateError('Không tải được gói dịch');
        }
      }
      translator = OnDeviceTranslator(sourceLanguage: from, targetLanguage: to);
      _translators['$source>$target'] = translator;
    }
    final out = await translator.translateText(text);
    _cache['$target|$text'] = out;
    _dirty = true;
    return out;
  }

  Future<String> _detect(String text) async {
    if (_source != null) return _source!;
    final identifier = LanguageIdentifier(confidenceThreshold: 0.35);
    try {
      final code = await identifier.identifyLanguage(text);
      if (code != 'und' && _language(code) != null) {
        // Đoạn ngắn dễ đoán sai nên chỉ ghi nhớ khi đủ dài.
        if (text.length >= 60) _source = code;
        return code;
      }
    } finally {
      await identifier.close();
    }
    return RegExp(r'[ăâđêôơưĂÂĐÊÔƠƯạảấầậắằệếềịọốồộớờợụủứừự]').hasMatch(text)
        ? 'vi'
        : 'en';
  }

  static TranslateLanguage? _language(String code) {
    for (final l in TranslateLanguage.values) {
      if (l.bcpCode == code) return l;
    }
    return null;
  }

  Future<void> close() async {
    await save();
    for (final t in _translators.values) {
      try {
        await t.close();
      } catch (_) {}
    }
    _translators.clear();
  }
}
