import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show compute;
import '../models/library_models.dart';

/// Tên chương lưu riêng: mở mục lục không phải đọc nội dung từng chương.
const kChapterTitlesFile = 'titles.idx';

/// Danh sách chương nạp lười: nội dung nằm trong tệp trên máy, chỉ giữ trong
/// RAM các chương quanh chỗ đang đọc ([_radius] mỗi bên, ~11 chương). Dùng như
/// một `List` bình thường; chương xa chỗ đang đọc thì đọc tệp rồi bỏ ngay.
class LazyChapters extends ListBase<LibraryChapterContent>
    implements ChapterIndexLookup, ChapterTitles {
  LazyChapters._(this._dir, this._names, this._titles);

  final String _dir;
  final List<String> _names;
  final List<String> _titles;
  final Map<int, LibraryChapterContent> _cache = {};
  int _center = 0;

  static const _radius = 5;

  static Future<LazyChapters> open(String chaptersDir) async {
    final r = await compute(_scan, chaptersDir);
    return LazyChapters._(chaptersDir, r.names, r.titles);
  }

  /// Chỗ đang đọc: giữ các chương quanh đây, bỏ các chương đã xa.
  void focus(int index) {
    if (_names.isEmpty) return;
    _center = index.clamp(0, _names.length - 1);
    _cache.removeWhere((k, _) => (k - _center).abs() > _radius);
  }

  @override
  int get length => _names.length;

  @override
  set length(int _) => throw UnsupportedError('Danh sách chương chỉ để đọc');

  @override
  void operator []=(int index, LibraryChapterContent value) =>
      throw UnsupportedError('Danh sách chương chỉ để đọc');

  @override
  LibraryChapterContent operator [](int index) {
    final hit = _cache[index];
    if (hit != null) return hit;
    final chapter = _read(index);
    // Chương xa chỗ đang đọc (tìm kiếm, quét cả sách): đọc xong bỏ ngay.
    if ((index - _center).abs() <= _radius) _cache[index] = chapter;
    return chapter;
  }

  LibraryChapterContent _read(int index) {
    try {
      final decoded = jsonDecode(File('$_dir/${_names[index]}').readAsStringSync())
          as Map<String, dynamic>;
      return LibraryChapterContent.fromJson(decoded);
    } catch (_) {
      return LibraryChapterContent(
          index: index, title: _titles[index], paragraphs: const []);
    }
  }

  @override
  String titleAt(int index) => _titles[index];

  @override
  int indexOfParagraphs(List<String> paragraphs) {
    for (final e in _cache.entries) {
      if (identical(e.value.paragraphs, paragraphs)) return e.key;
    }
    for (final e in _cache.entries) {
      final p = e.value.paragraphs;
      if (p.length != paragraphs.length) continue;
      var same = true;
      for (var i = 0; i < p.length && same; i++) {
        same = p[i] == paragraphs[i];
      }
      if (same) return e.key;
    }
    return -1;
  }

  /// Đọc cả cuốn ở luồng phụ (quét nhân vật, tìm kiếm...). Không giữ lại.
  Future<List<LibraryChapterContent>> loadAll() =>
      compute(_readAll, (dir: _dir, names: _names));
}

({List<String> names, List<String> titles}) _scan(String dir) {
  final d = Directory(dir);
  if (!d.existsSync()) return (names: <String>[], titles: <String>[]);
  final names = [
    for (final f in d.listSync().whereType<File>())
      if (f.uri.pathSegments.last.startsWith('chap_') &&
          f.path.endsWith('.json'))
        f.uri.pathSegments.last,
  ]..sort();
  final idx = File('$dir/$kChapterTitlesFile');
  try {
    if (idx.existsSync()) {
      final t = (jsonDecode(idx.readAsStringSync()) as List).cast<String>();
      if (t.length == names.length) return (names: names, titles: t);
    }
  } catch (_) {}
  // Sách nhập từ bản cũ: lập mục lục một lần rồi lưu lại.
  final titles = <String>[];
  for (final n in names) {
    try {
      final m = jsonDecode(File('$dir/$n').readAsStringSync())
          as Map<String, dynamic>;
      titles.add((m['title'] as String?) ?? 'Chương');
    } catch (_) {
      titles.add('Chương');
    }
  }
  try {
    idx.writeAsStringSync(jsonEncode(titles));
  } catch (_) {}
  return (names: names, titles: titles);
}

List<LibraryChapterContent> _readAll(({String dir, List<String> names}) job) {
  final out = <LibraryChapterContent>[];
  for (final n in job.names) {
    try {
      out.add(LibraryChapterContent.fromJson(
          jsonDecode(File('${job.dir}/$n').readAsStringSync())
              as Map<String, dynamic>));
    } catch (_) {}
  }
  return out;
}
