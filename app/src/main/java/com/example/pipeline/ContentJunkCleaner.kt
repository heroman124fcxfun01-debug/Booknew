package com.example.pipeline

import org.jsoup.Jsoup
import org.jsoup.nodes.Document
import java.io.File

/**
 * Dọn rác nội dung dùng chung cho màn làm sạch tệp và nút làm sạch trong Thư viện:
 * chữ nút chuyển chương của app/web, link + quảng cáo, nối dòng bị ngắt, chương trùng y hệt.
 */
object ContentJunkCleaner {

    private const val MIN_DUPLICATE_CHAPTER_CHARS = 200

    private val strongNavToken = Regex(
        """(?iu)(?:chương|trang)\s+(?:sau|trước|tiếp theo|tiếp|kế tiếp|kế)|(?:next|previous|prev)(?:\s+(?:chapter|page))?|tạm dừng|quét tiếp|lưu"""
    )
    private val weakNavToken = Regex("""(?iu)mục lục|danh sách chương|trước|sau""")
    private val arrowChars = Regex("""[←→‹›«»<>⟵⟶⇐⇒▶◀►◄➔➜❮❯]+""")
    private val separators = Regex("""[\s|/\\\[\]()·•_–—-]+""")
    private val notNavStart = setOf('-', '–', '—', '"', '“', '\'', '‘')
    private val sentencePunct = setOf('.', '?', '!', '…', ':', ',', ';', '"', '”')
    private val headingLine = Regex("""(?iu)^\s*(?:chương|chuong|chapter|hồi|quyển|phần|tập)\s+[\dIVXLC]+.{0,80}$""")
    private val whitespace = Regex("""\s+""")

    /** Dòng chỉ gồm chữ của nút điều hướng, ví dụ "← Chương trước | Mục lục | Chương sau →". */
    fun isNavButtonLine(raw: String): Boolean {
        val text = raw.replace(' ', ' ').trim()
        if (text.isEmpty() || text.length > 60) return false
        if (text.first() in notNavStart || text.last() in sentencePunct) return false
        val hasArrow = arrowChars.containsMatchIn(text)
        var rest = arrowChars.replace(text, " ")
        val strong = strongNavToken.containsMatchIn(rest)
        rest = strongNavToken.replace(rest, " ")
        val weak = weakNavToken.containsMatchIn(rest)
        rest = weakNavToken.replace(rest, " ")
        if (separators.replace(rest, "").isNotEmpty()) return false
        return strong || (hasArrow && weak)
    }

    /** Xóa link và đoạn quảng cáo trong 1 đoạn chữ; trả về chuỗi rỗng nếu cả đoạn là rác. */
    fun stripLinksAndAds(text: String): String {
        val (adless, adHits) = AdCleaner.cleanPlainText(text)
        val source = if (adHits > 0) adless else text
        if (source.isBlank()) return ""
        val doc = Jsoup.parseBodyFragment("<p></p>")
        doc.selectFirst("p")?.text(source)
        val result = TextCleaningEngine.cleanJunkAndLinks(doc)
        return if (result.junkRemovedCount > 0) doc.selectFirst("p")?.text().orEmpty() else source
    }

    /** Xóa các dòng chữ nút điều hướng trong 1 chương XHTML. */
    fun removeNavButtonBlocks(doc: Document): Int {
        var removed = 0
        doc.body()?.select("p, div, li")?.toList()?.forEach { el ->
            if (el.children().any { it.tagName() in setOf("p", "div", "li", "img", "svg") }) return@forEach
            if (isNavButtonLine(el.text())) {
                el.remove()
                removed++
            }
        }
        return removed
    }

    /** Nối các dòng bị ngắt giữa câu (không kéo qua ảnh minh họa); dòng trống ở giữa bị bỏ. */
    fun mergeBrokenLines(paragraphs: List<String>, isMedia: (String) -> Boolean): List<String> {
        val out = ArrayList<String>(paragraphs.size)
        for (para in paragraphs) {
            if (para.isBlank()) continue
            val prev = out.lastOrNull()
            val isHeadingPair = prev != null && headingLine.matches(prev)
            if (prev != null && !isMedia(prev) && !isMedia(para) && !isHeadingPair &&
                ParagraphMerger.shouldMerge(prev, para)
            ) {
                val next = para.trim()
                val glue = if (next.first() == ',' || next.first() == ';') "" else " "
                out[out.lastIndex] = prev.trim() + glue + next
            } else {
                out.add(para)
            }
        }
        return out
    }

    /** Dấu vân tay nội dung chương; null nếu chương quá ngắn để kết luận là trùng. */
    fun chapterFingerprint(paragraphs: List<String>): String? {
        val body = paragraphs
            .map { whitespace.replace(it.replace(' ', ' '), " ").trim() }
            .filter { it.isNotEmpty() && !headingLine.matches(it) }
            .joinToString("\n")
        return body.takeIf { it.length >= MIN_DUPLICATE_CHAPTER_CHARS }
    }

    /** Map: vị trí chương bị trùng -> vị trí chương giống y hệt được giữ lại (bản đầu tiên). */
    fun findDuplicateChapters(fingerprints: List<String?>): Map<Int, Int> {
        val firstSeen = HashMap<String, Int>()
        val duplicates = LinkedHashMap<Int, Int>()
        fingerprints.forEachIndexed { idx, key ->
            if (key == null) return@forEachIndexed
            val kept = firstSeen.getOrPut(key) { idx }
            if (kept != idx) duplicates[idx] = kept
        }
        return duplicates
    }

    /** Xóa tệp của các chương trùng y hệt trong workspace đang làm sạch. */
    fun removeDuplicateChapters(workspace: PreparedWorkspace): PreparedWorkspace {
        val prints = workspace.chapters.map { chapter ->
            val file = File(chapter.filePath)
            if (!file.exists()) return@map null
            val body = Jsoup.parse(file, "UTF-8").body() ?: return@map null
            val lines = body.select("p, li, blockquote").map { it.text() } +
                body.select("img, image").map { it.attr("src") + it.attr("xlink:href") }
            chapterFingerprint(lines)
        }
        val duplicates = findDuplicateChapters(prints)
        if (duplicates.isEmpty()) return workspace

        val removed = duplicates.keys.map { workspace.chapters[it] }
        val removedNames = removed.map { it.fileName }.toSet()
        removed.forEach { File(it.filePath).delete() }
        val inspection = workspace.tocInspection?.let { toc ->
            toc.copy(originalEntries = toc.originalEntries.filterNot {
                it.href.substringAfterLast('/').substringBefore('#') in removedNames
            })
        }
        return workspace.copy(
            chapters = workspace.chapters.filterNot { it.fileName in removedNames },
            tocInspection = inspection
        )
    }
}
