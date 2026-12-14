package com.example.wde

/**
 * "Thư viện" dấu hiệu nút sang chương: thuộc tính chuẩn, tên class/id, chữ, mũi tên và icon.
 * Chỉ chạy khi bộ tìm theo chữ không thấy nút. Muốn thêm kiểu nút mới thì thêm vào các danh sách dưới đây.
 */
object WdeNextButtonLibrary {

    /** Phần JS dùng chung cho tìm nút và kiểm tra điểm chạm. */
    private val COMMON_JS: String = """
            var WORDS = /^\W*(chương sau|chương tiếp( theo)?|chương kế( tiếp)?|trang sau|trang tiếp|tiếp theo|tiếp|sau|next( chapter| chap| page)?|下一章|下一页|下一頁|다음|次へ)\W*$/i;
            var NAMES = /(^|[\s_-])(next[_-]?(chap(ter)?|page)?|(chap(ter)?|page|nav|navi|btn|button)[_-]?next|nextchap(ter)?)($|[\s_-])/i;
            var LABELS = /(chương sau|chương tiếp|trang sau|trang tiếp|tiếp theo|\bnext\b|下一章|下一页|下一頁)/i;
            var ARROWS = /^\s*(›|❯|⟩|→|➔|➜|➤|⇒|▶|►|⏵|>)\s*$/;
            var WEAK_ARROWS = /^\s*(»|>>|⏭|⏩)\s*$/;
            var ICONS = /(fa-(angle|chevron|arrow|caret|long-arrow)-(circle-)?right|fa-arrow-right-long|glyphicon-(chevron|menu|arrow|triangle)-right|(icon|ico|bi|ri|ti|mdi|lucide|feather)[_-](chevron|arrow|angle|caret)[_-]?(circle-)?right|icon[_-]next|arrow[_-]next)/i;
            var MATERIAL = /^(chevron_right|navigate_next|arrow_forward(_ios)?|arrow_right(_alt)?|keyboard_arrow_right|east)$/;
            var BACK = /(prev|trước|truoc|quay lại|trở lại|previous|arrow[_-]left|chevron[_-]left|angle[_-]left|上一章|上一页)/i;
            var BACK_ARROWS = /^\s*(«|‹|❮|⟨|←|⇐|◀|◄|⏴|<<|<|⏮|⏪)/;

            function attr(el, name) { return (el.getAttribute && el.getAttribute(name)) || ''; }
            function classes(el) { var c = el.className; return typeof c === 'string' ? c : attr(el, 'class'); }
            function visible(el) {
              var st = window.getComputedStyle(el);
              if (!st || st.display === 'none' || st.visibility === 'hidden' || st.opacity === '0') return false;
              var r = el.getBoundingClientRect();
              return r.width >= 8 && r.height >= 8;
            }

            // Thanh đầu trang dính theo màn hình: cuộn tới đâu nó cũng ở trên cùng
            function isTopBar(el) {
              var vh = window.innerHeight || 640;
              for (var p = el; p && p !== document.body && p.nodeType === 1; p = p.parentElement) {
                var pos = window.getComputedStyle(p).position;
                if ((pos === 'fixed' || pos === 'sticky') && p.getBoundingClientRect().top < vh * 0.3) return true;
              }
              return false;
            }
            function pageHeight() {
              return Math.max(document.body.scrollHeight, document.documentElement.scrollHeight, window.innerHeight || 640);
            }
            // Điểm nhận diện "nút sang chương"; 0 = không phải
            function nextScore(el) {
              if (!visible(el) || el.disabled || attr(el, 'aria-disabled') === 'true') return 0;
              if (/(^|\s)(disabled|is-disabled)(\s|$)/i.test(classes(el) + ' ' + classes(el.parentElement || el))) return 0;
              if (el.closest('header, .swiper, .carousel, .slick-slider, .slider, .banner') || isTopBar(el)) return 0;

              var text = String(el.innerText || el.textContent || el.value || '').replace(/\s+/g, ' ').trim();
              if (text.length > 40) return 0;
              var label = attr(el, 'aria-label') + ' ' + attr(el, 'title');
              var inner = el.querySelectorAll('i, span, svg, use, img');
              var iconText = classes(el);
              var material = MATERIAL.test(text);
              for (var j = 0; j < inner.length && j < 6; j++) {
                var k = inner[j];
                iconText += ' ' + classes(k) + ' ' + attr(k, 'data-icon') + ' ' + attr(k, 'href') + ' ' + attr(k, 'xlink:href') + ' ' + attr(k, 'alt');
                if (MATERIAL.test(String(k.textContent || '').trim())) material = true;
              }
              if (BACK.test(text + ' ' + label + ' ' + el.id + ' ' + iconText) || BACK_ARROWS.test(text)) return 0;
              var href = el.href ? String(el.href) : '';
              if (/^https?:/.test(href) && new URL(href).origin !== window.location.origin) return 0;
              if (href && href === window.location.href.split('#')[0]) return 0;

              if (/(^|\s)next(\s|$)/i.test(attr(el, 'rel'))) return 100;
              if (WORDS.test(text)) return 90;
              if (NAMES.test(el.id) || NAMES.test(classes(el))) return 80;
              if (LABELS.test(label)) return 75;
              if (ARROWS.test(text)) return 60;
              if (material || ICONS.test(iconText)) return 50;
              if (WEAK_ARROWS.test(text)) return 30;
              return 0;
            }
    """.trimIndent()

    val FIND_AND_CLICK_JS: String = """
        (function() {
          try {
            $COMMON_JS

            var scrollY = window.scrollY || 0;
            var docH = pageHeight();
            var best = null, bestScore = 0, bestY = -1;
            var all = document.querySelectorAll('a, button, [role="button"], [onclick], input[type="button"], .btn');

            for (var i = 0; i < all.length; i++) {
              var el = all[i];
              var score = nextScore(el);
              if (!score) continue;
              // Chỉ nhận nút ở nửa dưới trang: nút/mũi tên đầu trang bị bỏ qua
              var y = el.getBoundingClientRect().top + scrollY;
              if (y < docH * 0.5) continue;
              if (score > bestScore || (score === bestScore && y > bestY)) { best = el; bestScore = score; bestY = y; }
            }

            if (!best) return JSON.stringify({ status: 'NOT_FOUND' });
            best.scrollIntoView({ block: 'center' });
            best.click();
            return JSON.stringify({ status: 'CLICKED', score: bestScore, label: best.id || classes(best) });
          } catch (e) {
            return JSON.stringify({ status: 'ERROR', error: String(e) });
          }
        })();
    """.trimIndent()

    /**
     * Kiểm tra điểm sắp chạm có đúng là nút sang chương không. Trả 'OK' mới được chạm.
     * Khung vẽ (canvas/iframe) không đọc được bên trong nên chỉ cho chạm ở nửa dưới màn hình.
     */
    fun verifyTapPointJs(relX: Float, relY: Float): String = """
        (function() {
          try {
            $COMMON_JS

            var x = (window.innerWidth || 360) * $relX;
            var y = (window.innerHeight || 640) * $relY;
            var hit = document.elementFromPoint(x, y);
            if (!hit) return 'NO';
            if (/^(CANVAS|IFRAME)$/.test(hit.tagName)) return $relY > 0.5 ? 'OK' : 'NO';
            var el = hit.closest('a, button, [role="button"], [onclick], input[type="button"], .btn');
            for (var p = hit; !el && p && p !== document.body; p = p.parentElement) {
              if (window.getComputedStyle(p).cursor === 'pointer') el = p;
            }
            if (!el || !nextScore(el)) return 'NO';
            if (el.getBoundingClientRect().top + (window.scrollY || 0) < pageHeight() * 0.5) return 'NO';
            return 'OK';
          } catch (e) {
            return 'NO';
          }
        })();
    """.trimIndent()
}
