import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../models/library_models.dart';
import '../../wde/data/archive_org.dart' show kCommunityTag;
import '../../wde/widgets/community_library_view.dart'
    show showCommunityUploadDialog;

/// Bảng "Chia sẻ sách" 2 mục như bản cũ (`ShareOptionsDialog.kt`).
Future<void> showShareOptions(BuildContext context, LibraryBook book,
    Future<void> Function(LibraryBook) sendToFriend,
    {Future<void> Function(LibraryBook)? saveToDevice}) async {
  var save = false;
  var upload = false;
  final send = await showNeoFloatingDialog<bool>(
    context: context,
    builder: (ctx) {
      final muted = Theme.of(ctx).colorScheme.onSurfaceVariant;
      Widget option(String title, String note, IconData icon, VoidCallback onTap) =>
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: neoRaised(ctx, radius: 16),
                child: Row(
                  children: [
                    Icon(icon, size: 19),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800)),
                          Text(note, style: TextStyle(fontSize: 11, color: muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
      return Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chia sẻ sách',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: muted)),
            if (saveToDevice != null)
              option('Lưu EPUB về máy', 'Chọn thư mục trên điện thoại để lưu file',
                  Icons.download_rounded, () {
                save = true;
                Navigator.pop(ctx, false);
              }),
            option('Gửi cho bạn bè', 'Zalo, Bluetooth, tin nhắn, email…',
                Icons.send_rounded, () => Navigator.pop(ctx, true)),
            option('Gửi lên thư viện cộng đồng', 'Đăng lên archive.org, tag $kCommunityTag',
                Icons.cloud_upload_rounded, () {
              upload = true;
              Navigator.pop(ctx, false);
            }),
          ],
        ),
      );
    },
  );
  if (upload && context.mounted) {
    await showCommunityUploadDialog(context, book);
  }
  if (save && saveToDevice != null) await saveToDevice(book);
  if (send == true) await sendToFriend(book);
}
