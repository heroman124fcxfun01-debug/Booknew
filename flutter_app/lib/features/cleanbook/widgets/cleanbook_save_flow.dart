import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../services/device_files.dart';
import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';

/// Lưu theo lựa chọn trong hộp "Lưu file EPUB", xong thì về màn hình chính.
/// Trả về false nếu chưa lưu được.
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

  String? target;
  var keptOriginal = false;
  if (mode == CleanbookSaveMode.saveNewFile ||
      mode == CleanbookSaveMode.overwriteOriginal) {
    if (!await _ensureAccess(context)) {
      say('Chưa cấp quyền truy cập tệp nên chưa lưu.');
      return false;
    }
    var original = await DeviceFiles.originalPath(sourcePath);
    if (!context.mounted) return false;
    if (mode == CleanbookSaveMode.saveNewFile) {
      var folder = '/storage/emulated/0/Download/Booknew';
      if (original != null) folder = File(original).parent.path;
      final base = _safeName(newName ?? metadata.title);
      target = '$folder/$base.epub';
      for (var i = 2; await File(target!).exists(); i++) {
        target = '$folder/$base ($i).epub';
      }
    } else {
      original ??= await _pickOriginal(context, sourcePath);
      if (original == null) {
        say('Không xác định được file gốc nên chưa ghi đè. Hãy dùng "Lưu thành file mới".');
        return false;
      }
      if (original.toLowerCase().endsWith('.epub')) {
        target = original;
        final images = await _imageCount(original);
        if (images > 1) {
          if (!context.mounted) return false;
          final ok = await _confirm(context, 'File gốc có $images ảnh',
              'Bản đã sửa chỉ giữ chữ và bìa, ghi đè sẽ mất ảnh trong file gốc.', 'Vẫn ghi đè');
          if (!ok) return false;
        }
      } else {
        // Không ghi nội dung EPUB đè lên PDF/TXT: tạo .epub cùng tên bên cạnh.
        final dot = original.lastIndexOf('.');
        target = '${dot > 0 ? original.substring(0, dot) : original}.epub';
        keptOriginal = true;
      }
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

  var message = 'Đã lưu "${metadata.title}" vào Thư viện';
  if (target != null) {
    try {
      final file = File(target);
      await file.parent.create(recursive: true);
      // Ghi ra tệp tạm rồi mới đổi tên, lỗi giữa chừng không hỏng file gốc.
      final temp = await File(entry.savedFilePath!).copy('$target.tmp');
      await temp.rename(target);
      await DeviceFiles.scan(target);
      message = keptOriginal
          ? 'File gốc không phải EPUB nên được giữ lại, đã lưu: $target'
          : 'Đã lưu: $target';
    } catch (e) {
      say('Không ghi được vào máy: $e');
      return false;
    }
  }
  navigator.popUntil((route) => route.isFirst);
  say(message);
  return true;
}

String _safeName(String name) {
  final clean = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();
  return clean.isEmpty ? 'Sach' : clean;
}

Future<bool> _confirm(BuildContext context, String title, String body, String action) async {
  final ok = await showNeoFloatingDialog<bool>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 14),
          NeoBlockButton(text: action, onTap: () => Navigator.of(ctx).pop(true)),
          const SizedBox(height: 8),
          NeoBlockButton(text: 'Hủy', onTap: () => Navigator.of(ctx).pop(false)),
        ],
      ),
    ),
  );
  return ok == true;
}

Future<bool> _ensureAccess(BuildContext context) async {
  if (await DeviceFiles.hasAccess()) return true;
  if (!context.mounted) return false;
  final ok = await _confirm(
      context,
      'Cần quyền ghi tệp',
      'Để ghi đè file gốc hoặc lưu cạnh nó, hãy bật "Cho phép quản lý tất cả tệp" cho Booknew ở màn tiếp theo, rồi quay lại.',
      'Mở cài đặt');
  return ok && await DeviceFiles.requestAccess();
}

/// Sách nhập từ trước chưa nhớ tệp gốc: cho chọn lại một lần.
Future<String?> _pickOriginal(BuildContext context, String sourcePath) async {
  final go = await _confirm(context, 'Chọn file gốc',
      'App chưa biết file gốc nằm ở đâu. Hãy chọn đúng file cần ghi đè.', 'Chọn file');
  if (!go) return null;
  final res = await FilePicker.platform.pickFiles();
  final file = res?.files.single;
  if (file?.path == null) return null;
  final key = sourcePath.isEmpty ? file!.path! : sourcePath;
  await DeviceFiles.remember(key, uri: file!.identifier, name: file.name, size: file.size);
  final path = await DeviceFiles.originalPath(key);
  if (path == null || !context.mounted) return null;
  final sure = await _confirm(context, 'Ghi đè file này?', path, 'Ghi đè');
  return sure ? path : null;
}

/// Số ảnh trong EPUB (bìa tính là một).
Future<int> _imageCount(String path) async {
  try {
    final zip = ZipDecoder().decodeBytes(await File(path).readAsBytes());
    final image = RegExp(r'\.(jpe?g|png|gif|webp|svg)$', caseSensitive: false);
    return zip.files.where((f) => f.isFile && image.hasMatch(f.name)).length;
  } catch (_) {
    return 0;
  }
}
