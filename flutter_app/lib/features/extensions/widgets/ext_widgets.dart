import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../../../core/widgets/neo_controls.dart';
import '../../library/state/library_controller.dart';
import 'ext_job_dialog.dart';
import '../state/ext_store.dart';

/// Thanh tiêu đề có nút quay lại kiểu khối nổi.
class ExtHeader extends StatelessWidget {
  const ExtHeader(
      {super.key,
      required this.title,
      this.titleAction,
      this.actions = const [],
      this.showBack = true});

  final String title;
  /// Nút nhỏ nằm ngay cạnh chữ tiêu đề.
  final Widget? titleAction;
  final List<Widget> actions;
  /// Tắt khi màn nằm thẳng trên thanh dock (không có màn trước để quay lại).
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Row(
        children: [
          if (showBack) ...[
            NeoCircleIconButton(
              size: 36,
              onTap: () => Navigator.of(context).pop(),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  // Màn hẹp thì thu chữ lại chứ không cắt tiêu đề.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title,
                        maxLines: 1,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                ),
                if (titleAction != null) ...[
                  const SizedBox(width: 8),
                  titleAction!,
                ],
              ],
            ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// Nhãn phân biệt truyện tranh / truyện chữ.
class ExtKindBadge extends StatelessWidget {
  const ExtKindBadge(this.comic, {super.key, this.audio = false});

  final bool comic;
  final bool audio;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: audio
            ? const Color(0xFF257157)
            : (comic ? const Color(0xFFD32F2F) : const Color(0xFF2B56C5)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(audio ? 'NÓI' : (comic ? 'TRANH' : 'CHỮ'),
          style: const TextStyle(
              color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
    );
  }
}

/// Viên chọn (tab).
class ExtPill extends StatelessWidget {
  const ExtPill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: neoRaised(context,
            radius: 99, color: selected ? const Color(0xFFFFD66B) : null),
        child: Text(label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? const Color(0xFF17130F) : null,
            )),
      ),
    );
  }
}

/// Ảnh bìa/biểu tượng tải từ mạng, lỗi thì hiện biểu tượng sách.
class ExtImage extends StatelessWidget {
  const ExtImage(this.url, {super.key, this.referer = '', this.width, this.height, this.radius = 8});

  final String url;
  final String referer;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.neo.secondaryPaper,
      child: const Center(child: Icon(Icons.menu_book_rounded)),
    );
    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.neo.inkBorder, width: 1.3),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: url.startsWith('http')
            ? Image(
                image: ResizeImage(
                  ExtCoverImage(url, referer),
                  width: ((width ?? 180) *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              )
            : url.startsWith('/')
                ? Image.file(
                    File(url),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback,
                  )
                : fallback,
      ),
    );
  }
}

/// Dải tiến độ tải truyện, chạm để mở hộp chi tiết.
class ExtDownloadBanner extends StatelessWidget {
  const ExtDownloadBanner({super.key, required this.library});

  final LibraryController library;

  @override
  Widget build(BuildContext context) {
    final store = ExtStore.instance;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final job = store.job;
        if (job == null) return const SizedBox.shrink();
        return GestureDetector(
          onTap: () => showExtJobDialog(context, library),
          child: Container(
            margin: const EdgeInsets.fromLTRB(0, 0, 0, 10),
            padding: const EdgeInsets.all(12),
            decoration: neoRaised(context, radius: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(job.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800)),
                      Text(job.message,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5)),
                      if (job.busy)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: LinearProgressIndicator(
                              value:
                                  job.total > 0 ? job.done / job.total : null),
                        ),
                    ],
                  ),
                ),
                if (job.phase == ExtJobPhase.done)
                  IconButton(
                    tooltip: 'Lưu vào Thư viện',
                    icon: const Icon(Icons.save_rounded),
                    onPressed: () => openExtSaveForm(context, library),
                  )
                else if (job.phase == ExtJobPhase.choose)
                  IconButton(
                    tooltip: 'Chọn chương',
                    icon: const Icon(Icons.checklist_rounded),
                    onPressed: () => showExtJobDialog(context, library),
                  ),
                if (job.phase != ExtJobPhase.done)
                  IconButton(
                    tooltip: job.busy ? 'Hủy' : 'Đóng',
                    icon: Icon(job.busy
                        ? Icons.stop_circle_rounded
                        : Icons.close_rounded),
                    onPressed: job.phase == ExtJobPhase.downloading
                        ? store.stopDownload
                        : store.discardJob,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

void extToast(BuildContext context, Object message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$message')));
}

/// Ảnh bìa tải một lần rồi giữ trên máy, mở lại không phải tải lại.
class ExtCoverImage extends ImageProvider<ExtCoverImage> {
  const ExtCoverImage(this.url, this.referer);

  final String url;
  final String referer;

  @override
  Future<ExtCoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<ExtCoverImage>(this);

  @override
  ImageStreamCompleter loadImage(
          ExtCoverImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(key, decode), scale: 1);

  Future<ui.Codec> _load(
      ExtCoverImage key, ImageDecoderCallback decode) async {
    try {
      final bytes =
          await ExtStore.instance.coverBytes(key.url, key.referer);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      unawaited(ExtStore.instance.dropCover(key.url));
      // Không giữ lỗi trong bộ đệm ảnh để lần sau tải lại.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ExtCoverImage && other.url == url && other.referer == referer;

  @override
  int get hashCode => Object.hash(url, referer);
}
