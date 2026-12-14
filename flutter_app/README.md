# BookTiflo (Flutter)

Phiên bản viết lại hoàn chỉnh bằng **Flutter** của ứng dụng **BookTiflo** theo phong cách **Swiss Neo-Brutalist 3D Paper & Bookbinder**.

## Toàn bộ 6 mô-đun đã hoàn thiện

1. **Hệ thống giao diện & Khung ứng dụng 4 tab** (`lib/theme/`, `lib/ui/`):
   - Chế độ Sáng / Tối, bộ widget 3D nổi khối (`NeoBrutalistPressBox`, `NeoCard`, `NeoFolderCard`, `NeoPaperStackContainer`, `TwoTapDeletePillButton`), thanh điều hướng nổi `FloatingBottomNavBar` hiệu ứng giọt nước thủy tinh 3D.
2. **Thư viện sách** (`lib/features/library/`):
   - 7 tab phân loại (Kho sách dọn trùng, Sách, Tác giả, Sách nói, Thể loại, Định dạng, Sưu tập), 5 chế độ hiển thị (Danh sách, Bìa 3 cột, Bìa lớn 2 cột, Kệ sách 3D, Thẻ bài), tìm kiếm tiếng Việt không dấu + Glide Search, nhập đa định dạng, bộ sưu tập và Sách nói ngoại tuyến.
3. **Cleanbook & Trình biên tập Sepia** (`lib/features/cleanbook/`):
   - Quy trình làm sạch 5 bước ngoại tuyến, quét hàng loạt nhiều sách, rà soát chính tả gom nhóm + câu nghi ngờ Lớp 2, thư viện ghi nhớ lỗi JSON, tự kiểm tra tách dính chữ, và Trình biên tập thủ công Sepia (sửa nội tuyến, so sánh song song, tìm/thay thế, tách/gộp chương, Undo, TTS).
4. **Trình đọc sách chuyên sâu** (`lib/features/reader/`):
   - 11 chủ đề màu giấy + ảnh nền tùy chỉnh, phân trang chuẩn `TextPainter`, 6 hiệu ứng lật trang 3D (Lật góc 3D, Trượt ngang, Phủ chồng, Lật thẻ 3D, Mờ dần, Tắt), đọc TTS tô sáng từng từ, phân vai nhân vật, từ điển phát âm, dịch nhanh (Song ngữ / Dịch đè), tìm trong sách không dấu, Mục lục / Dấu trang / Ghi chú 3 tab.
5. **Studio Giọng Đọc & Âm Thanh** (`lib/features/studio/`):
   - Chọn bộ máy **TTS Hệ thống Offline** hoặc **VieNeu V3 Turbo AI**, nghe thử trực tiếp, tinh chỉnh tốc độ/cao độ/nghỉ câu, quét giọng gốc offline trên thiết bị, tải gói VieNeu, nhân bản giọng từ mẫu 3–8 giây và quản lý âm thanh nền (kèm nhập MP3 tùy chỉnh).
6. **WDE Tải Truyện Web, Cộng đồng & Đồng bộ Đám mây** (`lib/features/wde/`, `lib/features/sync/`):
   - Quét mục lục Pure-HTML an toàn (chặn URL nội bộ/riêng tư), chọn khoảng chương, lưu điểm dừng checkpoint tự động, đóng gói EPUB thẳng vào Thư viện, Thư viện cộng đồng tích hợp, đồng bộ **Google Drive / Dropbox / WebDAV**, giải quyết xung đột vị trí đọc, và **Sao lưu / Khôi phục `.zip`** đầy đủ.

## Tự động build & xuất APK bằng GitHub Actions

Đã cấu hình sẵn workflow tại `.github/workflows/build-flutter-apk.yml`:
- Chỉ cần **push code lên GitHub** (hoặc bấm **Run workflow** trong tab **Actions**), GitHub Actions sẽ tự động tạo khung Android, cài gói phụ thuộc, build `BookTiflo-Flutter-v2.0.apk`, tải lên **Artifacts** và phát hành trực tiếp trong mục **Releases**.
- Có hỗ trợ ký Release tự động nếu bạn thêm các Secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS` (nếu chưa thêm, workflow vẫn tự xuất APK cài đặt được ngay).
