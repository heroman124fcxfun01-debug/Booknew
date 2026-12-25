import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../cleanbook/data/cleanbook_pipeline.dart';
import '../../cleanbook/models/cleanbook_models.dart';
import '../../library/models/library_models.dart';
import '../../library/state/library_controller.dart';
import '../../../core/services/background_keeper.dart';
import '../../wde/data/wde_html_scraper.dart';
import '../data/ext_health.dart';
import '../data/ext_link_fix.dart';
import '../data/ext_youtube.dart';

/// Booknew không kèm sẵn kho nào: người dùng tự dán link kho được chia sẻ
/// (Quản lý nguồn → Thêm nguồn từ link) hoặc tự tạo macro.
const kExtRepos = <({String key, String name, String url})>[];

const _readableTypes = {'novel', 'chinese_novel', 'comic', 'audio'};

/// Nhiều kho không đánh dấu 18+, nên lọc thêm theo tên và địa chỉ nguồn.
final _adultHint = RegExp(
    r'hentai|porn|xxx|nsfw|18\+|18mh|men18|po18|r18|8xsk|alicesw|daomeoden|'
    r'tranh 18|truyện 18|\bsex',
    caseSensitive: false);

class ExtError implements Exception {
  const ExtError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Một tiện ích (trong kho hoặc đã cài).
class ExtInfo {
  ExtInfo({
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.source,
    required this.icon,
    required this.type,
    required this.locale,
    required this.nsfw,
    required this.zipUrl,
    this.scripts = const {},
    this.config = const {},
    Map<String, String>? userConfig,
  }) : userConfig = userConfig ?? {};

  final String id;
  final String name;
  final String author;
  final int version;
  final String source;
  final String icon;
  final String type;
  final String locale;
  final bool nsfw;
  final String zipUrl;
  final Map<String, dynamic> scripts;
  final Map<String, dynamic> config;
  final Map<String, String> userConfig;

  bool get isComic => type == 'comic';

  /// Sách nói: bước 'chap' của macro trả về link âm thanh thay cho chữ.
  bool get isAudio => type == 'audio';

  /// Số trang gửi yêu cầu cùng lúc (người dùng chỉnh trong bảng thông tin).
  int get threads =>
      (int.tryParse(userConfig['_threads'] ?? '') ?? 5).clamp(1, 10).toInt();

  /// Giãn cách giữa hai yêu cầu, tính bằng mili giây.
  int get delayMs => (int.tryParse(userConfig['_delay'] ?? '') ??
          int.tryParse('${config['delay'] ?? ''}') ??
          300)
      .clamp(0, 5000)
      .toInt();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'author': author,
        'version': version,
        'source': source,
        'icon': icon,
        'type': type,
        'locale': locale,
        'nsfw': nsfw,
        'zipUrl': zipUrl,
        'scripts': scripts,
        'config': config,
        'userConfig': userConfig,
      };

  factory ExtInfo.fromJson(Map<String, dynamic> j) => ExtInfo(
        id: '${j['id']}',
        name: '${j['name']}',
        author: '${j['author'] ?? ''}',
        version: int.tryParse('${j['version']}') ?? 0,
        source: '${j['source'] ?? ''}',
        icon: '${j['icon'] ?? ''}',
        type: '${j['type'] ?? 'novel'}',
        locale: '${j['locale'] ?? ''}',
        nsfw: j['nsfw'] == true,
        zipUrl: '${j['zipUrl'] ?? ''}',
        scripts: Map<String, dynamic>.from(j['scripts'] as Map? ?? {}),
        config: Map<String, dynamic>.from(j['config'] as Map? ?? {}),
        userConfig: Map<String, String>.from(j['userConfig'] as Map? ?? {}),
      );
}

/// Một truyện từ tiện ích; cũng là mục trong "Tủ truyện".
class ExtItem {
  ExtItem({
    required this.extId,
    required this.url,
    required this.title,
    this.cover = '',
    this.author = '',
    this.description = '',
    this.favorite = false,
    this.online = false,
    this.chapterIndex = 0,
    this.chapterCount = 0,
    this.addedAt = 0,
    this.openedAt = 0,
    this.linkLost = false,
    this.audioMs = 0,
    this.titleLocked = false,
  });

  final String extId;
  final String url;
  String title;
  String cover;
  String author;
  String description;
  bool favorite;
  bool online;
  int chapterIndex;
  int chapterCount;
  int addedAt;
  int openedAt;
  /// Lần mở gần nhất không đọc được trang truyện (link mất, bị chặn...).
  bool linkLost;

  /// Sách nói: vị trí đang nghe trong chương [chapterIndex], mili giây.
  int audioMs;

  /// Người dùng tự đặt tên: lần lấy thông tin sau không ghi đè tên nữa.
  bool titleLocked;

  String get key => '$extId|$url';

  Map<String, dynamic> toJson() => {
        'extId': extId,
        'url': url,
        'title': title,
        'cover': cover,
        'author': author,
        'favorite': favorite,
        'online': online,
        'chapterIndex': chapterIndex,
        'chapterCount': chapterCount,
        'addedAt': addedAt,
        'openedAt': openedAt,
        'linkLost': linkLost,
        'audioMs': audioMs,
        'titleLocked': titleLocked,
      };

  factory ExtItem.fromJson(Map<String, dynamic> j) => ExtItem(
        extId: '${j['extId']}',
        url: '${j['url']}',
        title: '${j['title']}',
        cover: '${j['cover'] ?? ''}',
        author: '${j['author'] ?? ''}',
        favorite: j['favorite'] == true,
        online: j['online'] == true,
        chapterIndex: int.tryParse('${j['chapterIndex']}') ?? 0,
        chapterCount: int.tryParse('${j['chapterCount']}') ?? 0,
        addedAt: int.tryParse('${j['addedAt']}') ?? 0,
        openedAt: int.tryParse('${j['openedAt']}') ?? 0,
        linkLost: j['linkLost'] == true,
        audioMs: int.tryParse('${j['audioMs']}') ?? 0,
        titleLocked: j['titleLocked'] == true,
      );
}

/// Tên nhóm gom các truyện mất link hoặc có nguồn hết dùng được.
const kExpiredSource = 'Nguồn hết hạn';

class ExtTab {
  const ExtTab(this.title, this.input, this.script);
  final String title;
  final String input;
  final String script;
}

class ExtChapter {
  const ExtChapter(this.title, this.url);
  final String title;
  final String url;
}

enum ExtJobPhase { scanning, choose, downloading, done, failed }

/// Một lượt tải truyện: quét mục lục → chọn chương → tải → chờ bấm Lưu.
class ExtJob {
  ExtJob(this.ext, this.item, [this.library]);
  final ExtInfo ext;
  final ExtItem item;
  LibraryController? library;
  ExtJobPhase phase = ExtJobPhase.scanning;
  List<ExtChapter> toc = const [];
  final List<LibraryChapterContent> chapters = [];
  int done = 0;
  int total = 0;
  int failed = 0;
  /// Truyện tranh: số trang ảnh không tải được, và thư mục chứa ảnh.
  int missing = 0;
  String dir = '';
  bool cancelled = false;
  bool saving = false;
  String message = 'Đang quét mục lục…';

  String get key => item.key;
  bool get busy =>
      phase == ExtJobPhase.scanning || phase == ExtJobPhase.downloading;
}

String _hashName(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

/// Nối link tương đối với `host` mà tiện ích trả về.
String joinExtUrl(String link, String host) {
  if (link.isEmpty || link.startsWith('http://') || link.startsWith('https://')) return link;
  if (link.startsWith('//')) return 'https:$link';
  if (host.isEmpty) return link;
  final base = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
  return '$base${link.startsWith('/') ? '' : '/'}$link';
}

/// Đổi HTML chương thành các đoạn văn.
List<String> extParagraphs(String html) {
  final marked = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|h[1-6]|li)>', caseSensitive: false), '\n');
  final text = html_parser.parseFragment(marked).text ?? '';
  return [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
}

/// Mã riêng của một truyện online, dùng đặt tên tệp lưu bản dịch.
String extBookId(ExtItem item) => 'ext_${_hashName(item.key)}';

/// Một kho tiện ích: [key] không chứa "_" vì mã nguồn ghép dạng key_thưmục.
typedef ExtRepo = ({String key, String name, String url});

/// Đổi thứ người dùng dán (link GitHub, link plugin.json, "chủ/kho") thành
/// địa chỉ plugin.json dạng raw. Trả về null nếu không nhận ra.
String? extRepoJsonUrl(String input) {
  var t = input.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  if (RegExp(r'^[\w.\-]+/[\w.\-]+$').hasMatch(t)) t = 'https://github.com/$t';
  final uri = Uri.tryParse(t);
  if (uri == null || !uri.hasScheme || !uri.host.contains('.')) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final host = uri.host.toLowerCase();
  final seg = [for (final x in uri.pathSegments) if (x.isNotEmpty) x];
  if (host == 'raw.githubusercontent.com') {
    // chủ/kho/nhánh[/thư mục...][/plugin.json]
    if (seg.length < 3) return null;
    if (seg.last.toLowerCase().endsWith('.json')) return 'https://$host/${seg.join('/')}';
    return 'https://$host/${seg.join('/')}/plugin.json';
  }
  if (host == 'github.com' || host == 'www.github.com') {
    if (seg.length < 2) return null;
    final owner = seg[0];
    final repo = seg[1].replaceAll(RegExp(r'\.git$'), '');
    var branch = 'HEAD';
    var rest = <String>[];
    if (seg.length >= 4 && (seg[2] == 'tree' || seg[2] == 'blob')) {
      branch = seg[3];
      rest = seg.sublist(4);
    }
    if (rest.isNotEmpty && rest.last.toLowerCase().endsWith('.json')) {
      return 'https://raw.githubusercontent.com/$owner/$repo/$branch/${rest.join('/')}';
    }
    return 'https://raw.githubusercontent.com/$owner/$repo/$branch/${[...rest, 'plugin.json'].join('/')}';
  }
  // Địa chỉ khác: phải trỏ thẳng tới một tệp .json.
  return seg.isNotEmpty && seg.last.toLowerCase().endsWith('.json') ? t : null;
}

class ExtStore extends ChangeNotifier {
  ExtStore._();
  static final ExtStore instance = ExtStore._();

  // [KOTLIN-IOS-5] Gọi mã Kotlin trong ExtRuntime.kt.
  static const _channel = MethodChannel('booknew/ext');

  final List<ExtInfo> installed = [];
  /// Tăng mỗi lần tủ truyện được lưu; đồng bộ tự động nghe theo số này.
  final ValueNotifier<int> shelfRevision = ValueNotifier<int>(0);
  /// Các kho người dùng đang có (mặc định là [kExtRepos], thêm/xóa được).
  final List<ExtRepo> repos = [];
  final Map<String, List<ExtInfo>> repoItems = {};
  final Map<String, ExtItem> shelf = {};
  double fontSize = 20;
  /// Tùy chọn trình đọc truyện chữ online.
  Map<String, dynamic> readerPrefs = {};
  bool showAdult = false;
  /// Nguồn được ghim lên đầu.
  final Set<String> pinned = {};
  LibraryViewMode shelfView = LibraryViewMode.list;
  /// Danh sách nguồn: false = dạng dòng, true = lưới bìa.
  bool sourceGrid = false;
  /// Bìa tự chọn của nguồn: id -> "preset:N" hoặc "file:tên tệp".
  final Map<String, String> sourceCovers = {};
  String _sourceCoverDir = '';
  ExtJob? job;
  /// Nguồn quét thấy lỗi: id -> lý do.
  final Map<String, String> broken = {};
  bool checking = false;
  bool _stopCheck = false;
  int checkDone = 0;
  int checkTotal = 0;
  String checkName = '';
  final Map<String, String> _covers = {};
  final Set<String> _coverTried = {};

  Future<void>? _loading;
  Future<void> _runQueue = Future<void>.value();
  String? _runtime;

  Future<Directory> _root() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/extensions');
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final root = await _root();
    _sourceCoverDir = '${root.path}/source_covers';
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      final meta = File('${entry.path}/meta.json');
      if (!await meta.exists()) continue;
      try {
        final json = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
        // Biểu tượng của tiện ích tự nhập nằm ngay trong thư mục của nó.
        final icon = File('${entry.path}/icon.png');
        if ('${json['id']}'.startsWith('local_') && await icon.exists()) {
          json['icon'] = icon.path;
        }
        installed.add(ExtInfo.fromJson(json));
      } catch (_) {}
    }
    // Nguồn YouTube có sẵn trong app: tạo thư mục + meta để dùng chung mọi chức năng.
    if (!installed.any((e) => e.id == ExtYoutube.id)) {
      final yt = ExtYoutube.info();
      try {
        final dir = Directory('${root.path}/${yt.id}');
        await dir.create(recursive: true);
        await File('${dir.path}/meta.json').writeAsString(jsonEncode(yt.toJson()));
      } catch (_) {}
      installed.add(yt);
    }
    installed.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final file = File('${root.path}/shelf.json');
    if (await file.exists()) {
      try {
        final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        fontSize = (j['fontSize'] as num?)?.toDouble() ?? 20;
        showAdult = j['showAdult'] == true;
        readerPrefs =
            Map<String, dynamic>.from(j['reader'] as Map? ?? const {});
        pinned.addAll([for (final id in j['pinned'] as List? ?? []) '$id']);
        shelfView = LibraryViewMode.fromStorageKey(j['shelfView'] as String?);
        broken.addAll(Map<String, String>.from(j['broken'] as Map? ?? const {}));
        sourceGrid = j['sourceGrid'] == true;
        sourceCovers.addAll(
            Map<String, String>.from(j['sourceCovers'] as Map? ?? const {}));
        for (final raw in j['items'] as List) {
          final item = ExtItem.fromJson(raw as Map<String, dynamic>);
          shelf[item.key] = item;
        }
      } catch (_) {}
    }
    await _loadRepos(root);
    await _restorePending(root);
    notifyListeners();
  }

  Future<void> _loadRepos(Directory root) async {
    final file = File('${root.path}/repos.json');
    if (await file.exists()) {
      try {
        for (final raw in jsonDecode(await file.readAsString()) as List) {
          final m = raw as Map<String, dynamic>;
          repos.add((key: '${m['key']}', name: '${m['name']}', url: '${m['url']}'));
        }
        return;
      } catch (_) {
        repos.clear();
      }
    }
    // Lần đầu: không có kho nào, người dùng tự thêm.
    repos.addAll(kExtRepos);
    await _saveRepos();
  }

  Future<void> _saveRepos() async {
    final root = await _root();
    await File('${root.path}/repos.json').writeAsString(jsonEncode([
      for (final r in repos) {'key': r.key, 'name': r.name, 'url': r.url}
    ]));
  }

  /// Thêm kho từ link người dùng dán. Tải thử để chắc đó là danh sách tiện ích.
  Future<ExtRepo> addRepo(String input, {String name = ''}) async {
    final url = extRepoJsonUrl(input);
    if (url == null) {
      throw const ExtError(
          'Link chưa đúng. Dán link GitHub của kho hoặc link tệp plugin.json.');
    }
    if (repos.any((r) => r.url.toLowerCase() == url.toLowerCase())) {
      throw const ExtError('Kho này đã có rồi.');
    }
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(await _download(url))) as Map<String, dynamic>;
      if (j['data'] is! List) throw const FormatException();
    } on ExtError {
      rethrow;
    } catch (_) {
      throw const ExtError('Link này không phải danh sách tiện ích (plugin.json).');
    }
    final uri = Uri.parse(url);
    final seg = uri.pathSegments;
    var label = name.trim();
    if (label.isEmpty) {
      label = uri.host == 'raw.githubusercontent.com' && seg.length >= 2
          ? '${seg[0]}/${seg[1]}'
          : uri.host;
    }
    final repo = (
      key: 'u${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
      name: label,
      url: url,
    );
    repos.add(repo);
    await _saveRepos();
    notifyListeners();
    return repo;
  }

  /// Xóa kho: danh sách của kho biến mất khỏi màn hình. Tiện ích đã cài vẫn giữ.
  Future<void> removeRepo(String key) async {
    repos.removeWhere((r) => r.key == key);
    repoItems.remove(key);
    await _saveRepos();
    notifyListeners();
  }

  Future<void> saveShelf() async {
    final root = await _root();
    await File('${root.path}/shelf.json').writeAsString(jsonEncode({
      'fontSize': fontSize,
      'showAdult': showAdult,
      'reader': readerPrefs,
      'pinned': pinned.toList(),
      'shelfView': shelfView.storageKey,
      'broken': broken,
      'sourceGrid': sourceGrid,
      'sourceCovers': sourceCovers,
      'items': [
        for (final i in shelf.values)
          if (i.favorite || i.online) i.toJson(),
      ],
    }));
    shelfRevision.value++;
    notifyListeners();
  }

  // ------------------------------------------------ nguồn hết hạn, bản lưu

  /// Nguồn của truyện. Nếu mã nguồn cũ không còn (đổi kho, cài lại), tìm nguồn
  /// cùng tên thư mục ở kho khác; chỉ nhận khi chỉ có đúng một nguồn như vậy.
  ExtInfo? extOf(ExtItem i) {
    final direct = byId(i.extId);
    if (direct != null) return direct;
    final cut = i.extId.indexOf('_');
    if (cut <= 0 || i.extId.startsWith('local_')) return null;
    final tail = i.extId.substring(cut);
    ExtInfo? found;
    for (final e in installed) {
      final c = e.id.indexOf('_');
      if (c <= 0 || e.id.startsWith('local_') || e.id.substring(c) != tail) {
        continue;
      }
      if (found != null) return null;
      found = e;
    }
    return found;
  }

  /// Nguồn đã gỡ, đang bị đánh dấu lỗi, hoặc lần mở gần nhất bị mất link.
  bool isExpired(ExtItem i) {
    final ext = extOf(i);
    return ext == null || broken.containsKey(ext.id) || i.linkLost;
  }

  /// Ghi nhận mở truyện được hay mất link. Mất mạng thì không tính là mất link.
  Future<void> markLink(ExtItem item, {required bool lost}) async {
    if (!shelf.containsKey(item.key) || item.linkLost == lost) return;
    if (lost && !await ExtHealth(this).online()) return;
    item.linkLost = lost;
    await saveShelf();
  }

  int get savedShelfCount =>
      shelf.values.where((i) => i.favorite || i.online).length;

  /// Toàn bộ tủ truyện (kèm tiến độ) và danh sách kho, để lưu lên đám mây.
  Map<String, dynamic> shelfBackup() => {
        'app': 'booknew-ext-shelf',
        'version': 1,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'items': [
          for (final i in shelf.values)
            if (i.favorite || i.online) i.toJson(),
        ],
        'repos': [
          for (final r in repos) {'key': r.key, 'name': r.name, 'url': r.url}
        ],
      };

  /// Gộp bản lưu vào tủ hiện tại, không xóa gì: giữ tiến độ đọc xa hơn.
  Future<({int added, int updated, int repos})> mergeShelfBackup(
      Map<String, dynamic> data) async {
    if (data['app'] != 'booknew-ext-shelf') {
      throw const ExtError('Tệp này không phải bản lưu thư viện mở rộng.');
    }
    var added = 0, updated = 0, addedRepos = 0;
    for (final raw in data['items'] as List? ?? const []) {
      if (raw is! Map<String, dynamic>) continue;
      var remote = ExtItem.fromJson(raw);
      // Nguồn đã cài lại ở kho khác: đổi sang mã nguồn đang có.
      final ext = extOf(remote);
      if (ext != null && ext.id != remote.extId) {
        remote = ExtItem.fromJson({...remote.toJson(), 'extId': ext.id});
      }
      final local = shelf[remote.key];
      if (local == null) {
        shelf[remote.key] = remote;
        added++;
        continue;
      }
      var changed = false;
      void keep(bool cond, void Function() set) {
        if (cond) {
          set();
          changed = true;
        }
      }

      keep(remote.chapterIndex > local.chapterIndex,
          () => local.chapterIndex = remote.chapterIndex);
      keep(remote.chapterCount > local.chapterCount,
          () => local.chapterCount = remote.chapterCount);
      keep(remote.openedAt > local.openedAt,
          () => local.openedAt = remote.openedAt);
      keep(remote.favorite && !local.favorite, () => local.favorite = true);
      keep(remote.online && !local.online, () => local.online = true);
      keep(local.cover.isEmpty && remote.cover.isNotEmpty,
          () => local.cover = remote.cover);
      keep(local.author.isEmpty && remote.author.isNotEmpty,
          () => local.author = remote.author);
      keep(local.addedAt == 0 && remote.addedAt > 0,
          () => local.addedAt = remote.addedAt);
      if (changed) updated++;
    }
    for (final raw in data['repos'] as List? ?? const []) {
      if (raw is! Map<String, dynamic>) continue;
      final url = '${raw['url']}';
      if (extRepoJsonUrl(url) == null ||
          repos.any((r) => r.url.toLowerCase() == url.toLowerCase())) {
        continue;
      }
      var key = '${raw['key']}';
      if (key.isEmpty || key.contains('_') || repos.any((r) => r.key == key)) {
        key = 'u${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
      }
      repos.add((key: key, name: '${raw['name']}', url: url));
      addedRepos++;
    }
    if (addedRepos > 0) await _saveRepos();
    await saveShelf();
    return (added: added, updated: updated, repos: addedRepos);
  }

  /// Nguồn đã cài, mục ghim đứng trước.
  List<ExtInfo> get ordered => [
        ...installed.where((e) => pinned.contains(e.id)),
        ...installed.where((e) => !pinned.contains(e.id)),
      ];

  Future<void> togglePin(String id) async {
    if (!pinned.remove(id)) pinned.add(id);
    notifyListeners();
    await saveShelf();
  }

  Future<void> setSourceGrid(bool grid) async {
    sourceGrid = grid;
    notifyListeners();
    await saveShelf();
  }

  /// Đường dẫn ảnh bìa nguồn người dùng đã nhập; chưa nhập thì null.
  String? sourceCoverPath(String id) {
    final v = sourceCovers[id] ?? '';
    return v.startsWith('file:') ? '$_sourceCoverDir/${v.substring(5)}' : null;
  }

  /// Đổi bìa nguồn; [value] null là về mặc định. Ảnh nhập cũ được xóa.
  Future<void> setSourceCover(String id, String? value) async {
    final old = sourceCoverPath(id);
    if (value == null) {
      sourceCovers.remove(id);
    } else {
      sourceCovers[id] = value;
    }
    if (old != null && old != sourceCoverPath(id)) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
    await saveShelf();
  }

  /// Chép ảnh từ máy vào kho của app để làm bìa nguồn.
  Future<void> importSourceCover(String id, String path) async {
    await Directory(_sourceCoverDir).create(recursive: true);
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    // Tên có mốc thời gian để ảnh mới không bị bộ nhớ đệm của ảnh cũ che.
    final name = '${safe}_${DateTime.now().millisecondsSinceEpoch}';
    await File(path).copy('$_sourceCoverDir/$name');
    await setSourceCover(id, 'file:$name');
  }

  ExtInfo? byId(String id) {
    for (final e in installed) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Ảnh bìa đã lưu về máy; chưa có thì tải ngầm rồi báo vẽ lại.
  String? coverFile(ExtItem item) {
    final url = item.cover;
    final hit = _covers[url];
    if (hit != null) return hit;
    if (url.startsWith('http') && _coverTried.add(url)) {
      unawaited(fetchCover(url, byId(item.extId)?.source ?? ''));
    }
    return null;
  }

  Future<String?> fetchCover(String url, String referer) async {
    final hit = _covers[url];
    if (hit != null) return hit;
    if (!url.startsWith('http')) return null;
    try {
      final dir = Directory('${(await _root()).path}/covers');
      await dir.create(recursive: true);
      final file = File('${dir.path}/${_hashName(url)}.img');
      if (!await file.exists()) {
        await file.writeAsBytes(await _download(url, referer: referer));
      }
      _covers[url] = file.path;
      notifyListeners();
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Tải một trang truyện tranh về bộ nhớ tạm để nhận chữ.
  Future<File> fetchPage(String url, String referer) async {
    final dir =
        Directory('${(await getTemporaryDirectory()).path}/booknew_pages');
    await dir.create(recursive: true);
    final file = File('${dir.path}/${_hashName(url)}.img');
    if (!await file.exists()) {
      await file.writeAsBytes(
          await _download(url, referer: referer, limit: 20 * 1024 * 1024));
    }
    return file;
  }

  Future<Uint8List> _download(String url,
      {String referer = '', int limit = 6 * 1024 * 1024}) async {
    final uri = WdeHtmlScraper.validateSafePublicHttpUrl(url);
    final res = await _client
        .get(uri, headers: {
          // Nhiều trang chặn ảnh khi không có User-Agent của trình duyệt.
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36',
          'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
          if (referer.isNotEmpty) 'Referer': '$referer/',
        })
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw ExtError('Tải lỗi (HTTP ${res.statusCode})');
    if (res.bodyBytes.length > limit) throw const ExtError('Tệp quá lớn.');
    return res.bodyBytes;
  }

  // ------------------------------------------------------------- bộ nhớ đệm

  /// Giữ kết nối để không phải bắt tay lại với máy chủ ở mỗi ảnh.
  final http.Client _client = http.Client();
  Future<Directory>? _cacheDir;
  int _tmpSeq = 0;

  Future<Directory> _cacheRoot() => _cacheDir ??= () async {
        final dir = Directory(
            '${(await getTemporaryDirectory()).path}/booknew_ext');
        await dir.create(recursive: true);
        unawaited(_trimCache(dir));
        return dir;
      }();

  /// Bỏ tệp đệm cũ hơn 14 ngày cho khỏi phình bộ nhớ.
  Future<void> _trimCache(Directory dir) async {
    final limit = DateTime.now().subtract(const Duration(days: 14));
    try {
      await for (final f in dir.list()) {
        if (f is File && (await f.lastModified()).isBefore(limit)) {
          await f.delete();
        }
      }
    } catch (_) {}
  }

  /// Ghi qua tệp tạm để không bao giờ đọc phải tệp ghi dở.
  Future<void> _writeCache(File file, List<int> bytes) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.${_tmpSeq++}.tmp');
    await tmp.writeAsBytes(bytes);
    await tmp.rename(file.path);
  }

  Future<File> _coverFile(String url) async =>
      File('${(await _cacheRoot()).path}/${_hashName(url)}.img');

  /// Ảnh bìa: đã tải rồi thì đọc từ máy, chưa có mới tải.
  Future<Uint8List> coverBytes(String url, String referer) async {
    final file = await _coverFile(url);
    try {
      if (await file.exists()) return await file.readAsBytes();
    } catch (_) {}
    final bytes = await _download(url, referer: referer);
    try {
      await _writeCache(file, bytes);
    } catch (_) {}
    return bytes;
  }

  /// Bỏ ảnh đệm bị hỏng để lần sau tải lại.
  Future<void> dropCover(String url) async {
    try {
      await (await _coverFile(url)).delete();
    } catch (_) {}
  }

  Future<File> _savedFile(ExtInfo ext, String what) async {
    final key =
        '${ext.id}|${ext.version}|${jsonEncode(ext.userConfig)}|$what';
    return File('${(await _cacheRoot()).path}/${_hashName(key)}.json');
  }

  Future<Object?> _readSaved(ExtInfo ext, String what,
      {Duration maxAge = const Duration(days: 14)}) async {
    try {
      final file = await _savedFile(ext, what);
      if (!await file.exists()) return null;
      final age = DateTime.now().difference(await file.lastModified());
      if (age > maxAge) return null;
      final data = jsonDecode(await file.readAsString()) as Object?;
      // Mỗi lần mở lại thì tính hạn 14 ngày từ đầu: truyện không ai mở thì
      // tệp đệm tự bị dọn.
      try {
        await file.setLastModified(DateTime.now());
      } catch (_) {}
      return data;
    } catch (_) {
      return null;
    }
  }

  Future<void> _keep(ExtInfo ext, String what, Object? data) async {
    try {
      await _writeCache(
          await _savedFile(ext, what), utf8.encode(jsonEncode(data)));
    } catch (_) {}
  }

  /// Cài lại tiện ích thì script đổi, bỏ kết quả đã lưu.
  Future<void> _dropSaved() async {
    try {
      await for (final f in (await _cacheRoot()).list()) {
        if (f is File && f.path.endsWith('.json')) await f.delete();
      }
    } catch (_) {}
  }

  Future<void> loadRepo(String key, {bool force = false}) async {
    if (!force && repoItems.containsKey(key)) return;
    final repo = repos.firstWhere((r) => r.key == key);
    final j = jsonDecode(utf8.decode(await _download(repo.url))) as Map<String, dynamic>;
    final list = <ExtInfo>[];
    for (final raw in j['data'] as List) {
      final m = raw as Map<String, dynamic>;
      if (!_readableTypes.contains(m['type'])) continue;
      final path = '${m['path']}';
      final segments = Uri.tryParse(path)?.pathSegments ?? const <String>[];
      if (segments.length < 2) continue;
      final folder = segments[segments.length - 2].replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      list.add(ExtInfo.fromJson({
        ...m,
        'id': '${key}_$folder',
        'nsfw': m['tag'] == 'nsfw' ||
            m['nsfw'] == true ||
            _adultHint.hasMatch(
                '${m['name']} ${m['source']} ${m['description'] ?? ''}'),
        'zipUrl': path,
        'scripts': null,
        'config': null,
        'userConfig': null,
      }));
    }
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    repoItems[key] = list;
    notifyListeners();
  }

  /// Mở gói tiện ích VBook (.zip): plugin.json, src/*.js và icon.png. Nhận cả
  /// gói nén nguyên thư mục.
  ({Map<String, dynamic> manifest, Map<String, List<int>> scripts, List<int>? icon})
      _unpack(Uint8List bytes) {
    final entries = [
      for (final f in ZipDecoder().decodeBytes(bytes).files)
        if (f.isFile &&
            f.size <= 2 * 1024 * 1024 &&
            !f.name.startsWith('__MACOSX'))
          f,
    ];
    String? prefix;
    for (final f in entries) {
      if (f.name != 'plugin.json' && !f.name.endsWith('/plugin.json')) continue;
      final folder = f.name.substring(0, f.name.length - 'plugin.json'.length);
      if (prefix == null || folder.length < prefix.length) prefix = folder;
    }
    if (prefix == null) throw const ExtError('Gói tiện ích thiếu plugin.json.');

    Map<String, dynamic>? manifest;
    final scripts = <String, List<int>>{};
    List<int>? icon;
    for (final f in entries) {
      if (f.name == '${prefix}plugin.json') {
        manifest = jsonDecode(utf8.decode(f.content as List<int>))
            as Map<String, dynamic>;
      } else if (f.name.startsWith('${prefix}src/') && f.name.endsWith('.js')) {
        scripts[f.name.split('/').last] = f.content as List<int>;
      } else if (f.name == '${prefix}icon.png') {
        icon = f.content as List<int>;
      }
    }
    return (manifest: manifest!, scripts: scripts, icon: icon);
  }

  Map<String, dynamic> _metadata(Map<String, dynamic> manifest) {
    final meta = manifest['metadata'] as Map<String, dynamic>? ?? {};
    // Không giải mã gói được tác giả khóa riêng cho app của họ.
    if (meta['encrypt'] == true) {
      throw const ExtError('Tiện ích này bị mã hóa, chỉ chạy trên app VBook.');
    }
    return meta;
  }

  Future<void> install(ExtInfo info) async {
    final package = _unpack(await _download(info.zipUrl));
    final meta = _metadata(package.manifest);
    final full = ExtInfo.fromJson({
      ...info.toJson(),
      'version': meta['version'] ?? info.version,
      'nsfw': info.nsfw || meta['nsfw'] == true,
      'scripts': package.manifest['script'],
      'config': package.manifest['config'],
      'userConfig': byId(info.id)?.userConfig ?? <String, String>{},
    });
    await _save(full, package.scripts);
  }

  /// Cài tiện ích do người dùng tự làm từ tệp .zip trong máy.
  Future<ExtInfo> importLocal(Uint8List bytes) async {
    final package = _unpack(bytes);
    final meta = _metadata(package.manifest);
    final name = '${meta['name'] ?? ''}'.trim();
    final source = '${meta['source'] ?? ''}'.trim();
    if (name.isEmpty || source.isEmpty) {
      throw const ExtError('plugin.json thiếu "name" hoặc "source".');
    }
    final type = '${meta['type'] ?? 'novel'}';
    if (!_readableTypes.contains(type)) {
      throw ExtError('Chưa hỗ trợ loại tiện ích "$type".');
    }
    final script = package.manifest['script'];
    // Điều kiện này được ghi ở nút chấm than (ext_info_dialog.dart).
    if (script is! Map ||
        script['detail'] == null ||
        script['toc'] == null ||
        script['chap'] == null) {
      throw const ExtError('plugin.json thiếu script "detail", "toc" hoặc "chap".');
    }
    if (script['home'] == null &&
        script['genre'] == null &&
        script['search'] == null) {
      throw const ExtError('plugin.json cần "home", "genre" hoặc "search".');
    }
    for (final file in script.values) {
      if (!package.scripts.containsKey('$file'.split('/').last)) {
        throw ExtError('Gói thiếu tệp src/$file');
      }
    }
    // Nhập lại cùng tên và nguồn thì ghi đè bản cũ, giữ cài đặt.
    final id = 'local_${_hashName('$name|$source')}';
    final info = ExtInfo.fromJson({
      ...meta,
      'id': id,
      'name': name,
      'source': source,
      'type': type,
      'icon': '',
      'nsfw': meta['nsfw'] == true || _adultHint.hasMatch('$name $source'),
      'zipUrl': '',
      'scripts': script,
      'config': package.manifest['config'],
      'userConfig': byId(id)?.userConfig ?? <String, String>{},
    });
    return _save(info, package.scripts, icon: package.icon);
  }

  Future<ExtInfo> _save(ExtInfo info, Map<String, List<int>> scripts,
      {List<int>? icon}) async {
    final dir = Directory('${(await _root()).path}/${info.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    await Directory('${dir.path}/src').create(recursive: true);
    for (final e in scripts.entries) {
      await File('${dir.path}/src/${e.key}').writeAsBytes(e.value);
    }
    var saved = info;
    if (icon != null) {
      final file = File('${dir.path}/icon.png');
      await file.writeAsBytes(icon);
      saved = ExtInfo.fromJson({...info.toJson(), 'icon': file.path});
    }
    await File('${dir.path}/meta.json')
        .writeAsString(jsonEncode(saved.toJson()));
    installed
      ..removeWhere((e) => e.id == saved.id)
      ..add(saved)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    await _clearBroken(saved.id);
    await _dropSaved();
    return saved;
  }

  Future<void> saveConfig(ExtInfo ext) async {
    final dir = '${(await _root()).path}/${ext.id}';
    await File('$dir/meta.json').writeAsString(jsonEncode(ext.toJson()));
    await _clearBroken(ext.id);
  }

  Future<void> uninstall(ExtInfo ext) async {
    final dir = Directory('${(await _root()).path}/${ext.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    installed.removeWhere((e) => e.id == ext.id);
    if (sourceCovers.containsKey(ext.id)) await setSourceCover(ext.id, null);
    await _clearBroken(ext.id);
  }

  Future<void> _clearBroken(String id) async {
    if (broken.remove(id) != null) {
      await saveShelf();
    } else {
      notifyListeners();
    }
  }

  // -------------------------------------------------------------- quét lỗi

  /// Quét lần lượt mọi nguồn đã cài. Trả về false nếu mất mạng giữa chừng.
  Future<bool> checkSources() async {
    if (checking) return true;
    checking = true;
    _stopCheck = false;
    checkDone = 0;
    checkName = '';
    final list = ordered;
    checkTotal = list.length;
    notifyListeners();
    final health = ExtHealth(this);
    try {
      if (!await health.online()) return false;
      for (final ext in list) {
        if (_stopCheck) break;
        if (byId(ext.id) == null) continue;
        checkName = ext.name;
        notifyListeners();
        final problem = await health.check(ext, () => _stopCheck);
        if (_stopCheck) break;
        if (problem == null) {
          broken.remove(ext.id);
        } else {
          if (!await health.online()) return false;
          broken[ext.id] = problem;
        }
        checkDone++;
        await saveShelf();
      }
      return true;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  void stopCheck() {
    _stopCheck = true;
    notifyListeners();
  }

  bool get checkStopping => checking && _stopCheck;

  // ------------------------------------------------------------- chạy script

  Future<String> _source(String dir, String name, Set<String> seen) async {
    final safe = name.split('/').last;
    if (!seen.add(safe)) return '';
    final file = File('$dir/src/$safe');
    if (!await file.exists()) throw ExtError('Tiện ích thiếu tệp $safe');
    var code = await file.readAsString();
    final load = RegExp(r'''^[ \t]*load\(\s*['"]([^'"]+)['"]\s*\)\s*;?''', multiLine: true);
    for (var m = load.firstMatch(code); m != null; m = load.firstMatch(code)) {
      final inner = await _source(dir, m.group(1)!, seen);
      code = code.replaceRange(m.start, m.end, inner);
    }
    return code;
  }

  /// [stale] trả về true khi người dùng đã chuyển sang chỗ khác: yêu cầu đang
  /// xếp hàng sẽ được bỏ qua thay vì chạy rồi mới tới lượt yêu cầu mới.
  Future<Map<String, dynamic>> _run(ExtInfo ext, String script, List<String> args,
      {bool Function()? stale}) {
    // Nguồn có sẵn chạy bằng Dart, không xếp hàng sau các macro JavaScript.
    if (ext.id == ExtYoutube.id) {
      // Giống macro thường: mã khác 0 là lỗi, không được coi nội dung lỗi là dữ liệu
      // (trước đây thông báo lỗi bị lấy làm link âm thanh nên hiện "HTTP 404 youtube.com").
      return ExtYoutube.instance.run(script, args).then((r) {
        if (r['code'] != 0) throw ExtError('${r['data'] ?? 'YouTube báo lỗi.'}');
        return r;
      });
    }
    final next = _runQueue.then((_) async {
      if (stale?.call() == true) throw const ExtError('Đã bỏ qua.');
      final dir = '${(await _root()).path}/${ext.id}';
      final code = await _source(dir, script, {});
      final config = <String, String>{
        for (final e in ext.config.entries)
          if (e.value is Map) e.key: '${ext.userConfig[e.key] ?? (e.value as Map)['default'] ?? ''}',
      };
      _runtime ??= await rootBundle.loadString('assets/ext_runtime.js');
      final raw = await _channel.invokeMethod<String>('run', {
        'extId': ext.id,
        'source': config['DOMAIN']?.isNotEmpty == true ? config['DOMAIN'] : ext.source,
        'runtime': _runtime,
        'script': '__run(${jsonEncode(code)},${jsonEncode(args)},${jsonEncode(config)})',
      });
      final result = jsonDecode(raw ?? '{}') as Map<String, dynamic>;
      if (result['code'] != 0) throw ExtError('${result['data'] ?? 'Tiện ích báo lỗi.'}');
      return result;
    });
    _runQueue = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Gửi trước yêu cầu cho các trang sắp đọc hoặc sắp tải: tối đa
  /// [ExtInfo.threads] trang cùng lúc, cách nhau [ExtInfo.delayMs]. Khi tiện
  /// ích chạy tới trang đó thì dùng luôn phản hồi đã có.
  Future<void> prefetch(ExtInfo ext, List<String> urls,
      {bool Function()? stop}) async {
    if (ext.threads < 2) return;
    final domain = ext.userConfig['DOMAIN'] ?? '';
    final running = <Future<void>>{};
    for (final url in urls) {
      while (running.length >= ext.threads) {
        await Future.any(running);
      }
      if (stop?.call() == true) break;
      late final Future<void> task;
      task = _channel
          .invokeMethod<void>('prefetch', {
            'url': url,
            'source': domain.isNotEmpty ? domain : ext.source,
          })
          // Tải trước hỏng thì thôi, lúc chạy tiện ích sẽ tải lại.
          .catchError((Object _) {})
          .whenComplete(() => running.remove(task));
      running.add(task);
      await Future<void>.delayed(Duration(milliseconds: ext.delayMs));
    }
    await Future.wait(running.toList());
  }

  String _script(ExtInfo ext, String key) {
    final name = ext.scripts[key];
    if (name == null) throw ExtError('Tiện ích không có chức năng "$key".');
    return '$name';
  }

  Future<List<ExtTab>> tabs(ExtInfo ext, String key) async {
    final r = await _run(ext, _script(ext, key), const []);
    final tabs = _tabList(r['data']);
    if (tabs.isNotEmpty) unawaited(_keep(ext, 'tabs|$key', r['data']));
    return tabs;
  }

  List<ExtTab> _tabList(Object? data) => [
        if (data is List)
          for (final t in data.whereType<Map>())
            ExtTab('${t['title']}', '${t['input']}', '${t['script']}'),
      ];

  /// Danh mục đã lấy trong một ngày gần đây.
  Future<List<ExtTab>?> savedTabs(ExtInfo ext, String key) async {
    final tabs = _tabList(await _readSaved(ext, 'tabs|$key',
        maxAge: const Duration(days: 1)));
    return tabs.isEmpty ? null : tabs;
  }

  ({List<ExtItem> items, String next}) _page(ExtInfo ext, Map<String, dynamic> r) {
    final items = <ExtItem>[];
    for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
      final host = '${m['host'] ?? ext.source}';
      final url = joinExtUrl('${m['link'] ?? ''}', host);
      if (url.isEmpty) continue;
      items.add(shelf['${ext.id}|$url'] ??
          ExtItem(
            extId: ext.id,
            url: url,
            title: '${m['name'] ?? ''}'.trim(),
            cover: joinExtUrl('${m['cover'] ?? ''}', host),
            author: '${m['description'] ?? ''}'.trim(),
          ));
    }
    return (items: items, next: '${r['data2'] ?? ''}');
  }

  Future<({List<ExtItem> items, String next})> list(
      ExtInfo ext, ExtTab tab, String page,
      {bool Function()? stale}) async {
    final r = await _run(ext, tab.script, [tab.input, page], stale: stale);
    if (page.isEmpty && (r['data'] as List? ?? []).isNotEmpty) {
      unawaited(_keep(ext, 'list|${tab.script}|${tab.input}', r));
    }
    return _page(ext, r);
  }

  /// Trang đầu của danh mục ở lần xem trước, để hiện ngay trong lúc tải lại.
  Future<({List<ExtItem> items, String next})?> savedList(
      ExtInfo ext, ExtTab tab) async {
    final r = await _readSaved(ext, 'list|${tab.script}|${tab.input}');
    return r is Map<String, dynamic> ? _page(ext, r) : null;
  }

  Future<({List<ExtItem> items, String next})> search(
          ExtInfo ext, String key, String page,
          {bool Function()? stale}) async =>
      _page(ext,
          await _run(ext, _script(ext, 'search'), [key, page], stale: stale));

  Future<void> detail(ExtInfo ext, ExtItem item,
      {bool Function()? stale}) async {
    final r =
        await _run(ext, _script(ext, 'detail'), [item.url], stale: stale);
    final d = r['data'] as Map<String, dynamic>? ?? {};
    _applyDetail(ext, item, d);
    if (d.isNotEmpty) unawaited(_keep(ext, 'detail|${item.url}', d));
  }

  /// Điền lại thông tin truyện đã lấy ở lần xem trước.
  Future<void> applySavedDetail(ExtInfo ext, ExtItem item) async {
    final d = await _readSaved(ext, 'detail|${item.url}');
    if (d is Map<String, dynamic>) _applyDetail(ext, item, d);
  }

  Future<List<ExtChapter>?> savedToc(ExtInfo ext, ExtItem item) async {
    final data = await _readSaved(ext, 'toc|${item.url}');
    if (data is! List || data.isEmpty) return null;
    return [
      for (final c in data.whereType<List>()) ExtChapter('${c[0]}', '${c[1]}'),
    ];
  }

  void _applyDetail(ExtInfo ext, ExtItem item, Map<String, dynamic> d) {
    final host = '${d['host'] ?? ext.source}';
    String pick(String key, String old) {
      final v = '${d[key] ?? ''}'.trim();
      return v.isEmpty ? old : v;
    }

    if (!item.titleLocked) item.title = pick('name', item.title);
    item.author = pick('author', item.author);
    item.cover = joinExtUrl(pick('cover', item.cover), host);
    item.description = extParagraphs('${d['description'] ?? ''}').join('\n');
  }

  final Map<String, ExtTocLoader> _loaders = {};

  /// Bộ tải mục lục dần của một truyện; mở lại truyện đang tải dở thì dùng tiếp.
  ExtTocLoader loaderFor(ExtInfo ext, ExtItem item) =>
      _loaders.putIfAbsent(item.key, () => ExtTocLoader(this, ext, item));

  Future<List<ExtChapter>> toc(ExtInfo ext, ExtItem item,
      {void Function(int page, int pages, int found)? onPage,
      void Function(List<ExtChapter> partial)? onPartial,
      bool Function()? stop,
      bool ahead = false}) async {
    var pages = [item.url];
    if (ext.scripts['page'] != null) {
      final r = await _run(ext, _script(ext, 'page'), [item.url]);
      pages = [for (final p in r['data'] as List? ?? []) '$p'];
    }
    final out = <ExtChapter>[];
    final seen = <String>{};
    var cut = false;
    for (var i = 0; i < pages.length; i++) {
      if (stop?.call() == true) {
        cut = true;
        break;
      }
      // Mục lục nhiều trang: gửi trước từng đợt như lúc tải chương.
      if (ahead && ext.threads > 1 && i > 0 && (i - 1) % ext.threads == 0) {
        await prefetch(
            ext, pages.sublist(i, math.min(pages.length, i + ext.threads)),
            stop: stop);
      }
      final r = await _run(ext, _script(ext, 'toc'), [pages[i]]);
      for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
        final url = joinExtUrl('${m['url'] ?? ''}', '${m['host'] ?? ext.source}');
        if (url.isNotEmpty && seen.add(url)) out.add(ExtChapter('${m['name'] ?? ''}'.trim(), url));
      }
      onPage?.call(i + 1, pages.length, out.length);
      onPartial?.call(List<ExtChapter>.of(out));
    }
    if (!cut && out.isNotEmpty) {
      unawaited(_keep(ext, 'toc|${item.url}', [
        for (final c in out) [c.title, c.url],
      ]));
    }
    return out;
  }

  Future<List<String>> chapterText(ExtInfo ext, ExtChapter chapter) async {
    final r = await _run(ext, _script(ext, 'chap'), [chapter.url]);
    final lines = extParagraphs('${r['data'] ?? ''}');
    if (lines.isEmpty) throw const ExtError('Chương trống hoặc bị khóa.');
    return lines;
  }

  /// Link âm thanh của một chương sách nói (chuỗi, hoặc danh sách/đối tượng có link).
  Future<String> chapterAudioUrl(ExtInfo ext, ExtChapter chapter) async {
    final r = await _run(ext, _script(ext, 'chap'), [chapter.url]);
    final d = r['data'];
    String url = '';
    if (d is List && d.isNotEmpty) {
      final e = d.first;
      url = e is Map ? '${e['link'] ?? e['url'] ?? ''}' : '$e';
    } else if (d is Map) {
      url = '${d['link'] ?? d['url'] ?? ''}';
    } else {
      url = '${d ?? ''}'.trim();
    }
    if (url.isEmpty) throw const ExtError('Không lấy được link âm thanh.');
    // Một số nguồn (Kênh Sách Nói) còn trả link máy chủ cũ đã ngừng: đổi sang máy chủ mới.
    return ExtLinkFix.apply(joinExtUrl(url, ext.source));
  }

  Future<List<String>> chapterImages(ExtInfo ext, ExtChapter chapter) async {
    final r = await _run(ext, _script(ext, 'chap'), [chapter.url]);
    final data = r['data'];
    final images = <String>[];
    if (data is List) {
      for (final e in data) {
        final url = e is Map ? '${e['link'] ?? e['url'] ?? ''}' : '$e';
        if (url.isNotEmpty) images.add(joinExtUrl(url, ext.source));
      }
    } else {
      final doc = html_parser.parseFragment('${data ?? ''}');
      for (final img in doc.querySelectorAll('img')) {
        final url = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
        if (url.isNotEmpty) images.add(joinExtUrl(url, ext.source));
      }
    }
    if (images.isEmpty) throw const ExtError('Không lấy được ảnh chương.');
    return images;
  }

  // ------------------------------------------------------------- tải về Thư viện

  /// Mở một lượt tải. [known] là mục lục trang truyện đã lấy sẵn.
  void startScan(ExtInfo ext, ExtItem item, LibraryController library,
      {List<ExtChapter>? known}) {
    final old = job;
    if (old != null && old.phase != ExtJobPhase.failed) {
      if (old.key == item.key) {
        old.library = library;
        return;
      }
      if (old.busy) throw const ExtError('Đang tải một truyện khác.');
      if (old.phase == ExtJobPhase.done) {
        throw const ExtError(
            'Truyện tải trước chưa lưu. Lưu hoặc bỏ nó đã (thanh phía trên).');
      }
    }
    final next = job = ExtJob(ext, item, library);
    if (known != null && known.isNotEmpty) {
      _ready(next, known);
    } else {
      unawaited(_scan(next));
    }
  }

  void rescan() {
    final j = job;
    if (j != null && !j.busy && j.phase != ExtJobPhase.done) unawaited(_scan(j));
  }

  void _ready(ExtJob j, List<ExtChapter> list) {
    j
      ..toc = list
      ..phase = ExtJobPhase.choose
      ..done = 0
      ..total = list.length
      ..message = 'Quét xong: ${list.length} chương';
    notifyListeners();
  }

  void _release() => BackgroundKeeper.set('ext', job?.busy == true);

  Future<void> _scan(ExtJob j) async {
    j
      ..phase = ExtJobPhase.scanning
      ..done = 0
      ..total = 0
      ..message = 'Đang quét mục lục…';
    BackgroundKeeper.set('ext', true);
    notifyListeners();
    try {
      final list = await toc(j.ext, j.item, ahead: true, stop: () => job != j,
          onPage: (page, pages, found) {
        if (job != j) return;
        j
          ..done = page
          ..total = pages
          ..message = 'Đang quét trang $page/$pages · $found chương';
        notifyListeners();
      });
      if (job != j) return;
      if (list.isEmpty) throw const ExtError('Không có mục lục.');
      _ready(j, list);
    } catch (e) {
      if (job != j) return;
      j
        ..phase = ExtJobPhase.failed
        ..message = 'Không quét được: $e';
      notifyListeners();
    } finally {
      _release();
    }
  }

  /// Tải các chương từ [first] đến [last] (tính từ 0, gồm cả hai đầu).
  Future<void> startDownload(int first, int last) async {
    final j = job;
    if (j == null || j.phase != ExtJobPhase.choose) return;
    final list = j.toc.sublist(first, last + 1);
    j
      ..phase = ExtJobPhase.downloading
      ..cancelled = false
      ..done = 0
      ..failed = 0
      ..missing = 0
      ..total = list.length
      ..message = 'Đang tải 0/${list.length}';
    j.chapters.clear();
    BackgroundKeeper.set('ext', true);
    notifyListeners();
    final delay = j.ext.delayMs;
    final threads = j.ext.threads;
    String? problem;
    var streak = 0;
    if (j.ext.isComic) {
      // Mỗi lúc chỉ có một lượt tải nên dọn sạch ảnh cũ.
      final pages = Directory('${(await _root()).path}/job_pages');
      if (await pages.exists()) await pages.delete(recursive: true);
      final dir = Directory(
          '${pages.path}/${DateTime.now().millisecondsSinceEpoch}');
      await dir.create(recursive: true);
      j.dir = dir.path;
    }
    for (final (number, chapter) in list.indexed) {
      if (j.cancelled || job != j) break;
      j.message = 'Đang tải ${j.done + 1}/${j.total}';
      notifyListeners();
      // Mỗi đợt gửi trước yêu cầu cho vài chương kế tiếp.
      if (number % threads == 0) {
        await prefetch(
            j.ext,
            [
              for (final c in list.skip(number).take(threads)) c.url,
            ],
            stop: () => j.cancelled || job != j);
        if (j.cancelled || job != j) break;
      }
      try {
        j.chapters.add(j.ext.isComic
            // Truyện tranh: "đoạn văn" của chương là tên các tệp ảnh.
            ? await _comicChapter(j, chapter, number)
            : LibraryChapterContent(
                index: j.chapters.length,
                title: chapter.title,
                paragraphs: await chapterText(j.ext, chapter)));
        streak = 0;
      } catch (e) {
        if (j.cancelled || job != j) break;
        problem = '$e';
        j.failed++;
        // Lỗi liên tiếp thì dừng, không cố gọi tiếp trang đang từ chối.
        if (++streak >= 3) break;
      }
      j.done++;
      notifyListeners();
      await Future<void>.delayed(Duration(milliseconds: delay));
    }
    if (job != j) {
      _release();
      return;
    }
    if (j.chapters.isEmpty) {
      if (j.cancelled) {
        job = null;
      } else {
        j
          ..phase = ExtJobPhase.failed
          ..message = 'Không tải được: ${problem ?? 'chưa có chương nào'}';
      }
    } else {
      j
        ..phase = ExtJobPhase.done
        ..message = [
          'Đã tải ${j.chapters.length}/${j.total} chương',
          if (j.failed > 0) '${j.failed} chương lỗi',
          if (j.missing > 0) 'thiếu ${j.missing} trang ảnh',
          if (streak >= 3) 'dừng vì lỗi: $problem',
        ].join(' · ');
      try {
        await _savePending(j);
      } catch (_) {}
    }
    _release();
    notifyListeners();
  }

  Future<LibraryChapterContent> _comicChapter(
      ExtJob j, ExtChapter chapter, int number) async {
    final urls = await chapterImages(j.ext, chapter);
    final names = <String>[];
    var missing = 0;
    // Số ảnh tải cùng lúc theo cài đặt của nguồn.
    final threads = j.ext.threads;
    for (var start = 0; start < urls.length; start += threads) {
      if (j.cancelled || job != j) throw const ExtError('Đã dừng.');
      j.message =
          'Đang tải ${j.done + 1}/${j.total} · trang ${start + 1}/${urls.length}';
      notifyListeners();
      final batch = await Future.wait([
        for (var p = start; p < math.min(start + threads, urls.length); p++)
          _comicPage(
              j,
              urls[p],
              '${'$number'.padLeft(5, '0')}_${'$p'.padLeft(4, '0')}'),
      ]);
      for (final name in batch) {
        if (name == null) {
          missing++;
        } else {
          names.add(name);
        }
      }
      await Future<void>.delayed(Duration(milliseconds: j.ext.delayMs));
    }
    if (names.isEmpty) throw const ExtError('Không tải được trang ảnh nào.');
    j.missing += missing;
    return LibraryChapterContent(
        index: j.chapters.length, title: chapter.title, paragraphs: names);
  }

  /// Tải một trang (thử hai lần), trả về tên tệp hoặc null.
  Future<String?> _comicPage(ExtJob j, String url, String stem) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final bytes = await _download(url,
            referer: j.ext.source, limit: 20 * 1024 * 1024);
        final type = _imageType(bytes);
        if (type == null || job != j) continue;
        await File('${j.dir}/$stem.$type').writeAsBytes(bytes);
        return '$stem.$type';
      } catch (_) {}
    }
    return null;
  }

  /// Nhận ra ảnh qua mấy byte đầu; trang báo lỗi dạng HTML sẽ bị loại.
  String? _imageType(Uint8List b) {
    if (b.length < 12) return null;
    if (b[0] == 0xFF && b[1] == 0xD8) return 'jpg';
    if (b[0] == 0x89 && b[1] == 0x50) return 'png';
    if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'gif';
    if (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) {
      return 'webp';
    }
    if (b[0] == 0x42 && b[1] == 0x4D) return 'bmp';
    return null;
  }

  Future<void> _dropPages(ExtJob? j) async {
    if (j == null || j.dir.isEmpty) return;
    try {
      final dir = Directory(j.dir);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Dừng tải nhưng giữ các chương đã có để lưu.
  void stopDownload() {
    final j = job;
    if (j == null || j.phase != ExtJobPhase.downloading) return;
    j
      ..cancelled = true
      ..message = 'Đang dừng…';
    notifyListeners();
  }

  /// Bỏ hẳn lượt tải (hủy quét, hủy tải hoặc không lưu).
  Future<void> discardJob() async {
    final old = job;
    job = null;
    _release();
    notifyListeners();
    await _deletePending();
    await _dropPages(old);
  }

  Future<File> _pendingFile() async =>
      File('${(await _root()).path}/pending.json');

  // Truyện tải xong mà chưa bấm Lưu vẫn còn sau khi tắt app.
  Future<void> _savePending(ExtJob j) async {
    await (await _pendingFile()).writeAsString(jsonEncode({
      'ext': j.ext.toJson(),
      'item': j.item.toJson(),
      'total': j.total,
      // Chỉ lưu tên thư mục vì đường dẫn gốc của app có thể đổi.
      if (j.dir.isNotEmpty) 'dir': j.dir.split('/').last,
      'chapters': [for (final c in j.chapters) c.toJson()],
    }));
  }

  Future<void> _deletePending() async {
    final file = await _pendingFile();
    if (await file.exists()) await file.delete();
  }

  Future<void> _restorePending(Directory root) async {
    final file = File('${root.path}/pending.json');
    if (job != null || !await file.exists()) return;
    try {
      final m = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final j = ExtJob(ExtInfo.fromJson(m['ext'] as Map<String, dynamic>),
          ExtItem.fromJson(m['item'] as Map<String, dynamic>));
      j.chapters.addAll([
        for (final c in m['chapters'] as List)
          LibraryChapterContent.fromJson(c as Map<String, dynamic>),
      ]);
      if (m['dir'] != null) j.dir = '${root.path}/job_pages/${m['dir']}';
      j
        ..phase = ExtJobPhase.done
        ..total = (m['total'] as num?)?.toInt() ?? j.chapters.length
        ..message = 'Đã tải ${j.chapters.length} chương, chưa lưu';
      job = j;
    } catch (_) {}
  }

  /// Gói ảnh đã tải thành CBZ, kèm mục lục để trình đọc nhảy chương.
  Future<File> _packComic(ExtJob j) async {
    final toc = <Map<String, Object>>[];
    var page = 0;
    for (final c in j.chapters) {
      toc.add({'title': c.title, 'page': page});
      page += c.paragraphs.length;
    }
    final index = File('${j.dir}/chapters.json');
    await index.writeAsString(jsonEncode(toc));
    final cbz = File(
        '${(await _root()).path}/ext_${DateTime.now().millisecondsSinceEpoch}.cbz');
    // Ảnh đã nén sẵn nên chỉ gom lại, không nén thêm.
    final zip = ZipFileEncoder()..create(cbz.path, level: 0);
    await zip.addFile(index);
    for (final c in j.chapters) {
      for (final file in c.paragraphs) {
        await zip.addFile(File('${j.dir}/$file'));
      }
    }
    await zip.close();
    return cbz;
  }

  /// Đóng EPUB hoặc CBZ và đưa truyện đã tải vào Thư viện chính.
  Future<void> saveJob(
    LibraryController library, {
    required String title,
    required String author,
    required String genre,
    required BookReadingStatus status,
    String? coverPath,
    BookCoverTemplate? template,
    int? accentArgb,
  }) async {
    final j = job;
    if (j == null || j.phase != ExtJobPhase.done || j.saving) return;
    j.saving = true;
    final before = j.message;
    j.message = 'Đang lưu vào Thư viện…';
    notifyListeners();
    try {
      final root = await _root();
      final name = title.trim().isEmpty ? j.item.title : title.trim();
      if (j.ext.isComic) {
        final cbz = await _packComic(j);
        await library.importDownloadedComic(
          title: name,
          author: author,
          genre: genre,
          status: status,
          file: cbz,
          chapterTitles: [for (final c in j.chapters) c.title],
          coverPath: coverPath ??
              (template == null
                  ? '${j.dir}/${j.chapters.first.paragraphs.first}'
                  : null),
          coverTemplateKey: template?.keyName,
          coverAccentArgb: accentArgb,
        );
        await discardJob();
        return;
      }
      final epub =
          File('${root.path}/ext_${DateTime.now().millisecondsSinceEpoch}.epub');
      await CleanbookPipeline().buildCleanEpubFile(
        targetFile: epub,
        metadata: CleanbookMetadata(title: name, author: author, genre: genre),
        chapters: [
          for (final c in j.chapters)
            ManualChapterContent(
              index: c.index,
              title: c.title,
              originalParagraphs: c.paragraphs,
              currentParagraphs: c.paragraphs,
            ),
        ],
      );
      final book = await library.importCleanedBookFromCleanbook(
        title: name,
        author: author,
        genre: genre,
        chapters: List.of(j.chapters),
        sourceFilePath: epub.path,
        coverPath: coverPath,
        coverTemplateKey: template?.keyName,
        coverAccentArgb: accentArgb,
        fileSizeBytes: await epub.length(),
      );
      if (status != BookReadingStatus.reading) {
        await library.updateBookMetadataAndCover(
          bookId: book.id,
          title: book.title,
          author: book.author,
          genre: book.genre,
          readingStatus: status,
          template: template,
          coverAccentArgb: accentArgb,
        );
      }
      await discardJob();
    } catch (_) {
      j.message = before;
      notifyListeners();
      rethrow;
    } finally {
      j.saving = false;
    }
  }
}

/// Mục lục tải dần theo từng đợt (mỗi lần vài chục chương), thay vì tải cả
/// bộ mới cho xem. Tải đủ rồi mới lưu bản đầy đủ để dùng lại.
class ExtTocLoader {
  ExtTocLoader(this._store, this.ext, this.item);

  final ExtStore _store;
  final ExtInfo ext;
  final ExtItem item;
  final List<ExtChapter> chapters = [];
  /// Tăng mỗi khi tải thêm được một trang mục lục.
  final ValueNotifier<int> count = ValueNotifier<int>(0);
  final Set<String> _seen = {};
  bool _background = false;
  List<String>? _pages;
  int _next = 0;
  bool done = false;
  Future<void> _chain = Future.value();

  /// Tải thêm cho tới khi có ít nhất [count] chương (hoặc hết mục lục).
  Future<void> loadUntil(int count, {bool Function()? stop}) {
    final run = _chain.then((_) => _loadUntil(count, stop));
    _chain = run.catchError((_) {});
    return run;
  }

  Future<void> loadAll({bool Function()? stop}) =>
      loadUntil(1 << 30, stop: stop);

  /// Tải ngầm nốt phần còn lại, từng trang một để việc khác (đọc, bấm sang
  /// chương mới) chen vào được. Chạy tiếp cả khi đã thoát khỏi trang truyện.
  Future<void> loadRestInBackground() async {
    if (_background || done) return;
    _background = true;
    try {
      while (!done) {
        await loadUntil(chapters.length + 1);
      }
    } catch (_) {
      // Lỗi mạng: dừng ngầm, lần sau vào sẽ tải tiếp.
    } finally {
      _background = false;
      if (done) _store._loaders.remove(item.key);
    }
  }

  Future<void> _loadUntil(int want, bool Function()? stop) async {
    if (_pages == null) {
      var pages = [item.url];
      if (ext.scripts['page'] != null) {
        final r = await _store._run(ext, _store._script(ext, 'page'), [item.url]);
        pages = [for (final p in r['data'] as List? ?? []) '$p'];
      }
      _pages = pages;
    }
    final pages = _pages!;
    while (!done && chapters.length < want) {
      if (stop?.call() == true) return;
      if (_next >= pages.length) {
        done = true;
        break;
      }
      final r = await _store._run(ext, _store._script(ext, 'toc'), [pages[_next]]);
      for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
        final url = joinExtUrl('${m['url'] ?? ''}', '${m['host'] ?? ext.source}');
        if (url.isNotEmpty && _seen.add(url)) {
          chapters.add(ExtChapter('${m['name'] ?? ''}'.trim(), url));
        }
      }
      _next++;
      if (_next >= pages.length) done = true;
      count.value = chapters.length;
    }
    if (done && chapters.isNotEmpty) {
      unawaited(_store._keep(ext, 'toc|${item.url}', [
        for (final c in chapters) [c.title, c.url],
      ]));
    }
  }
}
