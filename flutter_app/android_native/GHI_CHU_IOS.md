# Mã Kotlin cần làm lại khi lên iOS

Toàn bộ mã Kotlin nằm trong thư mục này. Tìm mọi chỗ (cả bên Dart):

    grep -rn "KOTLIN-IOS" flutter_app .github

| Nhãn | Việc | Tệp Kotlin | Kênh và lệnh | Nơi Dart gọi | Trên iOS nếu chưa viết Swift |
|---|---|---|---|---|---|
| KOTLIN-IOS-1 | Đưa app ra sau khi bấm Back | MainActivity.kt | `booknew/media`: `toBack` | core/services/media_bridge.dart | Không cần: iPhone không có nút Back |
| KOTLIN-IOS-2 | Đổi giọng mẫu MP3/M4A sang WAV | MainActivity.kt | `booknew/audio`: `toWav(input, output)` | features/studio/services/vieneu_bridge.dart | Chỉ nhận tệp WAV. Swift: AVAssetReader |
| KOTLIN-IOS-3 | Tạo giọng VieNeu | VieNeuNative.kt | `booknew/vieneu`: `load`, `synthesize`, `cancel`, `close` | features/studio/vieneu/engine.dart | Tự dùng bản Dart, chậm hơn |
| KOTLIN-IOS-4 | Phát âm thanh VieNeu liền mạch | VieNeuNative.kt | `booknew/vieneu_audio`: `start`, `write` (gọi liên tiếp được, xếp hàng theo thứ tự, Dart ghi trước ~12 giây), `position`, `stop` | features/studio/services/vieneu_bridge.dart | Tự phát từng tệp. Swift: AVAudioEngine |
| KOTLIN-IOS-5 | Chạy tiện ích VBook, tải trước trang | ExtRuntime.kt | `booknew/ext`: `run`, `prefetch` | features/extensions/state/ext_store.dart | **Tiện ích không chạy được**, phải viết Swift |
| KOTLIN-IOS-6 | Nghe YouTube khi thoát app, tắt màn hình | YtPlayer.kt | `booknew/yt`: `start`, `eval`, `dispose`; gọi về `message`, `gone` | features/extensions/state/yt_web_player.dart | Chạy bằng flutter_inappwebview, chưa chắc nghe nền được |

Ghi chú cho KOTLIN-IOS-5: script gọi `fetch` đồng bộ. Trên WKWebView không có
cầu đồng bộ như Android; hướng có thể thử (chưa kiểm chứng) là dùng
`prompt()` và xử lý trong `WKUIDelegate`.

## Cấu hình Android khác (không phải mã Kotlin của app)

`.github/workflows/build-flutter-apk.yml` sửa AndroidManifest và Gradle: quyền,
dịch vụ chạy nền, ONNX Runtime, gói nhận chữ Trung/Nhật/Hàn. Bản iOS cần khai
báo tương ứng trong Info.plist và Podfile.

## Quy ước khi thêm mã Kotlin

- Chỉ viết khi Flutter không làm được, và báo cho chủ dự án mỗi lần viết.
- Đặt trong `android_native/`, bọc bằng `//region [KOTLIN-IOS-n] ...` và
  `//endregion`, ghi `// [KOTLIN-IOS-n]` ở chỗ Dart gọi.
- Thêm một dòng vào bảng trên; tệp mới thì thêm lệnh `cp` trong workflow.
