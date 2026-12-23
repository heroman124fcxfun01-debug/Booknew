import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';
import '../../../core/services/source_names.dart';
import '../../cleanbook/data/cleanbook_pipeline.dart';
import '../../cleanbook/models/cleanbook_models.dart';
import '../models/library_models.dart';
import 'chapter_store.dart';
import 'sample_book_seeder.dart';
import 'pdf_text.dart';
import 'book_parsers.dart';
import 'book_converter.dart';
import 'comic_archive.dart';
import 'book_cover_extract.dart';

/// Ghi từng chương ra tệp (chạy ở luồng phụ).
void _writeChapters(
    ({String dir, List<LibraryChapterContent> chapters}) job) {
  Directory(job.dir).createSync(recursive: true);
  for (var i = 0; i < job.chapters.length; i++) {
    File('${job.dir}/chap_${(i + 1).toString().padLeft(4, '0')}.json')
        .writeAsStringSync(jsonEncode(job.chapters[i].toJson()));
  }
  // Bỏ tệp chương thừa (sách bị rút bớt chương) và ghi lại mục lục tên.
  final keep = {
    for (var i = 0; i < job.chapters.length; i++)
      'chap_${(i + 1).toString().padLeft(4, '0')}.json',
  };
  for (final f in Directory(job.dir).listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (name.startsWith('chap_') && !keep.contains(name)) f.deleteSync();
  }
  File('${job.dir}/$kChapterTitlesFile').writeAsStringSync(
      jsonEncode([for (final c in job.chapters) c.title]));
}

List<LibraryChapterContent> _readChapters(String path) {
  final chaptersDir = Directory(path);
  if (!chaptersDir.existsSync()) return const [];
  final files = chaptersDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final result = <LibraryChapterContent>[];
  for (final f in files) {
    try {
      final decoded =
          jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      result.add(LibraryChapterContent.fromJson(decoded));
    } catch (_) {}
  }
  return result;
}

class LibraryIndexData {
  const LibraryIndexData({
    required this.books,
    required this.collections,
    required this.audiobooks,
    required this.audiobookCollections,
  });

  final List<LibraryBook> books;
  final List<BookCollection> collections;
  final List<ExternalAudiobookItem> audiobooks;
  final List<AudiobookCollection> audiobookCollections;
}

/// 100% Offline local book library repository backed by JSON index + per-chapter JSON
/// under `book_library/` and `SharedPreferences` for UI/Reader preferences.
class LibraryRepository {
  LibraryRepository();

  static const _uuid = Uuid();
  static const _keySampleSeeded = 'sample_book_seeded_v1';
  static const _keyViewMode = 'library_view_mode';
  static const _keyDarkMode = 'app_dark_mode';
  static const _keyReaderFontSize = 'reader_font_size';
  static const _keyReaderLineHeight = 'reader_line_height';
  static const _keyReaderMargin = 'reader_page_margin';
  static const _keyReaderJustify = 'reader_justify';
  static const _keyReaderPaper = 'reader_paper_theme';
  static const _keyReaderScrollDir = 'reader_scroll_dir';
  static const _keyReaderPageEffect = 'reader_page_effect';
  static const _keyReaderTtsEngine = 'reader_tts_engine';
  static const _keyReaderSpeechRate = 'reader_speech_rate';
  static const _keyReaderTranslation = 'reader_translation_mode';

  Future<Directory> _rootDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/book_library');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _indexFile() async {
    final root = await _rootDir();
    return File('${root.path}/library_index.json');
  }

  /// Lấy bìa cho những sách đã nhập trước khi app biết đọc bìa. Chỉ làm một
  /// lần, bỏ qua sách người dùng đã tự chọn mẫu bìa. Trả về id -> ảnh bìa.
  Future<Map<String, String>> findMissingCovers(List<LibraryBook> books) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('cover_backfill_v1') ?? false) return const {};
    final found = <String, String>{};
    for (final book in books) {
      final path = book.sourceFilePath;
      if (book.coverPath != null || path == null) continue;
      if (book.coverTemplateKey !=
          BookCoverTemplate.forTitle(book.title).keyName) {
        continue;
      }
      if (!await File(path).exists()) continue;
      final cover = await extractBookCover(
          path.split('.').last, path, (await _bookDir(book.id)).path);
      if (cover != null) found[book.id] = cover;
    }
    await prefs.setBool('cover_backfill_v1', true);
    return found;
  }

  /// Chuyển một tệp đã tải vào thư mục của sách để xóa sách là xóa luôn.
  Future<File> adoptBookFile(String bookId, File source, String name) async {
    final target = '${(await _bookDir(bookId)).path}/$name';
    try {
      return await source.rename(target);
    } on FileSystemException {
      final copy = await source.copy(target);
      await source.delete();
      return copy;
    }
  }

  Future<Directory> _bookDir(String bookId) async {
    final root = await _rootDir();
    final dir = Directory('${root.path}/books/$bookId');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _audiobooksDir() async {
    final root = await _rootDir();
    final dir = Directory('${root.path}/audiobooks');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<LibraryIndexData> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final file = await _indexFile();
    List<LibraryBook> books = [];
    List<BookCollection> collections = [];
    List<ExternalAudiobookItem> audiobooks = [];
    List<AudiobookCollection> audiobookCollections = [];

    if (await file.exists()) {
      try {
        final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        books = (raw['books'] as List<dynamic>? ?? const [])
            .map((e) => LibraryBook.fromJson(e as Map<String, dynamic>))
            .toList();
        collections = (raw['collections'] as List<dynamic>? ?? const [])
            .map((e) => BookCollection.fromJson(e as Map<String, dynamic>))
            .toList();
        audiobooks = (raw['audiobooks'] as List<dynamic>? ?? const [])
            .map((e) => ExternalAudiobookItem.fromJson(e as Map<String, dynamic>))
            .toList();
        audiobookCollections =
            (raw['audiobookCollections'] as List<dynamic>? ?? const [])
                .map((e) => AudiobookCollection.fromJson(e as Map<String, dynamic>))
                .toList();
      } catch (_) {
        // Recover cleanly if JSON is corrupted
      }
    }

    final seeded = prefs.getBool(_keySampleSeeded) ?? false;
    if (!seeded && !books.any((b) => b.id == SampleBookSeeder.sampleBookId)) {
      final sampleBook = SampleBookSeeder.buildSampleBook();
      await saveBookChapters(sampleBook.id, SampleBookSeeder.sampleChapters);
      books = [sampleBook, ...books];
      await saveAll(
        LibraryIndexData(
          books: books,
          collections: collections,
          audiobooks: audiobooks,
          audiobookCollections: audiobookCollections,
        ),
      );
      await prefs.setBool(_keySampleSeeded, true);
    }

    return LibraryIndexData(
      books: books,
      collections: collections,
      audiobooks: audiobooks,
      audiobookCollections: audiobookCollections,
    );
  }

  Future<void> saveAll(LibraryIndexData data) async {
    final file = await _indexFile();
    final payload = {
      'books': data.books.map((e) => e.toJson()).toList(),
      'collections': data.collections.map((e) => e.toJson()).toList(),
      'audiobooks': data.audiobooks.map((e) => e.toJson()).toList(),
      'audiobookCollections':
          data.audiobookCollections.map((e) => e.toJson()).toList(),
    };
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(payload));
    await tmp.rename(file.path);
  }

  Future<void> saveBookChapters(
    String bookId,
    List<LibraryChapterContent> chapters,
  ) async {
    final dir = await _bookDir(bookId);
    // Sách nhiều chương: ghi ở luồng phụ cho giao diện không đứng.
    await compute(
        _writeChapters, (dir: '${dir.path}/chapters', chapters: chapters));
  }

  Future<List<LibraryChapterContent>> loadBookChapters(String bookId) async {
    final dir = await _bookDir(bookId);
    // Sách nhiều chương: đọc và giải mã ở luồng phụ cho giao diện không đứng.
    return compute(_readChapters, '${dir.path}/chapters');
  }

  /// Mở sách để đọc: chỉ lập danh sách tên chương, nội dung nạp dần theo chỗ đọc.
  Future<LazyChapters> openBookChapters(String bookId) async {
    final dir = await _bookDir(bookId);
    return LazyChapters.open('${dir.path}/chapters');
  }

  Future<void> deleteBookFiles(String bookId) async {
    final root = await _rootDir();
    final dir = Directory('${root.path}/books/$bookId');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  /// Imports a book file (.epub, .txt, .pdf, .mobi, .azw3, .fb2, .cbz, .cbr)
  /// into local offline storage and extracts chapters/metadata when available.
  Future<LibraryBook> importBookFile({
    required PendingImportItem item,
    required bool runCleanFilter,
    required bool convertToEpub,
    ConvertProgress? onProgress,
    bool Function()? cancelled,
    List<String>? notes,
  }) async {
    final bookId = _uuid.v4();
    final bookDir = await _bookDir(bookId);
    final sourceFile = File(item.filePath);
    final ext = item.extension.toLowerCase();
    final archivedFile = File('${bookDir.path}/source.$ext');
    int sizeBytes = 0;

    if (await sourceFile.exists()) {
      await sourceFile.copy(archivedFile.path);
      await SourceNames.alias(item.filePath, archivedFile.path);
      sizeBytes = await archivedFile.length();
    }

    String title = item.baseName.trim().isEmpty ? 'Sách mới' : item.baseName.trim();
    String author = 'Chưa rõ tác giả';
    String sourceType = ext == 'zip' ? 'CBZ' : ext.toUpperCase();
    String? coverPath;
    // Có chữ thật để đóng thành EPUB hay không.
    var realText = false;
    String readingMode = LibraryBook.readingModeText;
    List<LibraryChapterContent> chapters = [];

    if (item.isComic) {
      readingMode = LibraryBook.readingModeComic;
      author = 'Truyện tranh $sourceType';
      coverPath = await _comicCover(archivedFile.path, bookDir.path);
      chapters = [
        LibraryChapterContent(
          index: 0,
          title: title,
          paragraphs: const ['Tệp truyện tranh ảnh đã được lưu vào thư viện ngoại tuyến.'],
        ),
      ];
    } else if (ext == 'epub' && await archivedFile.exists()) {
      // Giải nén và đọc EPUB ở luồng phụ.
      final parsed = await compute(
          _parseEpub, (path: archivedFile.path, title: title));
      title = parsed.title;
      author = parsed.author;
      chapters = parsed.chapters;
    } else if (const ['txt', 'mobi', 'azw3', 'fb2'].contains(ext) &&
        await archivedFile.exists()) {
      try {
        chapters = await readTextChapters(ext, archivedFile, title);
        realText = true;
      } catch (e) {
        final problem = _reason(e);
        notes?.add('"$title": $problem');
        chapters = [
          LibraryChapterContent(index: 0, title: title, paragraphs: [problem]),
        ];
      }
    } else if (ext == 'pdf' && convertToEpub && await archivedFile.exists()) {
      try {
        chapters = await readTextChapters(ext, archivedFile, title,
            onProgress: onProgress, cancelled: cancelled);
        realText = true;
      } on ConvertCancelled {
        await bookDir.delete(recursive: true);
        rethrow;
      } catch (e) {
        // PDF khóa mật khẩu, hỏng hoặc không nhận ra chữ: vẫn giữ để xem.
        notes?.add('"$title": ${_reason(e)} Đã giữ nguyên bản PDF.');
        readingMode = LibraryBook.readingModeNativePdf;
        sourceType = 'PDF';
        author = 'Tài liệu PDF gốc';
        chapters = [
          LibraryChapterContent(
            index: 0,
            title: title,
            paragraphs: const ['Tài liệu PDF gốc đã được lưu nguyên bản.'],
          ),
        ];
      }
    } else if (ext == 'pdf') {
      readingMode = LibraryBook.readingModeNativePdf;
      author = item.scanned ? 'PDF ảnh' : 'Tài liệu PDF gốc';
      chapters = [
        LibraryChapterContent(
          index: 0,
          title: title,
          paragraphs: const ['Tài liệu PDF gốc đã được lưu nguyên bản trong thư viện.'],
        ),
      ];
    } else {
      chapters = [
        LibraryChapterContent(
          index: 0,
          title: title,
          paragraphs: [
            'Đã nhập sách "$title" (${ext.toUpperCase()}) vào thư viện ngoại tuyến.',
          ],
        ),
      ];
    }

    // Lấy bìa trước khi tệp gốc bị thay bằng EPUB.
    if (!item.isComic && await archivedFile.exists()) {
      coverPath = await extractBookCover(ext, archivedFile.path, bookDir.path);
    }

    if (runCleanFilter && readingMode == LibraryBook.readingModeText) {
      chapters = cleanChaptersText(chapters).chapters;
    }

    if (chapters.isEmpty) {
      chapters = [
        LibraryChapterContent(
          index: 0,
          title: 'Chương 1',
          paragraphs: ['Nội dung của "$title" đã sẵn sàng.'],
        ),
      ];
    }

    var bookFile = archivedFile;
    // Chuyển hẳn thành tệp EPUB để đọc, chia sẻ, lưu ra đều là EPUB.
    if (convertToEpub && realText) {
      final epub = await _writeEpub(
          File('${bookDir.path}/source.epub'), title, author, chapters,
          coverPath: coverPath);
      await SourceNames.alias(item.filePath, epub.path);
      if (await archivedFile.exists()) await archivedFile.delete();
      bookFile = epub;
      sizeBytes = await epub.length();
      sourceType = 'EPUB';
    }

    await saveBookChapters(bookId, chapters);

    return LibraryBook(
      id: bookId,
      title: title,
      author: author,
      sourceType: sourceType,
      chapterCount: chapters.length,
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
      readingMode: readingMode,
      fileSizeBytes: sizeBytes,
      sourceFilePath: bookFile.path,
      coverPath: coverPath,
      coverTemplateKey: BookCoverTemplate.forTitle(title).keyName,
    );
  }

  static String _reason(Object e) => e is FormatException ? e.message : '$e';

  /// Bộ lấy chữ dùng chung: TXT, MOBI, AZW3, FB2, PDF (kể cả PDF ảnh, bằng
  /// OCR). Không lấy được chữ thì ném lỗi.
  Future<List<LibraryChapterContent>> readTextChapters(
    String ext,
    File file,
    String title, {
    ConvertProgress? onProgress,
    bool Function()? cancelled,
  }) async {
    if (ext != 'pdf') {
      return compute(
          _readPlainBook, (ext: ext, path: file.path, title: title));
    }
    return _numbered(pdfPagesToChapters(
        await readPdfPageTexts(file.path,
            onProgress: onProgress, cancelled: cancelled),
        title));
  }

  static List<LibraryChapterContent> _readPlainBook(
      ({String ext, String path, String title}) job) {
    final bytes = File(job.path).readAsBytesSync();
    if (job.ext == 'txt') {
      final text = decodeBookText(bytes);
      if (text.trim().isEmpty) throw const FormatException('Tệp không có chữ.');
      return _splitPlainTextIntoChapters(text, fallbackTitle: job.title);
    }
    return _numbered(job.ext == 'fb2'
        ? parseFb2(bytes, job.title)
        : parseMobi(bytes, job.title));
  }

  static List<LibraryChapterContent> _numbered(List<PdfChapter> parsed) {
    if (parsed.isEmpty) {
      throw const FormatException('Không lấy được chữ từ tệp này.');
    }
    return [
      for (var i = 0; i < parsed.length; i++)
        LibraryChapterContent(
          index: i,
          title: parsed[i].title,
          paragraphs: parsed[i].paragraphs,
        ),
    ];
  }

  Future<File> _writeEpub(File target, String title, String author,
          List<LibraryChapterContent> chapters, {String? coverPath}) =>
      CleanbookPipeline().buildCleanEpubFile(
        targetFile: target,
        metadata: CleanbookMetadata(
            title: title, author: author, coverPath: coverPath),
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

  /// Chuyển thành EPUB tạm, để CleanBook quét mà chưa đưa vào Thư viện.
  Future<File> convertToEpubFile(
    PendingImportItem item, {
    ConvertProgress? onProgress,
    bool Function()? cancelled,
  }) async {
    final title =
        item.baseName.trim().isEmpty ? 'Sách mới' : item.baseName.trim();
    final chapters = await readTextChapters(
        item.extension.toLowerCase(), File(item.filePath), title,
        onProgress: onProgress, cancelled: cancelled);
    final folder = await Directory.systemTemp.createTemp('booknew_epub');
    final cover = await extractBookCover(
        item.extension, item.filePath, folder.path);
    final epub = await _writeEpub(
        File('${folder.path}/$title.epub'), title, 'Chưa rõ tác giả', chapters,
        coverPath: cover);
    await SourceNames.alias(item.filePath, epub.path);
    return epub;
  }

  /// Trang đầu của truyện tranh làm bìa.
  Future<String?> _comicCover(String path, String dir) async {
    try {
      final comic = await openComic(path);
      try {
        final page = comic.pages.first;
        final file = File('$dir/cover.${page.name.split('.').last}');
        await file.writeAsBytes(page.content as List<int>);
        return file.path;
      } finally {
        await comic.input.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// Imports an external audio file into the local `audiobooks/` folder.
  Future<ExternalAudiobookItem> importAudiobookFile({
    required String sourcePath,
    required String fileName,
  }) async {
    final id = _uuid.v4();
    final dir = await _audiobooksDir();
    final extIdx = fileName.lastIndexOf('.');
    final ext = extIdx > 0 ? fileName.substring(extIdx + 1) : 'mp3';
    final baseTitle = extIdx > 0 ? fileName.substring(0, extIdx) : fileName;
    final dest = File('${dir.path}/$id.$ext');
    final src = File(sourcePath);
    if (await src.exists()) {
      await src.copy(dest.path);
    }

    return ExternalAudiobookItem(
      id: id,
      title: baseTitle.trim().isEmpty ? 'Sách nói mới' : baseTitle.trim(),
      author: 'Sách nói ngoại tuyến',
      genre: 'Sách nói',
      filePath: dest.path,
      durationMs: 0,
      positionMs: 0,
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
      coverTemplateKey: BookCoverTemplate.forTitle(baseTitle).keyName,
    );
  }

  Future<String?> copyCoverImageForBook(String id, String sourceImagePath) async {
    final src = File(sourceImagePath);
    if (!await src.exists()) return null;
    final root = await _rootDir();
    final coversDir = Directory('${root.path}/covers');
    if (!await coversDir.exists()) {
      await coversDir.create(recursive: true);
    }
    final dest = File('${coversDir.path}/${id}_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await src.copy(dest.path);
    return dest.path;
  }

  /// Basic in-place text cleaner for Library CleanBook quick action.
  ({List<LibraryChapterContent> chapters, int fixCount}) cleanChaptersText(
    List<LibraryChapterContent> chapters,
  ) {
    int fixes = 0;
    final urlRegex = RegExp(r'https?://\S+|www\.\S+', caseSensitive: false);
    final multiSpaceRegex = RegExp(r'[ \t]{2,}');
    final spaceBeforePunct = RegExp(r'\s+([,.;:!?])');

    final cleaned = chapters.map((chap) {
      final newParas = <String>[];
      for (final p in chap.paragraphs) {
        var cur = p.trim();
        if (cur.isEmpty) continue;
        final noLinks = cur.replaceAll(urlRegex, '').trim();
        if (noLinks != cur) {
          fixes++;
          cur = noLinks;
        }
        final normSpace = cur.replaceAll(multiSpaceRegex, ' ');
        if (normSpace != cur) {
          fixes++;
          cur = normSpace;
        }
        final normPunct = cur.replaceAll(spaceBeforePunct, r'$1');
        if (normPunct != cur) {
          fixes++;
          cur = normPunct;
        }
        if (cur.isNotEmpty) {
          newParas.add(cur);
        }
      }
      return LibraryChapterContent(
        index: chap.index,
        title: chap.title,
        paragraphs: newParas,
      );
    }).toList();

    return (chapters: cleaned, fixCount: fixes);
  }

  static _ParsedEpub _parseEpub(({String path, String title}) job) {
    final fallbackTitle = job.title;
    try {
      final bytes = File(job.path).readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);

      String title = fallbackTitle;
      String author = 'Chưa rõ tác giả';
      final chapters = <LibraryChapterContent>[];

      // Read metadata from OPF if available
      for (final entry in archive) {
        if (entry.isFile && entry.name.toLowerCase().endsWith('.opf')) {
          try {
            final opfXml = XmlDocument.parse(utf8.decode(entry.content as List<int>, allowMalformed: true));
            final titleNodes = opfXml.findAllElements('dc:title');
            if (titleNodes.isNotEmpty && titleNodes.first.innerText.trim().isNotEmpty) {
              title = titleNodes.first.innerText.trim();
            }
            final creatorNodes = opfXml.findAllElements('dc:creator');
            if (creatorNodes.isNotEmpty && creatorNodes.first.innerText.trim().isNotEmpty) {
              author = creatorNodes.first.innerText.trim();
            }
          } catch (_) {}
          break;
        }
      }

      // Extract XHTML/HTML chapter files in sorted order
      final htmlEntries = archive
          .where((e) =>
              e.isFile &&
              (e.name.toLowerCase().endsWith('.xhtml') ||
                  e.name.toLowerCase().endsWith('.html') ||
                  e.name.toLowerCase().endsWith('.htm')))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      var idx = 0;
      for (final entry in htmlEntries) {
        final rawHtml = utf8.decode(entry.content as List<int>, allowMalformed: true);
        final paragraphs = _extractParagraphsFromHtml(rawHtml);
        if (paragraphs.isEmpty) continue;
        final chapTitle = paragraphs.first.length <= 90
            ? paragraphs.first
            : 'Chương ${idx + 1}';
        chapters.add(
          LibraryChapterContent(
            index: idx,
            title: chapTitle,
            paragraphs: paragraphs,
          ),
        );
        idx++;
      }

      return _ParsedEpub(title: title, author: author, chapters: chapters);
    } catch (_) {
      return _ParsedEpub(title: fallbackTitle, author: 'Chưa rõ tác giả', chapters: const []);
    }
  }

  static List<String> _extractParagraphsFromHtml(String html) {
    final cleaned = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</(p|div|h[1-6]|li|br\s*/?)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');

    return cleaned
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  static List<LibraryChapterContent> _splitPlainTextIntoChapters(
    String rawText, {
    required String fallbackTitle,
  }) {
    final lines = rawText
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const [];

    const chunkSize = 40;
    final chapters = <LibraryChapterContent>[];
    for (var i = 0; i < lines.length; i += chunkSize) {
      final end = (i + chunkSize).clamp(0, lines.length);
      final idx = chapters.length;
      chapters.add(
        LibraryChapterContent(
          index: idx,
          title: idx == 0 ? fallbackTitle : 'Phần ${idx + 1}',
          paragraphs: lines.sublist(i, end),
        ),
      );
    }
    return chapters;
  }

  // Preferences persistence
  Future<LibraryViewMode> loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    // Chế độ "Bìa lớn (2 cột)" cũ đã gộp vào Bìa sách nhiều cột, giữ 2 cột.
    if (prefs.getString(_keyViewMode) == 'grid_2_col') {
      await prefs.setString(_keyViewMode, LibraryViewMode.grid3Col.storageKey);
      await prefs.setInt('library_grid_columns', 2);
    }
    return LibraryViewMode.fromStorageKey(prefs.getString(_keyViewMode));
  }

  Future<void> saveViewMode(LibraryViewMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyViewMode, mode.storageKey);
  }

  Future<int> loadGridColumns() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getInt('library_grid_columns') ?? 3).clamp(2, 5);
  }

  Future<void> saveGridColumns(int columns) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('library_grid_columns', columns);
  }

  Future<bool> loadDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? false;
  }

  Future<void> saveDarkMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, isDark);
  }

  Future<ReaderPreferences> loadReaderPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    return ReaderPreferences(
      fontSize: prefs.getDouble(_keyReaderFontSize) ?? 18.0,
      lineHeight: prefs.getDouble(_keyReaderLineHeight) ?? 1.65,
      pageMargin: prefs.getDouble(_keyReaderMargin) ?? 20.0,
      justifyText: prefs.getBool(_keyReaderJustify) ?? true,
      paperTheme: ReaderPaperTheme.fromKey(prefs.getString(_keyReaderPaper)),
      scrollDirection:
          ReaderScrollDirection.fromKey(prefs.getString(_keyReaderScrollDir)),
      pageEffect:
          HorizontalPageEffect.fromKey(prefs.getString(_keyReaderPageEffect)),
      ttsEngine: TtsEngineType.fromKey(prefs.getString(_keyReaderTtsEngine)),
      speechRate: prefs.getDouble(_keyReaderSpeechRate) ?? 1.0,
      translationMode:
          ReaderTranslationMode.fromKey(prefs.getString(_keyReaderTranslation)),
    );
  }

  Future<void> saveReaderPreferences(ReaderPreferences rp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyReaderFontSize, rp.fontSize);
    await prefs.setDouble(_keyReaderLineHeight, rp.lineHeight);
    await prefs.setDouble(_keyReaderMargin, rp.pageMargin);
    await prefs.setBool(_keyReaderJustify, rp.justifyText);
    await prefs.setString(_keyReaderPaper, rp.paperTheme.storageKey);
    await prefs.setString(_keyReaderScrollDir, rp.scrollDirection.storageKey);
    await prefs.setString(_keyReaderPageEffect, rp.pageEffect.storageKey);
    await prefs.setString(_keyReaderTtsEngine, rp.ttsEngine.storageKey);
    await prefs.setDouble(_keyReaderSpeechRate, rp.speechRate);
    await prefs.setString(_keyReaderTranslation, rp.translationMode.storageKey);
  }
}

class _ParsedEpub {
  const _ParsedEpub({
    required this.title,
    required this.author,
    required this.chapters,
  });
  final String title;
  final String author;
  final List<LibraryChapterContent> chapters;
}
