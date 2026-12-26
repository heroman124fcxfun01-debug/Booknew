# Văn Âm — Đọc Sách & Sách Nói Ngoại Tuyến (VieNeu-TTS v3 Turbo)

Ứng dụng Android (Kotlin + Jetpack Compose + Material 3) hỗ trợ nhập sách **EPUB, PDF, TXT**, đọc sách kèm **sáng chữ đồng bộ từng câu**, **Phòng thu nhân bản giọng nói tức thì** từ 3–8 giây ghi âm mẫu bằng **VieNeu-TTS v3 Turbo (48 kHz)**, trộn nhạc nền và xuất sách nói `.WAV`.

## Mô hình giọng đọc

App dùng **VieNeu-TTS v3 Turbo** (~420 MB) và bộ giải mã **MOSS Audio Tokenizer Nano** (tên gốc của codec đi kèm Turbo).
Mô hình không đóng gói sẵn trong APK: tải trực tiếp trong app từ mục **Mô hình VieNeu-TTS v3**.

APK được build tự động bằng `.github/workflows/build-apk-v2.yml` mỗi lần đẩy mã lên GitHub.

## Nhạc nền

Nhạc của Kevin MacLeod (CC BY 4.0), xem `flutter_app/assets/NHAC_NGUON.md`.

## Giấy phép mã nguồn mở

- **Kokoro-82M** (giọng đọc tiếng Anh và tiếng Trung, tải thêm trong app; bảng phát âm chữ Hán từ pypinyin, pinyin-to-ipa, jieba — MIT, cách ghi theo misaki — Apache-2.0) — hexgrad, bản ONNX của onnx-community (Apache-2.0)
- **VieNeu-TTS v3 Turbo** — Phạm Nguyễn Ngọc Bảo (Apache-2.0)
- **MOSS Audio Tokenizer Nano** — OpenMOSS Team (Apache-2.0)
- **sea-g2p** — Phạm Nguyễn Ngọc Bảo (Apache-2.0)
