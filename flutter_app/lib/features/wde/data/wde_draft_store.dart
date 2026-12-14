import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/wde_models.dart';

enum WdeDraftKind { html, browser }

/// Một bản quét chưa lưu vào Thư viện.
class WdeDraft {
  WdeDraft({
    required this.id,
    required this.kind,
    this.title = '',
    this.author = '',
    this.genre = 'Truyện web',
    this.sourceUrl = '',
    this.lastUrl = '',
    this.bookId,
    this.chain = false,
    this.chainLimit = 0,
    this.remaining = const [],
    this.count = 0,
    this.updatedAt = 0,
    this.partial,
  });

  final String id;
  final WdeDraftKind kind;
  final String title;
  final String author;
  final String genre;

  /// Trang mục lục (HTML) hoặc trang đang đọc (trình duyệt).
  final String sourceUrl;

  /// Chương cuối đã lấy, để quét tiếp.
  final String lastUrl;

  /// Không null: đang "Quét tiếp" nối vào sách này trong Thư viện.
  final String? bookId;
  final bool chain;
  final int chainLimit;
  final List<WdeChapterLink> remaining;
  final int count;
  final int updatedAt;

  /// Chương đang đọc dở (trình duyệt), chưa ghi vào danh sách chương.
  final WdeScrapedChapter? partial;

  String get label => title.isEmpty ? 'Truyện quét web' : title;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'author': author,
        'genre': genre,
        'sourceUrl': sourceUrl,
        'lastUrl': lastUrl,
        'bookId': bookId,
        'chain': chain,
        'chainLimit': chainLimit,
        'remaining': [for (final l in remaining) l.toJson()],
        'count': count,
        'updatedAt': updatedAt,
        if (partial != null) 'partial': partial!.toJson(),
      };

  factory WdeDraft.fromJson(Map<String, dynamic> j) => WdeDraft(
        id: j['id'] as String,
        kind: j['kind'] == 'browser' ? WdeDraftKind.browser : WdeDraftKind.html,
        title: j['title'] as String? ?? '',
        author: j['author'] as String? ?? '',
        genre: j['genre'] as String? ?? 'Truyện web',
        sourceUrl: j['sourceUrl'] as String? ?? '',
        lastUrl: j['lastUrl'] as String? ?? '',
        bookId: j['bookId'] as String?,
        chain: j['chain'] == true,
        chainLimit: j['chainLimit'] as int? ?? 0,
        remaining: [
          for (final l in j['remaining'] as List<dynamic>? ?? const [])
            WdeChapterLink.fromJson(l as Map<String, dynamic>),
        ],
        count: j['count'] as int? ?? 0,
        updatedAt: j['updatedAt'] as int? ?? 0,
        partial: j['partial'] == null
            ? null
            : WdeScrapedChapter.fromJson(j['partial'] as Map<String, dynamic>),
      );
}

/// Kho bản lưu tạm. Mỗi bản gồm `<id>.json` (thông tin) và `<id>.jsonl` (mỗi
/// dòng một chương): quét thêm chương nào chỉ ghi nối chương đó, app bị tắt
/// giữa chừng cũng không mất phần đã ghi.
class WdeDraftStore extends ChangeNotifier {
  WdeDraftStore._();
  static final WdeDraftStore shared = WdeDraftStore._();

  Directory? _directory;
  final Map<String, WdeDraft> _drafts = {};

  /// Những chương đã nằm trong tệp, để biết có ghi nối được không.
  final Map<String, List<WdeScrapedChapter>> _written = {};
  Future<void> _queue = Future<void>.value();

  List<WdeDraft> get drafts => _drafts.values.toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  WdeDraft? find(String? id) => _drafts[id];

  Future<Directory> _folder() async {
    final existing = _directory;
    if (existing != null) return existing;
    final folder = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/wde_drafts');
    await folder.create(recursive: true);
    return _directory = folder;
  }

  Future<File> _meta(String id) async => File('${(await _folder()).path}/$id.json');
  Future<File> _body(String id) async =>
      File('${(await _folder()).path}/$id.jsonl');

  /// Đọc danh sách lúc mở app.
  Future<void> load() async {
    try {
      await for (final entry in (await _folder()).list()) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        try {
          final draft = WdeDraft.fromJson(
              jsonDecode(await entry.readAsString()) as Map<String, dynamic>);
          _drafts[draft.id] = draft;
        } catch (_) {}
      }
    } catch (_) {}
    notifyListeners();
  }

  /// Mọi thao tác ghi xếp hàng để hai lượt không đè lên nhau.
  Future<void> _serial(Future<void> Function() job) {
    final next = _queue.then((_) => job());
    _queue = next.catchError((_) {});
    return next;
  }

  Future<void> save(WdeDraft draft, List<WdeScrapedChapter> chapters) {
    // Chụp lại ngay, lượt quét còn sửa danh sách trong lúc chờ ghi.
    final snapshot = List<WdeScrapedChapter>.of(chapters);
    return _serial(() async {
      if (snapshot.isEmpty && draft.partial == null) return;
      final body = await _body(draft.id);
      final written = _written[draft.id];
      var appendable = written != null && written.length <= snapshot.length;
      if (appendable) {
        for (var i = 0; i < written.length; i++) {
          if (!identical(written[i], snapshot[i])) {
            appendable = false;
            break;
          }
        }
      }
      final from = appendable ? written!.length : 0;
      final lines = StringBuffer();
      for (var i = from; i < snapshot.length; i++) {
        lines.writeln(jsonEncode(snapshot[i].toJson()));
      }
      if (appendable) {
        if (lines.isNotEmpty) {
          await body.writeAsString(lines.toString(),
              mode: FileMode.append, flush: true);
        }
      } else {
        final temporary = File('${body.path}.tmp');
        await temporary.writeAsString(lines.toString(), flush: true);
        await temporary.rename(body.path);
      }
      _written[draft.id] = snapshot;

      final stored = WdeDraft(
        id: draft.id,
        kind: draft.kind,
        title: draft.title,
        author: draft.author,
        genre: draft.genre,
        sourceUrl: draft.sourceUrl,
        lastUrl: draft.lastUrl,
        bookId: draft.bookId,
        chain: draft.chain,
        chainLimit: draft.chainLimit,
        remaining: List.of(draft.remaining),
        partial: draft.partial,
        count: snapshot.length + (draft.partial == null ? 0 : 1),
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      final meta = await _meta(draft.id);
      final temporary = File('${meta.path}.tmp');
      await temporary.writeAsString(jsonEncode(stored.toJson()), flush: true);
      await temporary.rename(meta.path);
      _drafts[draft.id] = stored;
      notifyListeners();
    });
  }

  /// Toàn bộ chương của một bản (kể cả chương đang dở).
  Future<List<WdeScrapedChapter>> chapters(String id) async {
    await _queue;
    final result = <WdeScrapedChapter>[];
    var damaged = false;
    final body = await _body(id);
    if (await body.exists()) {
      for (final line in await body.readAsLines()) {
        if (line.isEmpty) continue;
        try {
          result.add(WdeScrapedChapter.fromJson(
              jsonDecode(line) as Map<String, dynamic>));
        } catch (_) {
          // Dòng cuối ghi dở lúc app bị tắt.
          damaged = true;
        }
      }
    }
    if (damaged) {
      _written.remove(id);
    } else {
      _written[id] = List.of(result);
    }
    final partial = _drafts[id]?.partial;
    if (partial != null) result.add(partial);
    return result;
  }

  Future<void> delete(String id) => _serial(() async {
        _drafts.remove(id);
        _written.remove(id);
        for (final file in [await _meta(id), await _body(id)]) {
          if (await file.exists()) await file.delete();
        }
        notifyListeners();
      });
}
