/// Bản gửi Google Play (build AAB) bật cờ này: `--dart-define=PLAY_BUILD=true`.
/// Bản APK trên GitHub không bật nên vẫn đầy đủ tính năng.
const bool kPlayBuild = bool.fromEnvironment('PLAY_BUILD');
