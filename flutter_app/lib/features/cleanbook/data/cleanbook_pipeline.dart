import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';
import '../models/cleanbook_models.dart';
import 'semantic_scanner.dart';
import '../../library/data/pdf_text.dart';
import '../../library/data/book_parsers.dart';

/// 100% Offline 5-step Cleanbook Text & EPUB Cleaning Pipeline.
/// Ported from `EpubCleanPipeline.kt`, `AdCleaner.kt`, `SpacingRepairEngine.kt`,
/// `PunctuationFixer.kt`, `VietnameseSyllableFixer.kt`, `DialogueFormatter.kt`,
/// and `SentenceSemanticViterbiEngine.kt`.
class CleanbookPipeline {
  static const _uuid = Uuid();

  static final List<RegExp> _junkPatterns = [
    RegExp(r'https?://\S+', caseSensitive: false),
    RegExp(r'www\.\S+', caseSensitive: false),
    RegExp(
      r'(?:đọc|xem)\s+(?:truyện|thêm|tiếp)?\s*(?:tại|ở)\s*[:\-]?\s*\S+',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(truyenfull|wikidich|tangthuvien|sstruyen|wattpad|metruyenchu|truyencv|webtruyen|dtruyen)\S*',
      caseSensitive: false,
    ),
    RegExp(r'(?:nguồn|source)\s*[:\-]\s*\S+\.(?:com|vn|net|org)\S*',
        caseSensitive: false),
  ];

  static final RegExp _footnoteNoiseRegex =
      RegExp(r'\s*(?:\[\d{1,3}\]|\(\*{1,3}\)|\(\d{1,2}\))');

  /// Common Vietnamese OCR / tone / shorthand typos corrected safely offline.
  static const Map<String, String> _vietnameseTypoMap = {
    'hoà': 'hòa',
    'hoả': 'hỏa',
    'hoá': 'hóa',
    'khoá': 'khóa',
    'khoả': 'khỏa',
    'toà': 'tòa',
    'toả': 'tỏa',
    'loà': 'lòa',
    'loã': 'lõa',
    'thuỷ': 'thủy',
    'thuý': 'thúy',
    'quỷ': 'quỷ',
    'quỳ': 'quỳ',
    'tuỳ': 'tùy',
    'huỷ': 'hủy',
    'khuyả': 'khuỷa',
    'oà': 'òa',
    'uỷ': 'ủy',
    'ngừoi': 'người',
    'ngươì': 'người',
    'khong': 'không',
    'nhưngx': 'những',
    'đươc': 'được',
    'đưọc': 'được',
    'trươc': 'trước',
    'bươc': 'bước',
    'nươc': 'nước',
    'cuôc': 'cuộc',
    'tiêng': 'tiếng',
    'môt': 'một',
    'chuyên': 'chuyên',
    'ko': 'không',
    'đc': 'được',
  };

  /// Glued Vietnamese common pairs for Spacing Repair & 5-test self-test suite.
  static const Map<String, String> _gluedVietnameseDict = {
    'khôngthể': 'không thể',
    'ngườita': 'người ta',
    'bâygiờ': 'bây giờ',
    'mộtchút': 'một chút',
    'tấtcả': 'tất cả',
    'củamình': 'của mình',
    'tronglòng': 'trong lòng',
    'thờigian': 'thời gian',
    'độtnhiên': 'đột nhiên',
    'nhưngmà': 'nhưng mà',
    'cũngkhông': 'cũng không',
    'trởlại': 'trở lại',
    'mộtlần': 'một lần',
    'ánhmắt': 'ánh mắt',
    'bànTay': 'bàn tay',
    'bàntay': 'bàn tay',
    'nhìnthấy': 'nhìn thấy',
    'nóira': 'nói ra',
  };

  static final RegExp _camelGluedRegex =
      RegExp(r'([a-zàáảãạăắằẳẵặâấầẩẫậđèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵ])([A-ZÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬĐÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ])');

  /// Extracts initial metadata before starting the full Cleanbook pipeline.
  Future<CleanbookMetadata> readMetadataFromFile(
    String filePath,
    String fileName,
  ) async {
    final extIdx = fileName.lastIndexOf('.');
    final baseName = extIdx > 0 ? fileName.substring(0, extIdx) : fileName;
    final ext = extIdx > 0 ? fileName.substring(extIdx + 1).toLowerCase() : '';
    final file = File(filePath);

    if (ext == 'epub' && await file.exists()) {
      try {
        final bytes = await file.readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        for (final entry in archive) {
          if (entry.isFile && entry.name.toLowerCase().endsWith('.opf')) {
            final opf = XmlDocument.parse(
              utf8.decode(entry.content as List<int>, allowMalformed: true),
            );
            final titleNodes = opf.findAllElements('dc:title');
            final authorNodes = opf.findAllElements('dc:creator');
            final title = titleNodes.isNotEmpty &&
                    titleNodes.first.innerText.trim().isNotEmpty
                ? titleNodes.first.innerText.trim()
                : baseName;
            final author = authorNodes.isNotEmpty &&
                    authorNodes.first.innerText.trim().isNotEmpty
                ? authorNodes.first.innerText.trim()
                : 'Chưa rõ tác giả';
            return CleanbookMetadata(
              title: title,
              author: author,
              coverPath: await _extractEpubCover(archive, entry.name, opf),
            );
          }
        }
      } catch (_) {}
    }

    return CleanbookMetadata(
      title: baseName.trim().isEmpty ? 'Sách chưa đặt tên' : baseName.trim(),
      author: 'Chưa rõ tác giả',
    );
  }

  /// Lấy ảnh bìa trong EPUB ra tệp tạm để hộp thông tin sách hiển thị được.
  Future<String?> _extractEpubCover(
    Archive archive,
    String opfName,
    XmlDocument opf,
  ) async {
    try {
      final items = opf.findAllElements('item', namespace: '*').toList();
      final coverId = opf
          .findAllElements('meta', namespace: '*')
          .where((m) => m.getAttribute('name') == 'cover')
          .map((m) => m.getAttribute('content'))
          .firstOrNull;
      bool isImage(XmlElement i) =>
          (i.getAttribute('media-type') ?? '').startsWith('image/');
      final item = items
              .where((i) =>
                  (i.getAttribute('properties') ?? '').contains('cover-image'))
              .firstOrNull ??
          items
              .where((i) => i.getAttribute('id') == coverId && isImage(i))
              .firstOrNull ??
          items
              .where((i) =>
                  isImage(i) &&
                  (i.getAttribute('href') ?? '').toLowerCase().contains('cover'))
              .firstOrNull;
      final href = item?.getAttribute('href');
      if (href == null) return null;
      final slash = opfName.lastIndexOf('/');
      final base = slash < 0 ? '' : opfName.substring(0, slash + 1);
      final target = Uri.parse(base).resolve(Uri.decodeFull(href)).path;
      final full = Uri.decodeFull(target);
      for (final f in archive) {
        if (f.isFile && f.name == full) {
          final out = File(
              '${Directory.systemTemp.path}/cover_${_uuid.v4()}.${full.split('.').last}');
          await out.writeAsBytes(f.content as List<int>);
          return out.path;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Runs the complete 5-step Cleanbook offline cleaning pipeline with live progress callbacks.
  Future<ProcessingSnapshot> run({
    required String sessionId,
    required String filePath,
    required String fileName,
    required CleanbookMetadata metadata,
    required CleaningOptions options,
    required List<CustomReplaceRule> customRules,
    required List<ErrorMemoryRule> errorMemoryRules,
    required bool applyErrorMemory,
    required void Function(ProcessingSnapshot snapshot) onUpdate,
    required bool Function() isCancelled,
  }) async {
    final extIdx = fileName.lastIndexOf('.');
    final ext =
        extIdx > 0 ? fileName.substring(extIdx + 1).toUpperCase() : 'EPUB';

    final stepStates = <PipelineStep, StepState>{
      for (final s in PipelineStep.values) s: StepState.pending,
    };

    var snap = ProcessingSnapshot(
      sessionId: sessionId,
      phase: ProcessingPhase.running,
      sourceFileName: fileName,
      sourceFilePath: filePath,
      sourceType: ext,
      metadata: metadata,
      progressFraction: 0.04,
      statusDetail: 'Đang giải nén và phân tích cấu trúc sách…',
      stepStates: Map<PipelineStep, StepState>.from(stepStates),
    );
    onUpdate(snap);

    try {
      // -----------------------------------------------------------------------
      // STEP 0: UNPACK & BOOK CONTEXT DETECTION
      // -----------------------------------------------------------------------
      stepStates[PipelineStep.step0UnpackContext] = StepState.running;
      snap = snap.copyWith(
        progressFraction: 0.10,
        statusDetail: 'Bước 0/4: Đang giải nén & nhận diện thể loại, tên riêng…',
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (isCancelled()) return snap.copyWith(phase: ProcessingPhase.cancelled);

      final rawChapters = await _extractChaptersFromFile(
        filePath: filePath,
        ext: ext.toLowerCase(),
        fallbackTitle: metadata.title,
      );
      final bookContext = _detectBookContext(rawChapters, metadata);
      final properNounSet = bookContext.properNouns.toSet();

      stepStates[PipelineStep.step0UnpackContext] = StepState.completed;
      var stats = CleaningStats(totalChapters: rawChapters.length);
      snap = snap.copyWith(
        progressFraction: 0.22,
        stats: stats,
        bookContext: bookContext,
        tocMissingWarning: rawChapters.length <= 1,
        regenerateToc: rawChapters.length <= 1,
        stepStates: Map.from(stepStates),
        statusDetail:
            'Đã nạp ${rawChapters.length} chương · Bảo vệ ${properNounSet.length} tên riêng.',
      );
      onUpdate(snap);

      // Working copies per chapter
      final workingParagraphs =
          rawChapters.map((c) => List<String>.from(c.originalParagraphs)).toList();

      // -----------------------------------------------------------------------
      // STEP 1: CLEAN JUNK LINKS, ADS & BROKEN FOOTNOTES
      // -----------------------------------------------------------------------
      stepStates[PipelineStep.step1CleanJunk] = StepState.running;
      snap = snap.copyWith(
        progressFraction: 0.34,
        statusDetail: 'Bước 1/4: Đang dọn link quảng cáo, tiêu đề rác & chú thích…',
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (isCancelled()) return snap.copyWith(phase: ProcessingPhase.cancelled);

      int junkCount = 0;
      int footnoteCount = 0;
      if (options.cleanLinks) {
        for (var ci = 0; ci < workingParagraphs.length; ci++) {
          final paras = workingParagraphs[ci];
          for (var pi = 0; pi < paras.length; pi++) {
            var line = paras[pi];
            for (final rx in _junkPatterns) {
              if (rx.hasMatch(line)) {
                line = line.replaceAll(rx, '').trim();
                junkCount++;
              }
            }
            if (_footnoteNoiseRegex.hasMatch(line)) {
              line = line.replaceAll(_footnoteNoiseRegex, '').trim();
              footnoteCount++;
            }
            paras[pi] = line;
          }
        }
      }
      stepStates[PipelineStep.step1CleanJunk] = StepState.completed;
      stats = stats.copyWith(
        junkLinksRemoved: junkCount,
        footnotesRemoved: footnoteCount,
      );
      snap = snap.copyWith(
        progressFraction: 0.48,
        stats: stats,
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);

      // -----------------------------------------------------------------------
      // STEP 2: UNIFY FONTS, UNICODE, DIALOGUE & MERGE BROKEN PARAGRAPHS
      // -----------------------------------------------------------------------
      stepStates[PipelineStep.step2UnifyFont] = StepState.running;
      snap = snap.copyWith(
        progressFraction: 0.56,
        statusDetail: 'Bước 2/4: Chuẩn hóa phông chữ, hội thoại & tối ưu nội dung…',
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (isCancelled()) return snap.copyWith(phase: ProcessingPhase.cancelled);

      int unicodeFixed = 0;
      int dialogueFixed = 0;
      int mergedCount = 0;
      for (var ci = 0; ci < workingParagraphs.length; ci++) {
        final paras = workingParagraphs[ci];
        for (var pi = 0; pi < paras.length; pi++) {
          var line = paras[pi];
          if (options.fixFonts) {
            final sanitized = line
                .replaceAll('\u00A0', ' ')
                .replaceAll('\u200B', '')
                .replaceAll('\uFEFF', '')
                .replaceAll('``', '“')
                .replaceAll("''", '”');
            if (sanitized != line) {
              unicodeFixed++;
              line = sanitized;
            }
          }
          if (options.optimizeContent) {
            final dFixed = _formatDialogue(line);
            if (dFixed != line) {
              dialogueFixed++;
              line = dFixed;
            }
          }
          paras[pi] = line;
        }
        // Check adjacent split-line merges cleanly (keep length parity for compare mode by flagging)
        if (options.optimizeContent && paras.length > 1) {
          for (var pi = 0; pi < paras.length - 1; pi++) {
            final curr = paras[pi].trim();
            final next = paras[pi + 1].trim();
            if (curr.length > 25 &&
                next.isNotEmpty &&
                !RegExp(r'[.!?"”»…:\-]$').hasMatch(curr) &&
                RegExp(r'^[a-zàáảãạăâđèéêìíòóôơùúưỳ]').hasMatch(next)) {
              paras[pi] = '$curr $next';
              paras[pi + 1] = '';
              mergedCount++;
            }
          }
        }
      }

      stepStates[PipelineStep.step2UnifyFont] = StepState.completed;
      stats = stats.copyWith(
        unicodeSanitized: unicodeFixed,
        dialoguesFormatted: dialogueFixed,
        mergedParagraphs: mergedCount,
      );
      snap = snap.copyWith(
        progressFraction: 0.68,
        stats: stats,
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);

      // -----------------------------------------------------------------------
      // STEP 3: WHITESPACE, PUNCTUATION & CUSTOM / ERROR MEMORY RULES
      // -----------------------------------------------------------------------
      stepStates[PipelineStep.step3NormalizeWhitespace] = StepState.running;
      snap = snap.copyWith(
        progressFraction: 0.74,
        statusDetail: 'Bước 3/4: Sửa lỗi dính chữ, khoảng trắng & dấu câu…',
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (isCancelled()) return snap.copyWith(phase: ProcessingPhase.cancelled);

      int whitespaceFixed = 0;
      for (var ci = 0; ci < workingParagraphs.length; ci++) {
        final paras = workingParagraphs[ci];
        for (var pi = 0; pi < paras.length; pi++) {
          var line = paras[pi];
          if (line.isEmpty) continue;
          if (options.fixWhitespace) {
            final repaired = repairVietnameseSpacing(line);
            if (repaired != line) {
              whitespaceFixed++;
              line = repaired;
            }
          }
          // Apply custom replace rules
          for (final rule in customRules) {
            if (rule.findText.isNotEmpty && line.contains(rule.findText)) {
              line = line.replaceAll(rule.findText, rule.replaceText);
              whitespaceFixed++;
            }
          }
          // Apply learned error memory rules if auto-apply is ON
          if (applyErrorMemory) {
            for (final mem in errorMemoryRules) {
              if (mem.wrongText.isNotEmpty && line.contains(mem.wrongText)) {
                line = line.replaceAll(mem.wrongText, mem.correctText);
                whitespaceFixed++;
              }
            }
          }
          paras[pi] = line;
        }
      }

      stepStates[PipelineStep.step3NormalizeWhitespace] = StepState.completed;
      stats = stats.copyWith(whitespaceFixes: whitespaceFixed);
      snap = snap.copyWith(
        progressFraction: 0.84,
        stats: stats,
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);

      // -----------------------------------------------------------------------
      // STEP 4: VIETNAMESE PROOFREADING, LAYER 2 SUSPICIOUS SCAN & DIFFS
      // -----------------------------------------------------------------------
      stepStates[PipelineStep.step4ProofreadPack] = StepState.running;
      snap = snap.copyWith(
        progressFraction: 0.90,
        statusDetail: 'Bước 4/4: Hiệu đính chính tả tiếng Việt & lập bảng đối chiếu…',
        stepStates: Map.from(stepStates),
      );
      onUpdate(snap);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (isCancelled()) return snap.copyWith(phase: ProcessingPhase.cancelled);

      final groupedCounts = <String, _SpellingAccumulator>{};
      final suspiciousList = <SuspiciousSentenceEntry>[];
      int spellingCount = 0;
      int layer2Count = 0;
      final scanner =
          options.enableSemanticLayer2 ? await SemanticScanner.load() : null;

      for (var ci = 0; ci < workingParagraphs.length; ci++) {
        final chapTitle = rawChapters[ci].title;
        final paras = workingParagraphs[ci];
        for (var pi = 0; pi < paras.length; pi++) {
          var line = paras[pi];
          if (line.isEmpty) continue;

          if (options.fixSpelling) {
            final proof = _proofreadVietnameseLine(
              line: line,
              protectedProperNouns: properNounSet,
              accumulator: groupedCounts,
            );
            if (proof.changed) {
              line = proof.result;
              spellingCount += proof.fixCount;
            }
          }

          if (scanner != null) {
            final flagged = scanner.scan(
              chapterIndex: ci,
              chapterTitle: chapTitle,
              paragraphIndex: pi,
              line: line,
              protectedProperNouns: properNounSet,
            );
            if (flagged != null) {
              suspiciousList.add(flagged);
              layer2Count++;
            }
          }

          paras[pi] = line;
        }
      }

      // Build final chapters + DiffEntry list
      final finalChapters = <ManualChapterContent>[];
      final diffs = <DiffEntry>[];

      for (var ci = 0; ci < rawChapters.length; ci++) {
        final origParas = rawChapters[ci].originalParagraphs;
        final currParas = workingParagraphs[ci];
        final chapTitle = rawChapters[ci].title;

        for (var pi = 0; pi < origParas.length && pi < currParas.length; pi++) {
          final orig = origParas[pi].trim();
          final curr = currParas[pi].trim();
          if (orig != curr) {
            diffs.add(
              DiffEntry(
                id: 'diff_${ci}_$pi',
                chapterIndex: ci,
                chapterTitle: chapTitle,
                paragraphIndex: pi,
                originalText: orig,
                cleanedText: curr,
                reason: curr.isEmpty
                    ? 'Đã dọn dòng rác / nối đoạn'
                    : 'Chuẩn hóa văn bản & chính tả',
                accepted: true,
              ),
            );
          }
        }

        finalChapters.add(
          ManualChapterContent(
            index: ci,
            title: chapTitle,
            originalParagraphs: origParas,
            currentParagraphs: currParas,
          ),
        );
      }

      final groupedFixes = groupedCounts.entries.map((e) {
        final acc = e.value;
        return GroupedSpellingFix(
          id: 'grp_${e.key}',
          wrongWord: acc.wrong,
          correctWord: acc.correct,
          occurrenceCount: acc.count,
          sourceLabel: acc.sourceLabel,
          sampleContext: acc.sample,
          selected: true,
        );
      }).toList()
        ..sort((a, b) => b.occurrenceCount.compareTo(a.occurrenceCount));

      stepStates[PipelineStep.step4ProofreadPack] = StepState.completed;
      stats = stats.copyWith(
        spellingFixes: spellingCount,
        semanticLayer2Fixes: layer2Count,
      );

      snap = snap.copyWith(
        phase: ProcessingPhase.completed,
        progressFraction: 1.0,
        statusDetail:
            'Hoàn tất làm sạch ${finalChapters.length} chương (${stats.totalFixes} điểm xử lý).',
        stepStates: Map.from(stepStates),
        stats: stats,
        chapters: finalChapters,
        diffs: diffs,
        groupedSpellingFixes: groupedFixes,
        suspiciousSentences: suspiciousList,
      );
      onUpdate(snap);
      return snap;
    } catch (e) {
      return snap.copyWith(
        phase: ProcessingPhase.error,
        errorMessage: 'Không thể xử lý tệp sách: $e',
      );
    }
  }

  /// Vietnamese Spacing & Punctuation Repair (used by Step 3, Manual Editor & Self-Test).
  static String repairVietnameseSpacing(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;

    // 1. Collapse repeated spaces/tabs
    s = s.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    // 2. Remove space before punctuation
    s = s.replaceAll(RegExp(r'\s+([,.;:!?])'), r'$1');
    // 3. Ensure single space after punctuation when followed by a letter
    s = s.replaceAllMapped(
      RegExp(
          r'([,.;:!?])([A-Za-zÀ-ỹĐđ])'),
      (m) => '${m.group(1)} ${m.group(2)}',
    );
    // 4. Split camelCase glued words (e.g. "bànTay" -> "bàn Tay")
    s = s.replaceAllMapped(
      _camelGluedRegex,
      (m) => '${m.group(1)} ${m.group(2)}',
    );
    // 5. Split known glued Vietnamese compound pairs
    _gluedVietnameseDict.forEach((glued, fixed) {
      final rx = RegExp(glued, caseSensitive: false);
      if (rx.hasMatch(s)) {
        s = s.replaceAllMapped(rx, (m) {
          final matched = m.group(0)!;
          if (matched.isNotEmpty &&
              matched[0] == matched[0].toUpperCase() &&
              matched[0] != matched[0].toLowerCase()) {
            return fixed[0].toUpperCase() + fixed.substring(1);
          }
          return fixed;
        });
      }
    });
    // 6. Clean spaces inside parentheses/quotes
    s = s.replaceAll(RegExp(r'\(\s+'), '(');
    s = s.replaceAll(RegExp(r'\s+\)'), ')');
    return s.trim();
  }

  /// 5-test Vietnamese Spacing Self-Test Suite matching Cleanbook Settings.
  static List<SpacingSelfTestResult> runSpacingSelfTests() {
    const cases = [
      (
        'Test 1: Dính từ ghép phổ biến',
        'Hắn khôngthể tin vào ánhmắt củamình.',
        'Hắn không thể tin vào ánh mắt của mình.',
      ),
      (
        'Test 2: Dấu câu dính chữ sau',
        'Trời tối rồi,chúng ta về thôi!Nhanh lên.',
        'Trời tối rồi, chúng ta về thôi! Nhanh lên.',
      ),
      (
        'Test 3: Khoảng trắng thừa trước dấu câu',
        'Tại sao vậy ? Tôi không biết , thật đấy .',
        'Tại sao vậy? Tôi không biết, thật đấy.',
      ),
      (
        'Test 4: Dính chữ hoa giữa câu (CamelCase)',
        'Cậu cầm lấy bànTay của cô ấy.',
        'Cậu cầm lấy bàn Tay của cô ấy.',
      ),
      (
        'Test 5: Nhiều khoảng trắng & ngoặc đơn',
        'Thời   gian   (   đêm khuya   )   trôi thật chậm.',
        'Thời gian (đêm khuya) trôi thật chậm.',
      ),
    ];

    return cases.map((c) {
      final actual = repairVietnameseSpacing(c.$2);
      return SpacingSelfTestResult(
        name: c.$1,
        input: c.$2,
        expected: c.$3,
        actual: actual,
        passed: actual == c.$3,
      );
    }).toList();
  }

  /// Scans chapter(s) for spacing repair suggestions for the Manual Editor Spacing Dialog.
  static List<SpacingChangeItem> scanSpacingChanges({
    required List<ManualChapterContent> chapters,
    required int currentChapterIndex,
    required SpacingRepairScope scope,
  }) {
    final results = <SpacingChangeItem>[];
    final indices = scope == SpacingRepairScope.currentChapter
        ? [currentChapterIndex.clamp(0, chapters.length - 1)]
        : List.generate(chapters.length, (i) => i);

    for (final ci in indices) {
      final chap = chapters[ci];
      for (var pi = 0; pi < chap.currentParagraphs.length; pi++) {
        final before = chap.currentParagraphs[pi];
        if (before.trim().isEmpty) continue;
        final after = repairVietnameseSpacing(before);
        if (after != before) {
          results.add(
            SpacingChangeItem(
              id: 'sp_${ci}_$pi',
              chapterIndex: ci,
              chapterTitle: chap.title,
              paragraphIndex: pi,
              before: before,
              after: after,
              accepted: true,
            ),
          );
        }
      }
    }
    return results;
  }

  /// Builds a valid, clean EPUB 3.0 archive on disk from edited/cleaned chapters.
  Future<File> buildCleanEpubFile({
    required File targetFile,
    required CleanbookMetadata metadata,
    required List<ManualChapterContent> chapters,
  }) async {
    final archive = Archive();

    void addText(String path, String content, {bool compress = true}) {
      final data = utf8.encode(content);
      final f = ArchiveFile(path, data.length, data);
      if (!compress) f.compression = CompressionType.none;
      archive.addFile(f);
    }

    addText('mimetype', 'application/epub+zip', compress: false);
    addText(
      'META-INF/container.xml',
      '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''',
    );

    final manifestBuf = StringBuffer();
    var coverMeta = '';
    final coverPath = metadata.coverPath;
    if (coverPath != null && await File(coverPath).exists()) {
      final bytes = await File(coverPath).readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final name = png ? 'cover.png' : 'cover.jpg';
      archive.addFile(ArchiveFile('OEBPS/$name', bytes.length, bytes));
      manifestBuf.writeln(
          '    <item id="cover-img" href="$name" media-type="image/${png ? 'png' : 'jpeg'}" properties="cover-image"/>');
      coverMeta = '\n    <meta name="cover" content="cover-img"/>';
    }
    final spineBuf = StringBuffer();
    final navBuf = StringBuffer();

    for (var i = 0; i < chapters.length; i++) {
      final chap = chapters[i];
      final id = 'chap_${i + 1}';
      final href = '$id.xhtml';
      final escapedTitle = _xmlEscape(chap.title);
      final bodyParas = chap.currentParagraphs
          .where((p) => p.trim().isNotEmpty)
          .map((p) => '  <p>${_xmlEscape(p.trim())}</p>')
          .join('\n');

      addText(
        'OEBPS/$href',
        '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="${metadata.language}">
<head><title>$escapedTitle</title><meta charset="utf-8"/></head>
<body>
  <h1>$escapedTitle</h1>
$bodyParas
</body>
</html>''',
      );

      manifestBuf
          .writeln('    <item id="$id" href="$href" media-type="application/xhtml+xml"/>');
      spineBuf.writeln('    <itemref idref="$id"/>');
      navBuf.writeln('      <li><a href="$href">$escapedTitle</a></li>');
    }

    addText(
      'OEBPS/nav.xhtml',
      '''<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head><title>Mục lục</title><meta charset="utf-8"/></head>
<body>
  <nav epub:type="toc">
    <h1>Mục lục</h1>
    <ol>
$navBuf    </ol>
  </nav>
</body>
</html>''',
    );

    final bookUid = _uuid.v4();
    addText(
      'OEBPS/content.opf',
      '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="bookid">urn:uuid:$bookUid</dc:identifier>
    <dc:title>${_xmlEscape(metadata.title)}</dc:title>
    <dc:creator>${_xmlEscape(metadata.author)}</dc:creator>
    <dc:language>${metadata.language}</dc:language>$coverMeta
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
$manifestBuf  </manifest>
  <spine>
$spineBuf  </spine>
</package>''',
    );

    final encoded = ZipEncoder().encode(archive);
    if (!await targetFile.parent.exists()) {
      await targetFile.parent.create(recursive: true);
    }
    await targetFile.writeAsBytes(encoded);
    return targetFile;
  }

  // ---------------------------------------------------------------------------
  // INTERNAL HELPERS
  // ---------------------------------------------------------------------------

  Future<List<ManualChapterContent>> _extractChaptersFromFile({
    required String filePath,
    required String ext,
    required String fallbackTitle,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return [
        ManualChapterContent(
          index: 0,
          title: fallbackTitle,
          originalParagraphs: ['Không tìm thấy dữ liệu tệp gốc tại $filePath.'],
          currentParagraphs: ['Không tìm thấy dữ liệu tệp gốc tại $filePath.'],
        ),
      ];
    }

    if (ext == 'epub') {
      final bytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final htmlEntries = archive
          .where((e) =>
              e.isFile &&
              (e.name.toLowerCase().endsWith('.xhtml') ||
                  e.name.toLowerCase().endsWith('.html') ||
                  e.name.toLowerCase().endsWith('.htm')))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      final chapters = <ManualChapterContent>[];
      for (final entry in htmlEntries) {
        final raw = utf8.decode(entry.content as List<int>, allowMalformed: true);
        final paras = _extractHtmlParagraphs(raw);
        if (paras.isEmpty) continue;
        final idx = chapters.length;
        final title = paras.first.length <= 85 ? paras.first : 'Chương ${idx + 1}';
        chapters.add(
          ManualChapterContent(
            index: idx,
            title: title,
            originalParagraphs: paras,
            currentParagraphs: List<String>.from(paras),
          ),
        );
      }
      if (chapters.isNotEmpty) return chapters;
    }

    if (const ['mobi', 'azw3', 'fb2'].contains(ext)) {
      final bytes = await file.readAsBytes();
      final parsed = ext == 'fb2'
          ? parseFb2(bytes, fallbackTitle)
          : parseMobi(bytes, fallbackTitle);
      if (parsed.isNotEmpty) {
        return [
          for (var i = 0; i < parsed.length; i++)
            ManualChapterContent(
              index: i,
              title: parsed[i].title,
              originalParagraphs: parsed[i].paragraphs,
              currentParagraphs: List<String>.from(parsed[i].paragraphs),
            ),
        ];
      }
    }

    if (ext == 'txt') {
      final raw = await file.readAsString();
      final lines = raw
          .replaceAll('\r\n', '\n')
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (lines.isNotEmpty) {
        const chunk = 40;
        final chapters = <ManualChapterContent>[];
        for (var i = 0; i < lines.length; i += chunk) {
          final end = (i + chunk).clamp(0, lines.length);
          final slice = lines.sublist(i, end);
          final idx = chapters.length;
          chapters.add(
            ManualChapterContent(
              index: idx,
              title: idx == 0 ? fallbackTitle : 'Chương ${idx + 1}',
              originalParagraphs: slice,
              currentParagraphs: List<String>.from(slice),
            ),
          );
        }
        return chapters;
      }
    }

    if (ext == 'pdf') {
      final parsed = await readPdfChapters(filePath, fallbackTitle);
      if (parsed.isEmpty) {
        throw const FormatException(
            'PDF này là ảnh quét, không có lớp chữ để làm sạch.');
      }
      return [
        for (var i = 0; i < parsed.length; i++)
          ManualChapterContent(
            index: i,
            title: parsed[i].title,
            originalParagraphs: parsed[i].paragraphs,
            currentParagraphs: List<String>.from(parsed[i].paragraphs),
          ),
      ];
    }

    // Định dạng chưa hỗ trợ: báo lỗi thay vì tạo nội dung giả.
    throw FormatException(
        'Chưa đọc được nội dung tệp ${ext.toUpperCase()} này.');
  }

  List<String> _extractHtmlParagraphs(String html) {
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

  BookContextInfo _detectBookContext(
    List<ManualChapterContent> chapters,
    CleanbookMetadata meta,
  ) {
    final sampleText = chapters
        .take(5)
        .expand((c) => c.originalParagraphs.take(15))
        .join(' ');
    final lower = sampleText.toLowerCase();

    String genre = meta.genre.trim().isNotEmpty ? meta.genre.trim() : 'Văn học';
    if (lower.contains('linh khí') ||
        lower.contains('tu luyện') ||
        lower.contains('đan điền') ||
        lower.contains('kiếm khí')) {
      genre = 'Tiên hiệp / Huyền huyễn';
    } else if (lower.contains('thám tử') ||
        lower.contains('hiện trường') ||
        lower.contains('hung thủ')) {
      genre = 'Trinh thám';
    } else if (lower.contains('tổng tài') || lower.contains('hôn lễ')) {
      genre = 'Ngôn tình';
    } else if (lower.contains('chiến hạm') || lower.contains('hành tinh')) {
      genre = 'Khoa học viễn tưởng';
    }

    // Extract recurring multi-word capitalized Vietnamese proper nouns
    final freq = <String, int>{};
    final properRx = RegExp(
      r'\b([A-ZÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬĐÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ][a-zà-ỹđ]+(?:\s+[A-ZÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬĐÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ][a-zà-ỹđ]+){1,2})\b',
    );
    for (final m in properRx.allMatches(sampleText)) {
      final token = m.group(1)!;
      if (token.startsWith('Chương ') || token.startsWith('Phần ')) continue;
      freq[token] = (freq[token] ?? 0) + 1;
    }
    final nouns = freq.entries
        .where((e) => e.value >= 2)
        .map((e) => e.key)
        .take(30)
        .toList();

    return BookContextInfo(genre: genre, properNouns: nouns);
  }

  String _formatDialogue(String line) {
    final trimmed = line.trim();
    if (trimmed.startsWith('--') && !trimmed.startsWith('---')) {
      return '— ${trimmed.substring(2).trimLeft()}';
    }
    if (trimmed.startsWith('-') && trimmed.length > 2 && trimmed[1] != ' ') {
      return '- ${trimmed.substring(1).trimLeft()}';
    }
    return trimmed;
  }

  ({String result, bool changed, int fixCount}) _proofreadVietnameseLine({
    required String line,
    required Set<String> protectedProperNouns,
    required Map<String, _SpellingAccumulator> accumulator,
  }) {
    var out = line;
    var fixes = 0;

    _vietnameseTypoMap.forEach((wrong, correct) {
      if (wrong == correct) return;
      final rx = RegExp(
        '(?<![A-Za-zÀ-ỹĐđ])${RegExp.escape(wrong)}(?![A-Za-zÀ-ỹĐđ])',
        caseSensitive: false,
      );
      if (rx.hasMatch(out)) {
        out = out.replaceAllMapped(rx, (m) {
          final original = m.group(0)!;
          if (protectedProperNouns.any((n) => n.contains(original))) {
            return original;
          }
          fixes++;
          final replacement =
              original[0] == original[0].toUpperCase() &&
                      original[0] != original[0].toLowerCase()
                  ? correct[0].toUpperCase() + correct.substring(1)
                  : correct;
          final key = '${wrong.toLowerCase()}->$correct';
          final existing = accumulator[key];
          if (existing == null) {
            accumulator[key] = _SpellingAccumulator(
              wrong: wrong,
              correct: correct,
              count: 1,
              sourceLabel: 'Từ điển TV',
              sample: line.length > 90 ? '${line.substring(0, 90)}…' : line,
            );
          } else {
            existing.count++;
          }
          return replacement;
        });
      }
    });

    return (result: out, changed: fixes > 0, fixCount: fixes);
  }

  String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class _SpellingAccumulator {
  _SpellingAccumulator({
    required this.wrong,
    required this.correct,
    required this.count,
    required this.sourceLabel,
    required this.sample,
  });

  final String wrong;
  final String correct;
  int count;
  final String sourceLabel;
  final String sample;
}
