class WdeQuickSite {
  const WdeQuickSite({required this.label, required this.url});
  final String label;
  final String url;
}

const List<WdeQuickSite> kWdeQuickNovelSites = [
  WdeQuickSite(label: 'Truyện Full', url: 'https://truyenfull.vision'),
  WdeQuickSite(label: 'Mê Truyện Chữ', url: 'https://metruyencv.com'),
  WdeQuickSite(label: 'Tàng Thư Viện', url: 'https://truyen.tangthuvien.vn'),
  WdeQuickSite(label: 'Sstruyen', url: 'https://sstruyen.vn'),
  WdeQuickSite(label: 'Wikidich', url: 'https://wikidich.com'),
];

class WdeBrowserTab {
  const WdeBrowserTab({
    required this.id,
    required this.title,
    required this.url,
  });

  final String id;
  final String title;
  final String url;

  WdeBrowserTab copyWith({String? title, String? url}) => WdeBrowserTab(
        id: id,
        title: title ?? this.title,
        url: url ?? this.url,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
      };

  factory WdeBrowserTab.fromJson(Map<String, dynamic> j) => WdeBrowserTab(
        id: (j['id'] as String?) ?? '',
        title: (j['title'] as String?) ?? 'Trang mới',
        url: (j['url'] as String?) ?? '',
      );
}

class WdeChapterLink {
  const WdeChapterLink({
    required this.index,
    required this.title,
    required this.url,
    this.guessed = false,
  });

  final int index;
  final String title;
  final String url;

  /// Địa chỉ đoán bằng cách tăng số chương (trang không cho link thật).
  final bool guessed;

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'url': url,
        'guessed': guessed,
      };

  factory WdeChapterLink.fromJson(Map<String, dynamic> j) => WdeChapterLink(
        index: (j['index'] as int?) ?? 0,
        title: (j['title'] as String?) ?? '',
        url: (j['url'] as String?) ?? '',
        guessed: j['guessed'] == true,
      );
}

class WdeScannedToc {
  const WdeScannedToc({
    required this.sourceUrl,
    required this.title,
    required this.author,
    required this.genre,
    required this.chapters,
    this.chain = false,
  });

  /// Không có mục lục: đi theo nút "Chương sau" từ link đã dán.
  final bool chain;

  final String sourceUrl;
  final String title;
  final String author;
  final String genre;
  final List<WdeChapterLink> chapters;
}

enum WdeScrapePhase {
  idle,
  scanningToc,
  selectingRange,
  scrapingChapters,
  buildingEpub,
  completed,
  error,
}

class WdeScrapedChapter {
  const WdeScrapedChapter({
    required this.index,
    required this.title,
    required this.paragraphs,
  });

  final int index;
  final String title;
  final List<String> paragraphs;

  Map<String, dynamic> toJson() => {
        'index': index,
        'title': title,
        'paragraphs': paragraphs,
      };

  factory WdeScrapedChapter.fromJson(Map<String, dynamic> j) =>
      WdeScrapedChapter(
        index: (j['index'] as int?) ?? 0,
        title: (j['title'] as String?) ?? '',
        paragraphs: (j['paragraphs'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class WdeScanCheckpoint {
  const WdeScanCheckpoint({
    required this.bookTitle,
    required this.author,
    required this.sourceUrl,
    required this.scrapedChapters,
    required this.remainingLinks,
    required this.savedAtMillis,
    this.chain = false,
    this.chainLimit = 0,
  });

  final bool chain;
  final int chainLimit;
  final String bookTitle;
  final String author;
  final String sourceUrl;
  final List<WdeScrapedChapter> scrapedChapters;
  final List<WdeChapterLink> remainingLinks;
  final int savedAtMillis;

  Map<String, dynamic> toJson() => {
        'bookTitle': bookTitle,
        'author': author,
        'sourceUrl': sourceUrl,
        'scrapedChapters': scrapedChapters.map((e) => e.toJson()).toList(),
        'remainingLinks': remainingLinks.map((e) => e.toJson()).toList(),
        'savedAtMillis': savedAtMillis,
        'chain': chain,
        'chainLimit': chainLimit,
      };

  factory WdeScanCheckpoint.fromJson(Map<String, dynamic> j) =>
      WdeScanCheckpoint(
        bookTitle: (j['bookTitle'] as String?) ?? 'Truyện đang tải',
        author: (j['author'] as String?) ?? 'Sưu tầm Web',
        sourceUrl: (j['sourceUrl'] as String?) ?? '',
        scrapedChapters: (j['scrapedChapters'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(WdeScrapedChapter.fromJson)
            .toList(),
        remainingLinks: (j['remainingLinks'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(WdeChapterLink.fromJson)
            .toList(),
        savedAtMillis: (j['savedAtMillis'] as int?) ?? 0,
        chain: j['chain'] == true,
        chainLimit: (j['chainLimit'] as int?) ?? 0,
      );
}

class WdeRecentBookRecord {
  const WdeRecentBookRecord({
    required this.id,
    required this.title,
    required this.author,
    required this.sourceUrl,
    required this.chapterCount,
    required this.libraryBookId,
    required this.createdAtMillis,
  });

  final String id;
  final String title;
  final String author;
  final String sourceUrl;
  final int chapterCount;
  final String? libraryBookId;
  final int createdAtMillis;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'sourceUrl': sourceUrl,
        'chapterCount': chapterCount,
        'libraryBookId': libraryBookId,
        'createdAtMillis': createdAtMillis,
      };

  factory WdeRecentBookRecord.fromJson(Map<String, dynamic> j) =>
      WdeRecentBookRecord(
        id: (j['id'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        author: (j['author'] as String?) ?? 'Sưu tầm Web',
        sourceUrl: (j['sourceUrl'] as String?) ?? '',
        chapterCount: (j['chapterCount'] as int?) ?? 0,
        libraryBookId: j['libraryBookId'] as String?,
        createdAtMillis: (j['createdAtMillis'] as int?) ?? 0,
      );
}

class CommunityBookItem {
  const CommunityBookItem({
    required this.id,
    required this.title,
    required this.author,
    required this.genre,
    required this.summary,
    required this.chapters,
  });

  final String id;
  final String title;
  final String author;
  final String genre;
  final String summary;
  final List<WdeScrapedChapter> chapters;
}

const List<CommunityBookItem> kCuratedCommunityBooks = [
  CommunityBookItem(
    id: 'comm_hoang_hon_pho_co',
    title: 'Hoàng Hôn Trên Phố Cổ',
    author: 'Minh Khôi',
    genre: 'Văn học',
    summary:
        'Tuyển tập tản văn dịu dàng về những con hẻm nhỏ, mùi cà phê rang sớm và ký ức mùa thu Hà Nội.',
    chapters: [
      WdeScrapedChapter(
        index: 0,
        title: 'Chương 1: Mùi cà phê góc phố',
        paragraphs: [
          'Buổi sớm mùa thu ở phố cổ luôn bắt đầu bằng tiếng chổi tre quét lá sấu khô dọc vỉa hè lát gạch cũ.',
          'Góc phố nhỏ có quán cà phê chỉ kê bốn chiếc ghế gỗ thấp, nhưng mùi hạt rang mộc lan ra tận ngã tư khiến ai đi qua cũng muốn dừng bước.',
          '— Một nâu nóng ít sữa nhé chú ơi! — Tiếng gọi quen thuộc vang lên giữa làn sương mỏng vừa tan.',
        ],
      ),
      WdeScrapedChapter(
        index: 1,
        title: 'Chương 2: Đèn vàng sau cơn mưa',
        paragraphs: [
          'Cơn mưa rào cuối chiều rửa sạch bụi đường, để lại mặt nhựa lấp lánh phản chiếu ánh đèn vàng từ những ô cửa sổ gỗ xanh.',
          'Trong căn gác nhỏ tầng hai, trang sách mở sẵn bên tách trà hoa cúc ấm nóng, chờ một đêm đọc thật yên bình.',
        ],
      ),
    ],
  ),
  CommunityBookItem(
    id: 'comm_kiem_khach_van_son',
    title: 'Kiếm Khách Vân Sơn',
    author: 'Lạc Phong',
    genre: 'Kiếm hiệp',
    summary:
        'Hành trình tầm sư học đạo giữa biển mây Vân Sơn của thiếu niên mang thanh mộc kiếm cổ.',
    chapters: [
      WdeScrapedChapter(
        index: 0,
        title: 'Chương 1: Rừng trúc trong sương',
        paragraphs: [
          'Gió núi thổi qua ngàn trúc xào xạc như tiếng sóng vỗ. Giữa lối mòn quanh co, một thiếu niên áo vải thô lặng lẽ bước lên bậc đá rêu phong.',
          'Sau lưng y đeo một thanh mộc kiếm đã sờn chuôi, nhưng ánh mắt lại sáng quắc như sao trời trước cơn giông.',
          '— Người đến từ phương nào, sao dám một mình bước vào Vân Sơn kiếm trận? — Một giọng trầm vang vọng từ đỉnh thác.',
        ],
      ),
      WdeScrapedChapter(
        index: 1,
        title: 'Chương 2: Ba chiêu định tâm',
        paragraphs: [
          'Lão giả áo xám khẽ phất tay áo, ba chiếc lá trúc rời cành lao tới như ba mũi tên bạc.',
          'Thiếu niên không rút kiếm, chỉ nghiêng mình xoay cổ tay đón gió, hóa giải gọn ghẽ từng đường lực trước ánh nhìn kinh ngạc của vị sư phụ ẩn danh.',
        ],
      ),
    ],
  ),
  CommunityBookItem(
    id: 'comm_nhat_ky_tram_vu_tru',
    title: 'Nhật Ký Trạm Không Gian Số 9',
    author: 'Trần Hải Đăng',
    genre: 'Khoa học viễn tưởng',
    summary:
        'Ghi chép của kỹ sư trực đêm trên trạm quỹ đạo khi nhận được tín hiệu lạ từ vành đai sao Mộc.',
    chapters: [
      WdeScrapedChapter(
        index: 0,
        title: 'Chương 1: Tín hiệu lúc 03:14',
        paragraphs: [
          'Khoang điều khiển trung tâm chìm trong ánh sáng xanh dịu của màn hình radar quỹ đạo. Đồng hồ nguyên tử vừa điểm ba giờ mười bốn phút.',
          'Đột nhiên, cảm biến sóng vô tuyến tầm xa phát ra ba nhịp xung đều đặn — không giống bất kỳ nhiễu nền bức xạ tự nhiên nào từng được ghi nhận.',
        ],
      ),
      WdeScrapedChapter(
        index: 1,
        title: 'Chương 2: Giải mã bản đồ sao',
        paragraphs: [
          'Khi đưa chuỗi xung qua bộ lọc biến đổi Fourier, trên màn hình hiện lên tọa độ của một tiểu hành tinh băng chưa từng xuất hiện trên hải đồ cũ.',
          'Tôi nhấn nút lưu bản ghi và pha thêm một ly cà phê đặc: ca trực đêm nay mới chỉ vừa bắt đầu.',
        ],
      ),
    ],
  ),
];
