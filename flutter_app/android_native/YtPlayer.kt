package com.booknew.booknew

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-6] =====
// WebView ẩn chạy trình phát YouTube, KHÔNG báo "bị ẩn" khi thoát app hay tắt
// màn hình nên tiếng vẫn phát. Lý do phải viết Kotlin: cần ghi đè
// onWindowVisibilityChanged của WebView, gói flutter_inappwebview không cho.
// Trang HTML và các script vẫn nằm trong Dart (yt_web_player.dart).
// Khi làm iOS phải viết lại bằng Swift, xem GHI_CHU_IOS.md cùng thư mục.

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.os.Build
import android.view.View
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream

private class BackgroundWebView(context: Context) : WebView(context) {
    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(View.VISIBLE)
    }
}

object YtPlayer {
    private var web: WebView? = null
    private var channel: MethodChannel? = null

    fun register(activity: Activity, messenger: BinaryMessenger) {
        val ch = MethodChannel(messenger, "booknew/yt")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        start(
                            activity,
                            call.argument<String>("html")!!,
                            call.argument<String>("origin")!!,
                            call.argument<List<String>>("scripts") ?: emptyList(),
                            call.argument<List<String>>("block") ?: emptyList(),
                        )
                        result.success(null)
                    }
                    "eval" -> {
                        web?.evaluateJavascript(call.argument<String>("js")!!, null)
                        result.success(null)
                    }
                    "dispose" -> {
                        dispose()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("yt", e.message, null)
            }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun start(
        activity: Activity,
        html: String,
        origin: String,
        scripts: List<String>,
        block: List<String>,
    ) {
        dispose()
        val view = BackgroundWebView(activity)
        view.settings.javaScriptEnabled = true
        view.settings.domStorageEnabled = true
        view.settings.mediaPlaybackRequiresUserGesture = false
        // Giữ tiến trình dựng trang ở mức ưu tiên cao dù không nhìn thấy.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            view.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false)
        }
        view.addJavascriptInterface(Bridge(activity), "bnYt")
        // Chạy script trước mọi thứ trong MỌI khung, kể cả khung nhúng YouTube.
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            for (s in scripts) WebViewCompat.addDocumentStartJavaScript(view, s, setOf("*"))
        }
        val rules = block.map { Regex(it) }
        view.webChromeClient = WebChromeClient()
        view.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                v: WebView,
                request: WebResourceRequest,
            ): WebResourceResponse? {
                val url = request.url.toString()
                if (rules.none { it.matches(url) }) return null
                return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
            }

            override fun onRenderProcessGone(v: WebView, detail: RenderProcessGoneDetail): Boolean {
                if (web === v) {
                    dispose(notify = true)
                }
                return true
            }
        }
        val d = activity.resources.displayMetrics.density
        activity.findViewById<ViewGroup>(android.R.id.content)
            .addView(view, 0, FrameLayout.LayoutParams((360 * d).toInt(), (203 * d).toInt()))
        view.loadDataWithBaseURL(origin, html, "text/html", "utf-8", null)
        web = view
    }

    /** [notify]: báo cho Dart biết trình phát bị hủy ngoài ý muốn, lần sau dựng lại. */
    fun dispose(notify: Boolean = false) {
        val v = web ?: return
        web = null
        if (notify) channel?.invokeMethod("gone", null)
        (v.parent as? ViewGroup)?.removeView(v)
        v.destroy()
    }

    private class Bridge(private val activity: Activity) {
        @JavascriptInterface
        fun post(json: String) {
            activity.runOnUiThread { channel?.invokeMethod("message", json) }
        }
    }
}
