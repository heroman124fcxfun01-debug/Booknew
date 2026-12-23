part of 'reader_overlays.dart';

/// Cài đặt đọc sách gộp: một viên thuốc dài phía trên chọn "Hiển thị" hoặc
/// "Nghe sách", chọn mục nào thì hiện cài đặt của mục đó.
Future<void> showReaderSettingsSheet({
  required BuildContext context,
  required AdvancedReaderSettings settings,
  required ReaderAudioController audioController,
  required List<LibraryChapterContent> chapters,
  required ValueChanged<AdvancedReaderSettings> onChanged,
  int initialTab = 0,
}) {
  var tab = initialTab;
  // Cài đặt mới nhất, để đổi qua lại hai mục không mất thay đổi vừa chỉnh.
  var latest = settings;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Hơi trong suốt, chỉ lấy một chút màu nền phía sau.
    backgroundColor: context.neo.solidPaper.withValues(alpha: 0.92),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        void changed(AdvancedReaderSettings next) {
          latest = next;
          onChanged(next);
        }

        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.62,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                child: NeoDropletSegmented<int>(
                  height: 46,
                  values: const [0, 1],
                  selected: tab,
                  labelOf: (v) => v == 0 ? 'Hiển thị' : 'Nghe sách',
                  onChanged: (v) => setS(() => tab = v),
                ),
              ),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(tab),
                  child: tab == 0
                      ? readerAppearanceBody(ctx,
                          settings: latest,
                          onChanged: changed,
                          fraction: 1.0)
                      : readerAudioBody(ctx,
                          settings: latest,
                          audioController: audioController,
                          chapters: chapters,
                          onChanged: changed,
                          fraction: 1.0),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
