import 'package:flutter/material.dart';

import '../../library/models/library_models.dart';
import '../../library/widgets/library_dialogs.dart';
import '../data/wde_draft_store.dart';
import '../models/wde_models.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
}

/// Bản này đang được một lượt quét ghi vào.
bool wdeDraftBusy(WdeController controller, String id) {
  final session = WdeOcrSession.shared;
  return (session.busy && session.draftId == id) ||
      (controller.isScanning && controller.activeDraftId == id);
}

/// Bấm Lưu: điền tên, tác giả, thể loại, bìa rồi mới đưa vào Thư viện. Bản
/// "Quét tiếp" nối thẳng vào sách cũ nên không cần điền.
Future<void> showWdeSaveForm(
    BuildContext context, WdeController controller, String draftId) async {
  final draft = WdeDraftStore.shared.find(draftId);
  if (draft == null) return;
  if (wdeDraftBusy(controller, draftId)) {
    _say(context, 'Đang quét bản này, tạm dừng trước đã');
    return;
  }

  Future<void> done(bool ok) async {
    if (!ok) return;
    final session = WdeOcrSession.shared;
    if (session.draftId == draftId) session.detach();
    // Lưu bản "Quét tiếp" thì thẻ "đã tải xong" không còn gì để lưu nữa.
    if (controller.activeDraftId == draftId &&
        controller.phase == WdeScrapePhase.ready) {
      controller.dismissSession();
    }
  }

  if (draft.bookId != null) {
    await done(await controller.saveDraft(draftId));
    return;
  }

  _say(context, 'Đang lấy ảnh bìa…');
  final cover = draft.sourceUrl.startsWith('http')
      ? await controller.fetchCover(draft.sourceUrl)
      : null;
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  showEditLibraryBookDialog(
    context: context,
    dialogTitle: 'Chọn bìa & thông tin sách',
    saveLabel: 'Lưu vào Thư viện',
    initialTitle: draft.label,
    initialAuthor: draft.author.isEmpty ? 'Sưu tầm' : draft.author,
    initialGenre: draft.genre,
    initialStatus: BookReadingStatus.reading,
    initialCoverPath: cover,
    onSave: ({
      required title,
      required author,
      required genre,
      required status,
      template,
      customCoverPath,
      accentArgb,
    }) async {
      await done(await controller.saveDraft(
        draftId,
        title: title,
        author: author,
        genre: genre,
        status: status,
        template: template,
        coverPath: customCoverPath ?? cover,
        accentArgb: accentArgb,
      ));
    },
  );
}
