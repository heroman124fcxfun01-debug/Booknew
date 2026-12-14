import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../cleanbook/data/cleanbook_pipeline.dart';
import '../cleanbook/models/cleanbook_models.dart';
import '../library/models/library_models.dart';
import '../library/state/library_controller.dart';
import '../../services/background_keeper.dart';
import '../wde/data/wde_html_scraper.dart';

/// Hai kho tiện ích VBook có sẵn.
const kExtRepos = <({String key, String name, String url})>[
  (
    key: 'datbi',
    name: 'dat-bi/ext-vbook',
    url: 'https://raw.githubusercontent.com/dat-bi/ext-vbook/main/plugin.json',
  ),
  (
    key: 'darkrai',
    name: 'Darkrai9x/vbook-extensions',
    url: 'https://raw.githubusercontent.com/Darkrai9x/vbook-extensions/master/plugin.json',
  ),
];

const _readableTypes = {'novel', 'chinese_novel', 'comic'};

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
      );
}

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

class ExtDownload {
  ExtDownload(this.key, this.title);
  final String key;
  final String title;
  int done = 0;
  int total = 0;
  bool cancelled = false;
  bool running = true;
  String message = 'Đang lấy mục lục…';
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

class ExtStore extends ChangeNotifier {
  ExtStore._();
  static final ExtStore instance = ExtStore._();

  static const _channel = MethodChannel('booknew/ext');

  final List<ExtInfo> installed = [];
  final Map<String, List<ExtInfo>> repoItems = {};
  final Map<String, ExtItem> shelf = {};
  double fontSize = 20;
  bool showAdult = false;
  ExtDownload? download;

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
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      final meta = File('${entry.path}/meta.json');
      if (!await meta.exists()) continue;
      try {
        installed.add(ExtInfo.fromJson(jsonDecode(await meta.readAsString()) as Map<String, dynamic>));
      } catch (_) {}
    }
    installed.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final file = File('${root.path}/shelf.json');
    if (await file.exists()) {
      try {
        final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        fontSize = (j['fontSize'] as num?)?.toDouble() ?? 20;
        showAdult = j['showAdult'] == true;
        for (final raw in j['items'] as List) {
          final item = ExtItem.fromJson(raw as Map<String, dynamic>);
          shelf[item.key] = item;
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> saveShelf() async {
    final root = await _root();
    await File('${root.path}/shelf.json').writeAsString(jsonEncode({
      'fontSize': fontSize,
      'showAdult': showAdult,
      'items': [
        for (final i in shelf.values)
          if (i.favorite || i.online) i.toJson(),
      ],
    }));
    notifyListeners();
  }

  ExtInfo? byId(String id) {
    for (final e in installed) {
      if (e.id == id) return e;
    }
    return null;
  }

  Future<Uint8List> _download(String url) async {
    final uri = WdeHtmlScraper.validateSafePublicHttpUrl(url);
    final res = await http.get(uri).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw ExtError('Tải lỗi (HTTP ${res.statusCode})');
    if (res.bodyBytes.length > 6 * 1024 * 1024) throw const ExtError('Tệp quá lớn.');
    return res.bodyBytes;
  }

  Future<void> loadRepo(String key, {bool force = false}) async {
    if (!force && repoItems.containsKey(key)) return;
    final repo = kExtRepos.firstWhere((r) => r.key == key);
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
        'nsfw': m['tag'] == 'nsfw' || m['nsfw'] == true,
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

  Future<void> install(ExtInfo info) async {
    final zip = ZipDecoder().decodeBytes(await _download(info.zipUrl));
    final files = <String, List<int>>{};
    Map<String, dynamic>? manifest;
    for (final f in zip.files) {
      if (!f.isFile || f.size > 2 * 1024 * 1024) continue;
      if (f.name == 'plugin.json') {
        manifest = jsonDecode(utf8.decode(f.content as List<int>)) as Map<String, dynamic>;
      } else if (f.name.startsWith('src/') && f.name.endsWith('.js')) {
        files[f.name.split('/').last] = f.content as List<int>;
      }
    }
    if (manifest == null) throw const ExtError('Gói tiện ích thiếu plugin.json.');
    final meta = manifest['metadata'] as Map<String, dynamic>? ?? {};
    // Không giải mã gói được tác giả khóa riêng cho app của họ.
    if (meta['encrypt'] == true) {
      throw const ExtError('Tiện ích này bị mã hóa, chỉ chạy trên app VBook.');
    }
    final full = ExtInfo.fromJson({
      ...info.toJson(),
      'version': meta['version'] ?? info.version,
      'nsfw': info.nsfw || meta['nsfw'] == true,
      'scripts': manifest['script'],
      'config': manifest['config'],
      'userConfig': byId(info.id)?.userConfig ?? <String, String>{},
    });
    final dir = Directory('${(await _root()).path}/${full.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    await Directory('${dir.path}/src').create(recursive: true);
    for (final e in files.entries) {
      await File('${dir.path}/src/${e.key}').writeAsBytes(e.value);
    }
    await File('${dir.path}/meta.json').writeAsString(jsonEncode(full.toJson()));
    installed
      ..removeWhere((e) => e.id == full.id)
      ..add(full)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  Future<void> saveConfig(ExtInfo ext) async {
    final dir = '${(await _root()).path}/${ext.id}';
    await File('$dir/meta.json').writeAsString(jsonEncode(ext.toJson()));
  }

  Future<void> uninstall(ExtInfo ext) async {
    final dir = Directory('${(await _root()).path}/${ext.id}');
    if (await dir.exists()) await dir.delete(recursive: true);
    installed.removeWhere((e) => e.id == ext.id);
    notifyListeners();
  }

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

  Future<Map<String, dynamic>> _run(ExtInfo ext, String script, List<String> args) {
    final next = _runQueue.then((_) async {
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

  String _script(ExtInfo ext, String key) {
    final name = ext.scripts[key];
    if (name == null) throw ExtError('Tiện ích không có chức năng "$key".');
    return '$name';
  }

  Future<List<ExtTab>> tabs(ExtInfo ext, String key) async {
    final r = await _run(ext, _script(ext, key), const []);
    return [
      for (final t in (r['data'] as List? ?? []).whereType<Map>())
        ExtTab('${t['title']}', '${t['input']}', '${t['script']}'),
    ];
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

  Future<({List<ExtItem> items, String next})> list(ExtInfo ext, ExtTab tab, String page) async =>
      _page(ext, await _run(ext, tab.script, [tab.input, page]));

  Future<({List<ExtItem> items, String next})> search(ExtInfo ext, String key, String page) async =>
      _page(ext, await _run(ext, _script(ext, 'search'), [key, page]));

  Future<void> detail(ExtInfo ext, ExtItem item) async {
    final r = await _run(ext, _script(ext, 'detail'), [item.url]);
    final d = r['data'] as Map<String, dynamic>? ?? {};
    final host = '${d['host'] ?? ext.source}';
    String pick(String key, String old) {
      final v = '${d[key] ?? ''}'.trim();
      return v.isEmpty ? old : v;
    }

    item.title = pick('name', item.title);
    item.author = pick('author', item.author);
    item.cover = joinExtUrl(pick('cover', item.cover), host);
    item.description = extParagraphs('${d['description'] ?? ''}').join('\n');
  }

  Future<List<ExtChapter>> toc(ExtInfo ext, ExtItem item) async {
    var pages = [item.url];
    if (ext.scripts['page'] != null) {
      final r = await _run(ext, _script(ext, 'page'), [item.url]);
      pages = [for (final p in r['data'] as List? ?? []) '$p'];
    }
    final out = <ExtChapter>[];
    final seen = <String>{};
    for (final page in pages) {
      final r = await _run(ext, _script(ext, 'toc'), [page]);
      for (final m in (r['data'] as List? ?? []).whereType<Map>()) {
        final url = joinExtUrl('${m['url'] ?? ''}', '${m['host'] ?? ext.source}');
        if (url.isNotEmpty && seen.add(url)) out.add(ExtChapter('${m['name'] ?? ''}'.trim(), url));
      }
    }
    return out;
  }

  Future<List<String>> chapterText(ExtInfo ext, ExtChapter chapter) async {
    final r = await _run(ext, _script(ext, 'chap'), [chapter.url]);
    final lines = extParagraphs('${r['data'] ?? ''}');
    if (lines.isEmpty) throw const ExtError('Chương trống hoặc bị khóa.');
    return lines;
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

  void cancelDownload() {
    download?.cancelled = true;
    notifyListeners();
  }

  void dismissDownload() {
    download = null;
    notifyListeners();
  }

  /// Tải cả truyện, đóng EPUB vào Thư viện. Dừng giữa chừng vẫn lưu phần đã tải.
  Future<void> downloadBook(ExtInfo ext, ExtItem item, LibraryController library) async {
    if (download?.running == true) throw const ExtError('Đang tải một truyện khác.');
    final job = download = ExtDownload(item.key, item.title);
    BackgroundKeeper.set('ext', true);
    notifyListeners();
    final chapters = <LibraryChapterContent>[];
    String? problem;
    try {
      final list = await toc(ext, item);
      if (list.isEmpty) throw const ExtError('Không có mục lục.');
      job.total = list.length;
      final delay = int.tryParse('${ext.config['delay'] ?? ''}') ?? 300;
      var failures = 0;
      for (final chapter in list) {
        if (job.cancelled) break;
        job.message = 'Đang tải ${job.done + 1}/${job.total}';
        notifyListeners();
        try {
          final lines = await chapterText(ext, chapter);
          chapters.add(LibraryChapterContent(
              index: chapters.length, title: chapter.title, paragraphs: lines));
          failures = 0;
        } catch (e) {
          problem = '$e';
          // Lỗi liên tiếp thì dừng, không cố gọi tiếp trang đang từ chối.
          if (++failures >= 3) break;
        }
        job.done++;
        notifyListeners();
        await Future<void>.delayed(Duration(milliseconds: delay));
      }
      if (chapters.isEmpty) throw ExtError(problem ?? 'Chưa tải được chương nào.');
      job.message = 'Đang đóng gói EPUB…';
      notifyListeners();
      await _import(ext, item, chapters, library);
      job.message = 'Đã lưu ${chapters.length}/${job.total} chương vào Thư viện';
    } catch (e) {
      job.message = 'Không tải được: $e';
    } finally {
      job.running = false;
      BackgroundKeeper.set('ext', false);
      notifyListeners();
    }
  }

  Future<void> _import(ExtInfo ext, ExtItem item, List<LibraryChapterContent> chapters,
      LibraryController library) async {
    final root = await _root();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final epub = File('${root.path}/ext_$stamp.epub');
    final author = item.author.isEmpty ? ext.name : item.author;
    await CleanbookPipeline().buildCleanEpubFile(
      targetFile: epub,
      metadata: CleanbookMetadata(title: item.title, author: author, genre: ext.name),
      chapters: [
        for (final c in chapters)
          ManualChapterContent(
            index: c.index,
            title: c.title,
            originalParagraphs: c.paragraphs,
            currentParagraphs: c.paragraphs,
          ),
      ],
    );
    String? cover;
    if (item.cover.startsWith('http')) {
      try {
        final file = File('${root.path}/cover_$stamp.jpg');
        await file.writeAsBytes(await _download(item.cover));
        cover = file.path;
      } catch (_) {}
    }
    await library.importCleanedBookFromCleanbook(
      title: item.title,
      author: author,
      genre: ext.name,
      chapters: chapters,
      sourceFilePath: epub.path,
      coverPath: cover,
      fileSizeBytes: await epub.length(),
    );
  }
}
