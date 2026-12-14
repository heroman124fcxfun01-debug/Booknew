import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';

/// Lưu theo lựa chọn trong hộp "Lưu file EPUB", xong thì về màn hình chính.
/// Trả về false nếu chưa lưu (lỗi hoặc người dùng hủy).
Future<bool> runCleanbookSave(
  BuildContext context, {
  required CleanbookController controller,
  required CleanbookSaveMode mode,
  required List<ManualChapterContent> chapters,
  required CleanbookMetadata metadata,
  required String sourcePath,
  required String sourceType,
  String? newName,
  String? historyId,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

  var message = 'Đã lưu "${metadata.title}" vào Thư viện';
  if (mode == CleanbookSaveMode.saveNewFile) {
    final clean = (newName ?? metadata.title)
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
        .trim();
    final fileName = '${clean.isEmpty ? 'Sach' : clean}.epub';
    try {
      // Hộp "Lưu vào đâu" của hệ thống (Android và iOS), nó tự ghi tệp.
      final saved = await FilePicker.platform.saveFile(
        dialogTitle: 'Chọn nơi lưu',
        fileName: fileName,
        bytes: await controller.buildEpubBytes(chapters, metadata),
      );
      if (saved == null) return false;
      message = 'Đã lưu file "${saved.split('/').last}"';
    } catch (e) {
      say('Không lưu được: $e');
      return false;
    }
  }

  final entry = await controller.saveChaptersOutput(
    chapters: chapters,
    metadata: metadata,
    mode: mode,
    sourceFilePath: sourcePath,
    sourceType: sourceType,
    historyId: historyId,
  );
  if (entry == null) {
    say('Không lưu được.');
    return false;
  }
  navigator.popUntil((route) => route.isFirst);
  say(message);
  return true;
}
