import 'package:flutter/material.dart';

import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../screens/wde_browser_screen.dart';
import 'wde_save_form.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';
import '../../settings/widgets/reading_surface.dart';

/// Hiện ở tab WDE khi đang quét ẩn hoặc còn chương quét chưa lưu.
class WdeHiddenScanBanner extends StatelessWidget {
  const WdeHiddenScanBanner({super.key, required this.controller});

  final WdeController controller;

  @override
  Widget build(BuildContext context) {
    final session = WdeOcrSession.shared;
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        final waiting = !session.busy && session.chapters.isNotEmpty;
        if (!session.busy && !waiting) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: neoRaised(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${session.busy ? 'Đang quét ẩn' : 'Đã quét'}: '
                '${session.bookTitle} · ${session.chapters.length} chương',
                style: const TextStyle(fontSize: 13),
              ),
              if (session.status.isNotEmpty)
                Text(session.status, style: const TextStyle(fontSize: 11.5)),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: session.busy ? 'Tạm dừng' : 'Lưu vào Thư viện',
                height: 40,
                onTap: session.busy
                    ? session.stop
                    : () {
                        final id = session.draftId;
                        if (id != null) {
                          showWdeSaveForm(context, controller, id);
                        }
                      },
              ),
              const SizedBox(height: 8),
              NeoPrimaryButton(
                text: 'Xem trong trình duyệt',
                height: 40,
                onTap: () => Navigator.of(context).push(ReadingPageRoute<void>(
                  builder: (_) => WdeBrowserScreen(
                    controller: controller,
                    initialUrl: session.lastUrl.isEmpty
                        ? 'https://www.google.com'
                        : session.lastUrl,
                  ),
                )),
              ),
            ],
          ),
        );
      },
    );
  }
}
