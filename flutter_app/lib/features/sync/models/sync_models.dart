enum CloudProviderType {
  googleDrive('Google Drive'),
  dropbox('Dropbox'),
  webDav('WebDAV');

  const CloudProviderType(this.displayName);
  final String displayName;
}

enum ConflictResolutionChoice {
  keepLocal('Giữ vị trí trên máy'),
  keepRemote('Lấy vị trí Đám mây'),
  keepFurthest('Lấy trang đọc xa hơn');

  const ConflictResolutionChoice(this.label);
  final String label;
}

class SyncPlanItem {
  const SyncPlanItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.sizeBytes,
    this.selected = true,
  });

  final String id;
  final String title;
  final String subtitle;
  final int sizeBytes;
  final bool selected;

  SyncPlanItem copyWith({bool? selected}) => SyncPlanItem(
        id: id,
        title: title,
        subtitle: subtitle,
        sizeBytes: sizeBytes,
        selected: selected ?? this.selected,
      );
}

class ReadingPositionConflict {
  const ReadingPositionConflict({
    required this.bookId,
    required this.bookTitle,
    required this.localChapterIndex,
    required this.localProgress,
    required this.remoteChapterIndex,
    required this.remoteProgress,
    this.choice = ConflictResolutionChoice.keepFurthest,
  });

  final String bookId;
  final String bookTitle;
  final int localChapterIndex;
  final double localProgress;
  final int remoteChapterIndex;
  final double remoteProgress;
  final ConflictResolutionChoice choice;

  ReadingPositionConflict copyWith({ConflictResolutionChoice? choice}) =>
      ReadingPositionConflict(
        bookId: bookId,
        bookTitle: bookTitle,
        localChapterIndex: localChapterIndex,
        localProgress: localProgress,
        remoteChapterIndex: remoteChapterIndex,
        remoteProgress: remoteProgress,
        choice: choice ?? this.choice,
      );
}

class CloudSyncJsonReport {
  const CloudSyncJsonReport({
    required this.title,
    required this.summary,
    required this.booksCount,
    required this.collectionsCount,
    required this.updatedCount,
  });

  final String title;
  final String summary;
  final int booksCount;
  final int collectionsCount;
  final int updatedCount;
}

String formatCloudBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}
