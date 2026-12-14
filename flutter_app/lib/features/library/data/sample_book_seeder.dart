import '../models/library_models.dart';

/// Exact 3-chapter Vietnamese sample book ported from `SampleBookSeeder.kt`.
class SampleBookSeeder {
  SampleBookSeeder._();

  static const String sampleBookId = 'sample_dem_trang_doi_gio_v1';
  static const String sampleBookTitle = 'Đêm Trăng Đồi Gió';
  static const String sampleBookAuthor = 'Nguyễn Hoàng Vũ';
  static const String sampleBookGenre = 'Truyện ngắn';

  static const List<LibraryChapterContent> sampleChapters = [
    LibraryChapterContent(
      index: 0,
      title: 'Chương 1: Quán Trà Cuối Dốc',
      paragraphs: [
        'Chiều cuối thu, sương mỏng bắt đầu giăng kín con dốc lát đá dẫn lên Đồi Gió. Gió thổi qua những tán thông già tạo thành âm thanh rì rào như một bản nhạc không lời.',
        'Minh Khang dừng bước trước mái hiên gỗ nâu cũ kỹ, khẽ phủi lớp bụi đường trên vai áo. Từ bên trong quán trà, ánh đèn vàng ấm áp hắt ra ngoài sân đá.',
        'Ông Bảy đang châm thêm nước sôi vào ấm đất nung, thấy khách quen liền ngẩng đầu mỉm cười chào đón.',
        'Ông Bảy trầm giọng nói: "Minh Khang về sớm hơn mọi hôm đấy. Ngoài đồi gió đang trở lạnh, vào trong uống chén trà nóng cho ấm người đi cháu."',
        'Minh Khang cười đáp: "Cháu nghe Lan Chi nhắn tối nay mọi người tụ họp ở đây nên tranh thủ ghé sớm. Hôm nay quán có loại trà sen mới phải không ạ?"',
        'Vừa dứt lời, cánh cửa gỗ khẽ kêu cọt kẹt. Lan Chi bước vào, trên tay ôm một tập sổ ghi chép bọc vải lanh màu xanh nhạt.',
        'Lan Chi vui vẻ hỏi: "Minh Khang đến rồi à? Thảo Vy và Hoàng Nam bảo năm phút nữa sẽ mang đàn cùng giá vẽ lên tới nơi."',
        'Ông Bảy rót hai chén trà thơm nghi ngút đặt xuống bàn gỗ, ánh mắt hiền hậu nhìn hai người trẻ đang ríu rít trò chuyện.',
        'Minh Khang nhấp một ngụm trà, chậm rãi kể lại chuyến đi sưu tầm tư liệu cũ ở thị trấn ven biển suốt tuần vừa qua.',
        'Lan Chi chăm chú lắng nghe, thi thoảng lại mở cuốn sổ tay ghi nhanh vài dòng nhận xét cẩn thận.',
      ],
    ),
    LibraryChapterContent(
      index: 1,
      title: 'Chương 2: Bức Tranh Và Bản Nhạc',
      paragraphs: [
        'Chưa đầy mười phút sau, tiếng bước chân rộn ràng vang lên ngoài bậc thềm. Thảo Vy đẩy cửa bước vào trước, theo sau là Hoàng Nam mang theo cây đàn gỗ cũ.',
        'Thảo Vy mỉm cười nói: "Trời chiều nay đẹp quá, tôi vừa kịp phác thảo xong bức tranh ráng chiều trên Đồi Gió trước khi mặt trời khuất hẳn."',
        'Hoàng Nam đặt chiếc hộp đàn xuống ghế, hào hứng đáp: "Tôi cũng vừa viết xong đoạn điệp khúc mới. Chờ Cô Hương và Tuấn Kiệt tới đủ mặt, tôi sẽ đàn cho cả nhóm nghe thử."',
        'Minh Khang ghé lại gần xem bức phác thảo của Thảo Vy, khẽ gật đầu khen ngợi đường nét thanh thoát và sắc màu dịu mắt.',
        'Lan Chi khẽ nói: "Cô Hương vừa nhắn đang mang theo cuốn sách cổ tìm thấy trong kho thư viện thị trấn. Tuấn Kiệt đi đón cô ấy ngay dưới chân dốc."',
        'Ngoài hiên, ánh trăng non bắt đầu nhô lên khỏi rặng thông, phủ một lớp ánh sáng bạc êm dịu xuống khu vườn nhỏ.',
        'Ông Bảy chậm rãi đặt thêm chiếc đèn lồng giấy lên bàn, ánh lửa nhỏ rung rinh khiến căn phòng gỗ trở nên ấm cúng lạ thường.',
        'Thảo Vy hỏi: "Ông Bảy ơi, cuốn sách cổ mà Cô Hương nhắc tới có phải ghi lại câu chuyện về chiếc chuông gió trên đỉnh đồi không ạ?"',
        'Ông Bảy mỉm cười đáp: "Đúng rồi cháu ạ. Ngày xưa, mỗi khi trăng tròn tháng mười, tiếng chuông ấy vang vọng khắp thung lũng như lời chúc bình an."',
        'Hoàng Nam khẽ gảy vài nốt trầm trên dây đàn, giai điệu nhẹ nhàng hòa cùng tiếng gió đêm khiến ai nấy đều lặng yên lắng nghe.',
      ],
    ),
    LibraryChapterContent(
      index: 2,
      title: 'Chương 3: Lời Hẹn Dưới Ánh Trăng',
      paragraphs: [
        'Tiếng cười nói thân quen vang lên ngoài cổng gỗ. Cô Hương bước vào với dáng vẻ điềm đạm, còn Tuấn Kiệt tay xách giỏ bánh nóng thơm lừng mùi quế.',
        'Cô Hương dịu dàng nói: "Xin lỗi để mọi người chờ lâu nhé. Tuấn Kiệt ghé tiệm bánh đầu phố mua chút đồ ngọt để cả nhóm thưởng thức cùng trà nóng."',
        'Tuấn Kiệt cười đáp: "Bánh vừa ra lò còn nóng hổi đấy! Minh Khang với Hoàng Nam nhớ chừa phần cho Ông Bảy nữa nhé."',
        'Cô Hương nhẹ nhàng đặt cuốn sách bìa da cũ kỹ lên giữa bàn gỗ. Mọi người cùng xích lại gần, ánh mắt đầy háo hức.',
        'Minh Khang mở từng trang giấy ngả vàng, khẽ đọc những dòng chữ nắn nót kể về những người nghệ sĩ từng tụ họp trên Đồi Gió cách đây nửa thế kỷ.',
        'Lan Chi thốt lên: "Thì ra quán trà này của gia đình Ông Bảy từng là nơi khởi nguồn cho biết bao câu chuyện và giai điệu đẹp đến thế!"',
        'Thảo Vy gật đầu bảo: "Em sẽ vẽ thêm minh họa cho cuốn kỷ yếu nhỏ của nhóm mình, còn Cô Hương giúp biên tập lại các ghi chép nhé."',
        'Tuấn Kiệt hào hứng nói: "Nếu vậy tôi sẽ ghi âm lại bản nhạc của Hoàng Nam và lời kể của Ông Bảy để lưu giữ làm kỷ niệm chung."',
        'Đêm càng về khuya, ánh trăng trên Đồi Gió càng sáng trong vắt. Bên ấm trà thơm, bảy con người cùng nhau trò chuyện say sưa về những dự định phía trước.',
        'Minh Khang nhìn ra khung cửa sổ lộng gió, thầm nghĩ rằng những trang sách đẹp nhất đôi khi không chỉ nằm trên giấy mực, mà còn sống mãi trong những buổi tối bình yên bên bạn bè.',
      ],
    ),
  ];

  static LibraryBook buildSampleBook() {
    return LibraryBook(
      id: sampleBookId,
      title: sampleBookTitle,
      author: sampleBookAuthor,
      sourceType: 'EPUB',
      coverTemplateKey: BookCoverTemplate.classicArchival.keyName,
      chapterCount: sampleChapters.length,
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
      genre: sampleBookGenre,
      readingStatus: BookReadingStatus.reading,
      fileSizeBytes: 18432,
    );
  }
}
