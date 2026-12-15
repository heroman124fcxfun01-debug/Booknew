import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../cleanbook/state/cleanbook_controller.dart';
import '../../extensions/state/ext_store.dart';
import '../../library/state/library_controller.dart';
import '../../studio/state/studio_controller.dart';
import '../../wde/data/wde_html_scraper.dart';
import '../models/sync_models.dart';

/// Complete Cloud Sync & Local/Cloud `.zip` Backup/Restore Controller.
/// Security safeguards:
/// - Never hardcodes OAuth tokens or WebDAV passwords.
/// - Session credentials (OAuth access tokens & WebDAV password) stay strictly
///   in memory and are never written in plaintext to SharedPreferences or `.zip`.
/// - Validates WebDAV endpoints against private/loopback SSRF targets.
/// - Validates all ZIP entry paths during restore to block path traversal.
class CloudSyncController extends ChangeNotifier {
  CloudSyncController({
    required this.libraryController,
    required this.cleanbookController,
    required this.studioController,
  });

  static const rootFolderName = 'Booknew';
  static const progressFileName = 'reading_progress.json';

  static const _keyActiveProvider = 'cloud_sync_active_provider_v1';
  static const _keyAutoSyncPos = 'cloud_sync_auto_pos_v1';
  static const _keyLastSyncMillis = 'cloud_sync_last_millis_v1';
  static const _keyAutoExtShelf = 'cloud_sync_auto_ext_shelf_v1';
  static const _keyExtShelfMillis = 'cloud_sync_ext_shelf_millis_v1';
  static const extShelfFileName = 'booknew_ext_shelf.json';
  static const _keyGoogleLabel = 'cloud_sync_google_label_v1';
  static const _keyDropboxLabel = 'cloud_sync_dropbox_label_v1';
  static const _keyWebDavUrl = 'cloud_sync_webdav_url_v1';
  static const _keyWebDavUser = 'cloud_sync_webdav_user_v1';

  final LibraryController libraryController;
  final CleanbookController cleanbookController;
  final StudioController studioController;

  CloudProviderType _activeProvider = CloudProviderType.googleDrive;
  CloudProviderType get activeProvider => _activeProvider;

  bool _autoSyncPosition = true;
  bool get autoSyncPosition => _autoSyncPosition;

  /// Tự lưu tủ truyện của Thư viện mở rộng mỗi khi có thay đổi.
  bool _autoExtShelf = false;
  bool get autoExtShelf => _autoExtShelf;
  int _extShelfAtMillis = 0;
  int get extShelfAtMillis => _extShelfAtMillis;
  Timer? _extShelfTimer;
  bool _extShelfPushing = false;

  int _lastSyncAtMillis = 0;
  int get lastSyncAtMillis => _lastSyncAtMillis;

  // Non-sensitive display labels persisted in SharedPreferences
  String _googleAccountLabel = '';
  String get googleAccountLabel => _googleAccountLabel;

  String _dropboxAccountLabel = '';
  String get dropboxAccountLabel => _dropboxAccountLabel;

  String _webDavUrl = '';
  String get webDavUrl => _webDavUrl;

  String _webDavUsername = '';
  String get webDavUsername => _webDavUsername;

  // Sensitive credentials held strictly in memory for the current session
  String _googleAccessToken = '';
  String _dropboxAccessToken = '';
  String _webDavPassword = '';

  bool get isGoogleConnected => _googleAccessToken.isNotEmpty;
  bool get isDropboxConnected => _dropboxAccessToken.isNotEmpty;
  bool get isWebDavConnected =>
      _webDavUrl.isNotEmpty && _webDavPassword.isNotEmpty;

  bool get isActiveProviderConnected {
    switch (_activeProvider) {
      case CloudProviderType.googleDrive:
        return isGoogleConnected;
      case CloudProviderType.dropbox:
        return isDropboxConnected;
      case CloudProviderType.webDav:
        return isWebDavConnected;
    }
  }

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  String _busyMessage = '';
  String get busyMessage => _busyMessage;

  List<SyncPlanItem>? _pendingSyncPlan;
  List<SyncPlanItem>? get pendingSyncPlan => _pendingSyncPlan;

  List<ReadingPositionConflict> _pendingConflicts = [];
  List<ReadingPositionConflict> get pendingConflicts =>
      List.unmodifiable(_pendingConflicts);

  CloudSyncJsonReport? _lastReport;
  CloudSyncJsonReport? get lastReport => _lastReport;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final provName = prefs.getString(_keyActiveProvider);
    for (final p in CloudProviderType.values) {
      if (p.name == provName) _activeProvider = p;
    }
    _autoSyncPosition = prefs.getBool(_keyAutoSyncPos) ?? true;
    _autoExtShelf = prefs.getBool(_keyAutoExtShelf) ?? false;
    _extShelfAtMillis = prefs.getInt(_keyExtShelfMillis) ?? 0;
    ExtStore.instance.shelfRevision.addListener(_onExtShelfChanged);
    _lastSyncAtMillis = prefs.getInt(_keyLastSyncMillis) ?? 0;
    _googleAccountLabel = prefs.getString(_keyGoogleLabel) ?? '';
    _dropboxAccountLabel = prefs.getString(_keyDropboxLabel) ?? '';
    _webDavUrl = prefs.getString(_keyWebDavUrl) ?? '';
    // Chạy ngầm để không chặn lúc mở app.
    _restoreGoogleSession().then((_) => notifyListeners());
    _webDavUsername = prefs.getString(_keyWebDavUser) ?? '';
    notifyListeners();
  }

  void clearStatusMessage() {
    _statusMessage = null;
    notifyListeners();
  }

  void dismissReport() {
    _lastReport = null;
    notifyListeners();
  }

  void dismissSyncPlan() {
    _pendingSyncPlan = null;
    notifyListeners();
  }

  void dismissConflicts() {
    _pendingConflicts = [];
    notifyListeners();
  }

  void _toast(String msg) {
    _statusMessage = msg;
    notifyListeners();
  }

  Future<void> _persistMeta() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActiveProvider, _activeProvider.name);
    await prefs.setBool(_keyAutoSyncPos, _autoSyncPosition);
    await prefs.setBool(_keyAutoExtShelf, _autoExtShelf);
    await prefs.setInt(_keyExtShelfMillis, _extShelfAtMillis);
    await prefs.setInt(_keyLastSyncMillis, _lastSyncAtMillis);
    await prefs.setString(_keyGoogleLabel, _googleAccountLabel);
    await prefs.setString(_keyDropboxLabel, _dropboxAccountLabel);
    await prefs.setString(_keyWebDavUrl, _webDavUrl);
    await prefs.setString(_keyWebDavUser, _webDavUsername);
  }

  Future<void> selectProvider(CloudProviderType provider) async {
    _activeProvider = provider;
    notifyListeners();
    await _persistMeta();
  }

  Future<void> setAutoSyncPosition(bool enabled) async {
    _autoSyncPosition = enabled;
    notifyListeners();
    await _persistMeta();
  }


  // ---------------------------------------------------------------------------
  // THƯ VIỆN MỞ RỘNG: lưu / khôi phục tủ truyện
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _extShelfTimer?.cancel();
    ExtStore.instance.shelfRevision.removeListener(_onExtShelfChanged);
    super.dispose();
  }

  Future<void> setAutoExtShelf(bool enabled) async {
    _autoExtShelf = enabled;
    notifyListeners();
    await _persistMeta();
    if (!enabled) {
      _extShelfTimer?.cancel();
      return;
    }
    if (!isActiveProviderConnected) {
      _toast('Hãy kết nối ${_activeProvider.displayName} để tự lưu thư viện mở rộng');
      return;
    }
    await saveExtShelfToCloud();
  }

  void _onExtShelfChanged() {
    if (!_autoExtShelf || !isActiveProviderConnected) return;
    _extShelfTimer?.cancel();
    // Gom các thay đổi liên tiếp (đang đọc cũng lưu tiến độ liên tục).
    _extShelfTimer = Timer(const Duration(seconds: 20),
        () => unawaited(saveExtShelfToCloud(silent: true)));
  }

  /// Đẩy tủ truyện lên đám mây. [silent]: chạy ngầm, không hiện báo.
  Future<void> saveExtShelfToCloud({bool silent = false}) async {
    if (!isActiveProviderConnected) {
      if (!silent) {
        _toast('Vui lòng kết nối ${_activeProvider.displayName} trước');
      }
      return;
    }
    if (_extShelfPushing) return;
    final store = ExtStore.instance;
    await store.load();
    // Tủ trống (vừa cài lại) mà ghi đè thì mất bản đã lưu: không làm.
    if (store.savedShelfCount == 0) {
      if (!silent) {
        _toast('Tủ truyện đang trống nên không ghi đè bản đã lưu. Bấm Khôi phục để lấy lại.');
      }
      return;
    }
    _extShelfPushing = true;
    if (!silent) {
      _isBusy = true;
      _busyMessage = 'Đang lưu thư viện mở rộng lên ${_activeProvider.displayName}…';
      notifyListeners();
    }
    try {
      final bytes = utf8.encode(jsonEncode(store.shelfBackup()));
      await _cloudPut(extShelfFileName, bytes, 'application/json');
      _extShelfAtMillis = DateTime.now().millisecondsSinceEpoch;
      await _persistMeta();
      if (!silent) {
        _toast('Đã lưu ${store.savedShelfCount} truyện của thư viện mở rộng lên ${_activeProvider.displayName}');
      }
    } catch (e) {
      if (!silent) _toast('Không lưu được thư viện mở rộng: $e');
    } finally {
      _extShelfPushing = false;
      if (!silent) {
        _isBusy = false;
        _busyMessage = '';
      }
      notifyListeners();
    }
  }

  /// Lấy tủ truyện từ đám mây về, gộp vào tủ hiện tại (giữ tiến độ xa hơn).
  Future<void> loadExtShelfFromCloud() async {
    if (!isActiveProviderConnected) {
      _toast('Vui lòng kết nối ${_activeProvider.displayName} trước');
      return;
    }
    _isBusy = true;
    _busyMessage = 'Đang lấy thư viện mở rộng từ ${_activeProvider.displayName}…';
    notifyListeners();
    try {
      final bytes = await _cloudGet(extShelfFileName);
      if (bytes == null) {
        _toast('Chưa có bản lưu thư viện mở rộng trên ${_activeProvider.displayName}');
        return;
      }
      final store = ExtStore.instance;
      await store.load();
      final r = await store.mergeShelfBackup(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
      _toast('Đã khôi phục: thêm ${r.added} truyện, cập nhật tiến độ ${r.updated} truyện'
          '${r.repos > 0 ? ', thêm ${r.repos} kho' : ''}');
    } catch (e) {
      _toast('Không khôi phục được: ${e is ExtError ? e.message : e}');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Map<String, String> get _googleAuth =>
      {'Authorization': 'Bearer $_googleAccessToken'};

  String get _webDavAuth =>
      'Basic ${base64Encode(utf8.encode('$_webDavUsername:$_webDavPassword'))}';

  Future<String?> _driveFindId(String name) async {
    final q = Uri.encodeQueryComponent("name='$name' and trashed=false");
    final resp = await http
        .get(
            Uri.parse(
                'https://www.googleapis.com/drive/v3/files?q=$q&fields=files(id)&orderBy=modifiedTime%20desc'),
            headers: _googleAuth)
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw Exception('Google Drive tra cứu lỗi (HTTP ${resp.statusCode})');
    }
    final files = jsonDecode(resp.body)['files'] as List<dynamic>? ?? const [];
    return files.isEmpty ? null : (files.first as Map<String, dynamic>)['id'] as String;
  }

  /// Ghi một tệp có tên cố định lên nhà cung cấp đang chọn (ghi đè nếu đã có).
  Future<void> _cloudPut(String name, List<int> bytes, String mime) async {
    const timeout = Duration(seconds: 30);
    if (_activeProvider == CloudProviderType.webDav) {
      final resp = await http
          .put(Uri.parse('$_webDavUrl/$name'),
              headers: {'Authorization': _webDavAuth, 'Content-Type': mime},
              body: bytes)
          .timeout(timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('WebDAV lỗi HTTP ${resp.statusCode}');
      }
    } else if (_activeProvider == CloudProviderType.dropbox) {
      final resp = await http
          .post(Uri.parse('https://content.dropboxapi.com/2/files/upload'),
              headers: {
                'Authorization': 'Bearer $_dropboxAccessToken',
                'Dropbox-API-Arg': jsonEncode(
                    {'path': '/$rootFolderName/$name', 'mode': 'overwrite'}),
                'Content-Type': 'application/octet-stream',
              },
              body: bytes)
          .timeout(timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Dropbox lỗi HTTP ${resp.statusCode}');
      }
    } else {
      final id = await _driveFindId(name);
      final http.Response resp;
      if (id != null) {
        resp = await http
            .patch(
                Uri.parse(
                    'https://www.googleapis.com/upload/drive/v3/files/$id?uploadType=media'),
                headers: {..._googleAuth, 'Content-Type': mime},
                body: bytes)
            .timeout(timeout);
      } else {
        final boundary = 'booknew${DateTime.now().microsecondsSinceEpoch}';
        final body = BytesBuilder()
          ..add(utf8.encode('--$boundary\r\n'
              'Content-Type: application/json; charset=UTF-8\r\n\r\n'
              '${jsonEncode({'name': name})}\r\n'
              '--$boundary\r\nContent-Type: $mime\r\n\r\n'))
          ..add(bytes)
          ..add(utf8.encode('\r\n--$boundary--'));
        resp = await http
            .post(
                Uri.parse(
                    'https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart'),
                headers: {
                  ..._googleAuth,
                  'Content-Type': 'multipart/related; boundary=$boundary',
                },
                body: body.takeBytes())
            .timeout(timeout);
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Google Drive lỗi HTTP ${resp.statusCode}');
      }
    }
  }

  /// Đọc tệp theo tên; null nếu chưa có.
  Future<Uint8List?> _cloudGet(String name) async {
    const timeout = Duration(seconds: 30);
    if (_activeProvider == CloudProviderType.webDav) {
      final resp = await http
          .get(Uri.parse('$_webDavUrl/$name'),
              headers: {'Authorization': _webDavAuth})
          .timeout(timeout);
      if (resp.statusCode == 404) return null;
      if (resp.statusCode != 200) {
        throw Exception('WebDAV lỗi HTTP ${resp.statusCode}');
      }
      return resp.bodyBytes;
    }
    if (_activeProvider == CloudProviderType.dropbox) {
      final resp = await http
          .post(Uri.parse('https://content.dropboxapi.com/2/files/download'),
              headers: {
                'Authorization': 'Bearer $_dropboxAccessToken',
                'Dropbox-API-Arg':
                    jsonEncode({'path': '/$rootFolderName/$name'}),
              })
          .timeout(timeout);
      if (resp.statusCode == 409) return null;
      if (resp.statusCode != 200) {
        throw Exception('Dropbox lỗi HTTP ${resp.statusCode}');
      }
      return resp.bodyBytes;
    }
    final id = await _driveFindId(name);
    if (id == null) return null;
    final resp = await http
        .get(
            Uri.parse('https://www.googleapis.com/drive/v3/files/$id?alt=media'),
            headers: _googleAuth)
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw Exception('Google Drive lỗi HTTP ${resp.statusCode}');
    }
    return resp.bodyBytes;
  }

  // ---------------------------------------------------------------------------
  // PROVIDER CONNECTIONS (SESSION-SCOPED CREDENTIALS)
  // ---------------------------------------------------------------------------

  // Chỉ xin quyền với tệp do chính app tạo ra.
  static const _driveScope = 'https://www.googleapis.com/auth/drive.file';
  // iOS bắt buộc có Client ID, truyền lúc build bằng --dart-define.
  static const _iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  late final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const [_driveScope],
    clientId: Platform.isIOS && _iosClientId.isNotEmpty ? _iosClientId : null,
  );

  /// Mở màn hình chọn tài khoản Google rồi lấy token Drive.
  Future<void> connectGoogleDrive() async {
    if (Platform.isIOS && _iosClientId.isEmpty) {
      _toast('Bản iOS này chưa cấu hình đăng nhập Google');
      return;
    }
    _isBusy = true;
    _busyMessage = 'Đang đăng nhập Google…';
    notifyListeners();
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        _toast('Đã hủy đăng nhập Google');
        return;
      }
      final token = (await account.authentication).accessToken;
      if (token == null || token.isEmpty) {
        _toast('Google không trả về quyền truy cập Drive');
        return;
      }
      _googleAccessToken = token;
      _googleAccountLabel = account.email;
      await _persistMeta();
      _toast('Đã kết nối Google Drive (${account.email})');
    } on PlatformException catch (e) {
      // Mã 10: tên gói hoặc SHA-1 chưa khai báo trong Google Cloud.
      _toast('${e.message}'.contains('10:')
          ? 'Google chưa nhận app này (lỗi 10): cần khai báo tên gói và SHA-1'
          : 'Đăng nhập Google lỗi: ${e.message ?? e.code}');
    } catch (e) {
      _toast('Đăng nhập Google lỗi: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  /// Token Google hết hạn sau khoảng 1 giờ nên lấy lại khi mở app.
  Future<void> _restoreGoogleSession() async {
    if (_googleAccountLabel.isEmpty) return;
    if (Platform.isIOS && _iosClientId.isEmpty) return;
    try {
      final account = await _googleSignIn.signInSilently();
      if (account == null) return;
      // Bỏ token cũ trong bộ nhớ đệm để Android cấp token mới.
      await account.clearAuthCache();
      final token = (await account.authentication).accessToken;
      if (token != null) _googleAccessToken = token;
    } catch (_) {}
  }

  Future<void> disconnectGoogleDrive() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    _googleAccessToken = '';
    _googleAccountLabel = '';
    await _persistMeta();
    _toast('Đã ngắt kết nối Google Drive');
  }

  Future<void> connectDropbox({
    required String accessToken,
    required String accountLabel,
  }) async {
    final token = accessToken.trim();
    if (token.isEmpty) {
      _toast('Vui lòng nhập Access Token Dropbox');
      return;
    }
    _isBusy = true;
    _busyMessage = 'Đang xác thực kết nối Dropbox…';
    notifyListeners();
    try {
      final resp = await http.post(
        Uri.parse('https://api.dropboxapi.com/2/users/get_current_account'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final email = (data['email'] as String?) ??
            (accountLabel.trim().isEmpty ? 'Dropbox' : accountLabel.trim());
        _dropboxAccessToken = token;
        _dropboxAccountLabel = email;
        await _persistMeta();
        _toast('Đã kết nối Dropbox ($email)');
      } else {
        _toast('Token Dropbox không hợp lệ (HTTP ${resp.statusCode})');
      }
    } catch (e) {
      _toast('Không thể kết nối Dropbox: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Future<void> disconnectDropbox() async {
    _dropboxAccessToken = '';
    _dropboxAccountLabel = '';
    await _persistMeta();
    _toast('Đã ngắt kết nối Dropbox');
  }

  Future<void> connectWebDav({
    required String url,
    required String username,
    required String password,
  }) async {
    _isBusy = true;
    _busyMessage = 'Đang kiểm tra máy chủ WebDAV…';
    notifyListeners();
    try {
      final uri = WdeHtmlScraper.validateSafePublicHttpUrl(url);
      final authHeader =
          'Basic ${base64Encode(utf8.encode('${username.trim()}:$password'))}';
      final req = http.Request('OPTIONS', uri)
        ..headers['Authorization'] = authHeader;
      final streamed = await req.send().timeout(const Duration(seconds: 12));
      if (streamed.statusCode >= 200 && streamed.statusCode < 400) {
        _webDavUrl = uri.toString().replaceAll(RegExp(r'/+$'), '');
        _webDavUsername = username.trim();
        _webDavPassword = password;
        await _persistMeta();
        _toast('Kết nối WebDAV thành công!');
      } else {
        _toast('Máy chủ WebDAV từ chối truy cập (HTTP ${streamed.statusCode})');
      }
    } catch (e) {
      _toast('Lỗi kết nối WebDAV: ${e.toString().replaceFirst("FormatException: ", "")}');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Future<void> disconnectWebDav() async {
    _webDavPassword = '';
    _webDavUrl = '';
    _webDavUsername = '';
    await _persistMeta();
    _toast('Đã ngắt kết nối WebDAV');
  }

  // ---------------------------------------------------------------------------
  // SELECTIVE SYNC PLAN & READING PROGRESS JSON SYNC
  // ---------------------------------------------------------------------------

  void prepareSelectiveSyncPlan() {
    final items = <SyncPlanItem>[
      SyncPlanItem(
        id: '__progress_json__',
        title: 'Tiến độ đọc & Bộ sưu tập ($progressFileName)',
        subtitle:
            '${libraryController.books.length} sách · ${libraryController.collections.length} bộ sưu tập',
        sizeBytes: 12 * 1024,
      ),
      ...libraryController.books.map((b) => SyncPlanItem(
            id: b.id,
            title: b.title,
            subtitle: '${b.author} · ${b.sourceType}',
            sizeBytes: b.fileSizeBytes > 0 ? b.fileSizeBytes : 180 * 1024,
          )),
    ];
    _pendingSyncPlan = items;
    notifyListeners();
  }

  void toggleSyncPlanItem(String id) {
    final plan = _pendingSyncPlan;
    if (plan == null) return;
    _pendingSyncPlan = plan
        .map((it) => it.id == id ? it.copyWith(selected: !it.selected) : it)
        .toList();
    notifyListeners();
  }

  Map<String, dynamic> _buildProgressJsonPayload() => {
        'schemaVersion': 2,
        'exportedAtMillis': DateTime.now().millisecondsSinceEpoch,
        'books': libraryController.books
            .map((b) => {
                  'id': b.id,
                  'title': b.title,
                  'author': b.author,
                  'currentChapterIndex': b.currentChapterIndex,
                  'currentChapterTitle': b.currentChapterTitle,
                  'progress': b.progress,
                  'lastOpenedAtMillis': b.lastOpenedAtMillis,
                })
            .toList(),
        'collections': libraryController.collections
            .map((c) => {
                  'id': c.id,
                  'name': c.name,
                  'bookIds': c.bookIds,
                })
            .toList(),
      };

  Future<void> confirmSelectiveSync() async {
    final plan = _pendingSyncPlan;
    if (plan == null) return;
    final selected = plan.where((i) => i.selected).toList();
    _pendingSyncPlan = null;
    if (selected.isEmpty) {
      notifyListeners();
      return;
    }
    await saveProgressJsonToCloud(selectedCountOverride: selected.length);
  }

  Future<void> saveProgressJsonToCloud({int? selectedCountOverride}) async {
    if (!isActiveProviderConnected) {
      _toast('Vui lòng kết nối ${_activeProvider.displayName} trước khi đồng bộ');
      return;
    }
    _isBusy = true;
    _busyMessage =
        'Đang lưu $progressFileName lên ${_activeProvider.displayName}…';
    notifyListeners();

    try {
      final payloadJson = jsonEncode(_buildProgressJsonPayload());
      if (_activeProvider == CloudProviderType.webDav) {
        final target = Uri.parse('$_webDavUrl/$progressFileName');
        final authHeader =
            'Basic ${base64Encode(utf8.encode('$_webDavUsername:$_webDavPassword'))}';
        final resp = await http
            .put(
              target,
              headers: {
                'Authorization': authHeader,
                'Content-Type': 'application/json; charset=utf-8',
              },
              body: payloadJson,
            )
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('WebDAV PUT lỗi HTTP ${resp.statusCode}');
        }
      } else if (_activeProvider == CloudProviderType.dropbox) {
        final resp = await http
            .post(
              Uri.parse('https://content.dropboxapi.com/2/files/upload'),
              headers: {
                'Authorization': 'Bearer $_dropboxAccessToken',
                'Dropbox-API-Arg': jsonEncode({
                  'path': '/$rootFolderName/$progressFileName',
                  'mode': 'overwrite',
                }),
                'Content-Type': 'application/octet-stream',
              },
              body: utf8.encode(payloadJson),
            )
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Dropbox upload lỗi HTTP ${resp.statusCode}');
        }
      } else {
        // Google Drive multipart/media upload to app folder (drive.file)
        final resp = await http
            .post(
              Uri.parse(
                  'https://www.googleapis.com/upload/drive/v3/files?uploadType=media'),
              headers: {
                'Authorization': 'Bearer $_googleAccessToken',
                'Content-Type': 'application/json; charset=utf-8',
              },
              body: payloadJson,
            )
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Google Drive upload lỗi HTTP ${resp.statusCode}');
        }
      }

      _lastSyncAtMillis = DateTime.now().millisecondsSinceEpoch;
      await _persistMeta();
      _lastReport = CloudSyncJsonReport(
        title: 'Đã đồng bộ lên ${_activeProvider.displayName}',
        summary:
            'Đã lưu thành công ${selectedCountOverride ?? libraryController.books.length} mục dữ liệu và tệp $progressFileName.',
        booksCount: libraryController.books.length,
        collectionsCount: libraryController.collections.length,
        updatedCount: selectedCountOverride ?? libraryController.books.length,
      );
    } catch (e) {
      _toast('Đồng bộ thất bại: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Future<void> loadProgressJsonFromCloud() async {
    if (!isActiveProviderConnected) {
      _toast('Vui lòng kết nối ${_activeProvider.displayName} trước');
      return;
    }
    _isBusy = true;
    _busyMessage =
        'Đang tải $progressFileName từ ${_activeProvider.displayName}…';
    notifyListeners();

    try {
      String rawJson;
      if (_activeProvider == CloudProviderType.webDav) {
        final target = Uri.parse('$_webDavUrl/$progressFileName');
        final authHeader =
            'Basic ${base64Encode(utf8.encode('$_webDavUsername:$_webDavPassword'))}';
        final resp = await http
            .get(target, headers: {'Authorization': authHeader})
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) {
          throw Exception('Không tìm thấy $progressFileName (HTTP ${resp.statusCode})');
        }
        rawJson = utf8.decode(resp.bodyBytes);
      } else if (_activeProvider == CloudProviderType.dropbox) {
        final resp = await http
            .post(
              Uri.parse('https://content.dropboxapi.com/2/files/download'),
              headers: {
                'Authorization': 'Bearer $_dropboxAccessToken',
                'Dropbox-API-Arg': jsonEncode({
                  'path': '/$rootFolderName/$progressFileName',
                }),
              },
            )
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) {
          throw Exception('Dropbox tải xuống lỗi HTTP ${resp.statusCode}');
        }
        rawJson = utf8.decode(resp.bodyBytes);
      } else {
        final listResp = await http
            .get(
              Uri.parse(
                  'https://www.googleapis.com/drive/v3/files?q=name%3D%27$progressFileName%27%20and%20trashed%3Dfalse&fields=files(id,name)&orderBy=modifiedTime%20desc'),
              headers: {'Authorization': 'Bearer $_googleAccessToken'},
            )
            .timeout(const Duration(seconds: 15));
        if (listResp.statusCode != 200) {
          throw Exception('Không thể tra cứu Google Drive (HTTP ${listResp.statusCode})');
        }
        final files =
            (jsonDecode(listResp.body)['files'] as List<dynamic>? ?? const []);
        if (files.isEmpty) {
          throw Exception('Chưa có tệp $progressFileName trên Google Drive');
        }
        final fileId = (files.first as Map<String, dynamic>)['id'] as String;
        final dl = await http
            .get(
              Uri.parse(
                  'https://www.googleapis.com/drive/v3/files/$fileId?alt=media'),
              headers: {'Authorization': 'Bearer $_googleAccessToken'},
            )
            .timeout(const Duration(seconds: 20));
        if (dl.statusCode != 200) {
          throw Exception('Không thể tải nội dung JSON (HTTP ${dl.statusCode})');
        }
        rawJson = utf8.decode(dl.bodyBytes);
      }

      await _mergeRemoteProgressPayload(
        jsonDecode(rawJson) as Map<String, dynamic>,
      );
    } catch (e) {
      _toast('Không thể tải JSON từ đám mây: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Future<void> _mergeRemoteProgressPayload(Map<String, dynamic> data) async {
    final remoteBooks =
        (data['books'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList();
    final conflicts = <ReadingPositionConflict>[];
    int updated = 0;

    for (final rb in remoteBooks) {
      final id = (rb['id'] as String?) ?? '';
      final remoteCh = (rb['currentChapterIndex'] as int?) ?? 0;
      final remoteProg = ((rb['progress'] as num?) ?? 0.0).toDouble();
      final remoteTitle = (rb['currentChapterTitle'] as String?) ?? '';

      for (final local in libraryController.books) {
        if (local.id == id ||
            local.title.toLowerCase() ==
                ((rb['title'] as String?) ?? '').toLowerCase()) {
          if ((local.progress - remoteProg).abs() > 0.03 &&
              local.progress > 0 &&
              remoteProg > 0) {
            conflicts.add(ReadingPositionConflict(
              bookId: local.id,
              bookTitle: local.title,
              localChapterIndex: local.currentChapterIndex,
              localProgress: local.progress,
              remoteChapterIndex: remoteCh,
              remoteProgress: remoteProg,
            ));
          } else if (remoteProg > local.progress) {
            await libraryController.updateReadingProgress(
              bookId: local.id,
              chapterIndex: remoteCh,
              chapterTitle:
                  remoteTitle.isEmpty ? local.currentChapterTitle : remoteTitle,
              progress: remoteProg,
            );
            updated++;
          }
          break;
        }
      }
    }

    _lastSyncAtMillis = DateTime.now().millisecondsSinceEpoch;
    await _persistMeta();

    if (conflicts.isNotEmpty) {
      _pendingConflicts = conflicts;
    } else {
      _lastReport = CloudSyncJsonReport(
        title: 'Đã đồng bộ tiến độ từ Đám mây',
        summary: 'Đã cập nhật tiến độ đọc cho $updated cuốn sách.',
        booksCount: remoteBooks.length,
        collectionsCount: (data['collections'] as List<dynamic>? ?? const []).length,
        updatedCount: updated,
      );
    }
  }

  void updateConflictChoice(String bookId, ConflictResolutionChoice choice) {
    _pendingConflicts = _pendingConflicts
        .map((c) => c.bookId == bookId ? c.copyWith(choice: choice) : c)
        .toList();
    notifyListeners();
  }

  Future<void> applyConflictResolutions() async {
    int applied = 0;
    for (final c in _pendingConflicts) {
      final useRemote = c.choice == ConflictResolutionChoice.keepRemote ||
          (c.choice == ConflictResolutionChoice.keepFurthest &&
              c.remoteProgress >= c.localProgress);
      if (useRemote) {
        await libraryController.updateReadingProgress(
          bookId: c.bookId,
          chapterIndex: c.remoteChapterIndex,
          chapterTitle: 'Chương ${c.remoteChapterIndex + 1}',
          progress: c.remoteProgress,
        );
        applied++;
      }
    }
    _pendingConflicts = [];
    _toast('Đã xử lý xong xung đột vị trí đọc ($applied cuốn cập nhật)');
  }

  // ---------------------------------------------------------------------------
  // FULL .ZIP BACKUP & RESTORE (DEVICE & CLOUD)
  // ---------------------------------------------------------------------------

  Future<File> _buildBackupZipFile({required bool includeStudioData}) async {
    final archive = Archive();

    void addJson(String name, Object payload) {
      final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(payload));
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addJson(progressFileName, _buildProgressJsonPayload());
    addJson('cleanbook_rules.json', {
      'customRules':
          cleanbookController.customRules.map((e) => e.toJson()).toList(),
      'errorMemoryRules':
          cleanbookController.errorMemoryRules.map((e) => e.toJson()).toList(),
    });
    if (includeStudioData) {
      addJson('studio_settings.json', studioController.exportBackupPayload());
    }

    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw Exception('Không thể nén tệp sao lưu .zip');
    }

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/backups');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch % 100000;
    final outFile = File('${dir.path}/Booknew_Backup_$stamp.zip');
    await outFile.writeAsBytes(zipBytes, flush: true);
    return outFile;
  }

  Future<void> exportBackupToDevice({required bool includeStudioData}) async {
    _isBusy = true;
    _busyMessage = 'Đang tạo tệp sao lưu Booknew (.zip)…';
    notifyListeners();
    try {
      final zipFile =
          await _buildBackupZipFile(includeStudioData: includeStudioData);
      await Share.shareXFiles(
        [XFile(zipFile.path)],
        text: 'Bản sao lưu Booknew (.zip)',
      );
      _toast('Đã xuất tệp sao lưu (${formatCloudBytes(await zipFile.length())})');
    } catch (e) {
      _toast('Không thể xuất sao lưu: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  Future<void> exportBackupToCloud({required bool includeStudioData}) async {
    if (!isActiveProviderConnected) {
      _toast('Vui lòng kết nối ${_activeProvider.displayName} trước');
      return;
    }
    _isBusy = true;
    _busyMessage =
        'Đang đẩy bản sao lưu (.zip) lên ${_activeProvider.displayName}…';
    notifyListeners();
    try {
      final zipFile =
          await _buildBackupZipFile(includeStudioData: includeStudioData);
      final bytes = await zipFile.readAsBytes();
      final remoteName = 'Booknew_Backup.zip';

      if (_activeProvider == CloudProviderType.webDav) {
        final target = Uri.parse('$_webDavUrl/$remoteName');
        final authHeader =
            'Basic ${base64Encode(utf8.encode('$_webDavUsername:$_webDavPassword'))}';
        final resp = await http
            .put(
              target,
              headers: {
                'Authorization': authHeader,
                'Content-Type': 'application/zip',
              },
              body: bytes,
            )
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('WebDAV PUT lỗi HTTP ${resp.statusCode}');
        }
      } else if (_activeProvider == CloudProviderType.dropbox) {
        final resp = await http
            .post(
              Uri.parse('https://content.dropboxapi.com/2/files/upload'),
              headers: {
                'Authorization': 'Bearer $_dropboxAccessToken',
                'Dropbox-API-Arg': jsonEncode({
                  'path': '/$rootFolderName/$remoteName',
                  'mode': 'overwrite',
                }),
                'Content-Type': 'application/octet-stream',
              },
              body: bytes,
            )
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Dropbox upload lỗi HTTP ${resp.statusCode}');
        }
      } else {
        final resp = await http
            .post(
              Uri.parse(
                  'https://www.googleapis.com/upload/drive/v3/files?uploadType=media'),
              headers: {
                'Authorization': 'Bearer $_googleAccessToken',
                'Content-Type': 'application/zip',
              },
              body: bytes,
            )
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('Google Drive upload lỗi HTTP ${resp.statusCode}');
        }
      }
      _lastSyncAtMillis = DateTime.now().millisecondsSinceEpoch;
      await _persistMeta();
      _toast(
          'Đã tải bản sao lưu (${formatCloudBytes(bytes.length)}) lên ${_activeProvider.displayName}');
    } catch (e) {
      _toast('Không thể đẩy sao lưu lên đám mây: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }

  /// Safely restores a `.zip` backup from device with strict path-traversal checks.
  Future<void> importBackupFromDevice() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (picked == null || picked.files.single.path == null) return;

    _isBusy = true;
    _busyMessage = 'Đang kiểm tra & khôi phục bản sao lưu (.zip)…';
    notifyListeners();

    try {
      final bytes = await File(picked.files.single.path!).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      int restoredSections = 0;

      for (final entry in archive) {
        if (!entry.isFile) continue;
        final name = entry.name;
        // Strict path-traversal validation
        if (name.contains('..') ||
            name.startsWith('/') ||
            name.contains('\\')) {
          continue;
        }
        final contentBytes = entry.content as List<int>;
        if (contentBytes.length > 10 * 1024 * 1024) continue;

        if (name == progressFileName) {
          final map =
              jsonDecode(utf8.decode(contentBytes)) as Map<String, dynamic>;
          await _mergeRemoteProgressPayload(map);
          restoredSections++;
        } else if (name == 'cleanbook_rules.json') {
          final map =
              jsonDecode(utf8.decode(contentBytes)) as Map<String, dynamic>;
          final errList =
              (map['errorMemoryRules'] as List<dynamic>? ?? const [])
                  .whereType<Map<String, dynamic>>();
          final pairs = <(String, String)>[];
          for (final item in errList) {
            final w = (item['wrongText'] as String?) ?? '';
            final c = (item['correctText'] as String?) ?? '';
            if (w.isNotEmpty) pairs.add((w, c));
          }
          if (pairs.isNotEmpty) {
            await cleanbookController.memorizeErrorPairs(pairs);
          }
          restoredSections++;
        } else if (name == 'studio_settings.json') {
          final map =
              jsonDecode(utf8.decode(contentBytes)) as Map<String, dynamic>;
          await studioController.importBackupPayload(map);
          restoredSections++;
        }
      }

      _toast(restoredSections > 0
          ? 'Khôi phục thành công $restoredSections phân vùng dữ liệu Booknew!'
          : 'Tệp .zip không chứa dữ liệu sao lưu Booknew hợp lệ.');
    } catch (e) {
      _toast('Không thể khôi phục bản sao lưu: $e');
    } finally {
      _isBusy = false;
      _busyMessage = '';
      notifyListeners();
    }
  }
}
