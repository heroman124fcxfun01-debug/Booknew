import 'package:flutter/material.dart';

import '../../../ui/widgets/neo_components.dart';
import '../../../ui/widgets/neo_controls.dart';
import '../state/wde_controller.dart';
import '../state/wde_ocr_session.dart';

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
                    : () => session.saveToLibrary(
                        controller, session.bookTitle),
              ),
            ],
          ),
        );
      },
    );
  }
}
