package com.booknew.booknew

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

/** Được chép vào khung Android trong bước build (xem build-flutter-apk.yml). */
class MainActivity : FlutterActivity() {
    private companion object {
        const val WDE_ACTION = "com.booknew.WDE_ACTION"
        const val WDE_ID = 4720
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VieNeuNative.register(flutterEngine.dartExecutor.binaryMessenger)
        registerWdeNotice(flutterEngine)
        registerFiles(flutterEngine)
        ExtRuntime.register(this, flutterEngine.dartExecutor.binaryMessenger)
        val media = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booknew/media")
        MediaService.onAction = { action -> runOnUiThread { media.invokeMethod("action", action) } }
        media.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> MediaService.show(
                    applicationContext,
                    call.argument<String>("title") ?: "Booknew",
                    call.argument<String>("subtitle") ?: "",
                    call.argument<Boolean>("playing") == true,
                )
                "hide" -> MediaService.hide()
                "toBack" -> moveTaskToBack(true)
            }
            result.success(null)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booknew/audio")
            .setMethodCallHandler { call, result ->
                if (call.method != "toWav") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val input = call.argument<String>("input")!!
                val output = call.argument<String>("output")!!
                thread {
                    try {
                        toWav(input, output, 10)
                        runOnUiThread { result.success(output) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("audio", e.message, null) }
                    }
                }
            }
    }

    private var pendingAccess: MethodChannel.Result? = null

    private fun hasFileAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= 30) android.os.Environment.isExternalStorageManager()
        else checkSelfPermission("android.permission.WRITE_EXTERNAL_STORAGE") == PackageManager.PERMISSION_GRANTED

    private fun registerFiles(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "booknew/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAccess" -> result.success(hasFileAccess())
                "requestAccess" -> {
                    pendingAccess = result
                    if (Build.VERSION.SDK_INT >= 30) {
                        try {
                            startActivity(
                                Intent(
                                    android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                    android.net.Uri.parse("package:$packageName"),
                                ),
                            )
                        } catch (e: Exception) {
                            startActivity(Intent(android.provider.Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                        }
                    } else {
                        requestPermissions(arrayOf("android.permission.WRITE_EXTERNAL_STORAGE"), 77)
                    }
                }
                "path" -> result.success(
                    originalPath(
                        call.argument<String>("uri"),
                        call.argument<String>("name") ?: "",
                        call.argument<Number>("size")?.toLong() ?: -1L,
                    ),
                )
                "scan" -> {
                    android.media.MediaScannerConnection.scanFile(
                        applicationContext, arrayOf(call.argument<String>("path")), null, null,
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Người dùng quay lại từ màn cấp quyền.
    override fun onResume() {
        super.onResume()
        pendingAccess?.success(hasFileAccess())
        pendingAccess = null
    }

    /** Đổi content:// của bộ chọn tệp thành đường dẫn thật; chỉ nhận khi trùng tên. */
    private fun originalPath(uri: String?, name: String, size: Long): String? {
        fun match(path: String?): String? =
            path?.takeIf { File(it).isFile && File(it).name == name }

        fun query(selection: String, args: Array<String>): List<String> {
            val out = mutableListOf<String>()
            try {
                contentResolver.query(
                    android.provider.MediaStore.Files.getContentUri("external"),
                    arrayOf("_data"), selection, args, null,
                )?.use { c ->
                    while (c.moveToNext()) c.getString(0)?.let { out.add(it) }
                }
            } catch (_: Exception) {
            }
            return out
        }

        try {
            val u = uri?.let { android.net.Uri.parse(it) }
            if (u != null && u.scheme == "file") match(u.path)?.let { return it }
            if (u != null && android.provider.DocumentsContract.isDocumentUri(this, u)) {
                val id = android.provider.DocumentsContract.getDocumentId(u)
                if (u.authority == "com.android.externalstorage.documents") {
                    val volume = id.substringBefore(':')
                    val root = if (volume == "primary") {
                        android.os.Environment.getExternalStorageDirectory().absolutePath
                    } else {
                        "/storage/$volume"
                    }
                    match("$root/${id.substringAfter(':')}")?.let { return it }
                } else {
                    if (id.startsWith("raw:")) match(id.removePrefix("raw:"))?.let { return it }
                    id.substringAfter(':').toLongOrNull()?.let { media ->
                        match(query("_id=?", arrayOf("$media")).firstOrNull())?.let { return it }
                    }
                }
            }
        } catch (_: Exception) {
        }
        // Dò theo tên và kích thước, chỉ nhận khi có đúng một tệp.
        return query("_display_name=? AND _size=?", arrayOf(name, "$size"))
            .mapNotNull { match(it) }
            .singleOrNull()
    }

    private var wde: MethodChannel? = null
    private var askedNotify = false

    private val wdeReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            wde?.invokeMethod("action", intent.getStringExtra("do"))
        }
    }

    private fun registerWdeNotice(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booknew/wde")
        wde = channel
        val filter = IntentFilter(WDE_ACTION)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(wdeReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(wdeReceiver, filter)
        }
        channel.setMethodCallHandler { call, result ->
            val manager = getSystemService(NotificationManager::class.java)
            if (call.method == "show") {
                showWdeNotice(
                    manager,
                    call.argument<String>("title") ?: "Quét truyện",
                    call.argument<String>("text") ?: "",
                    call.argument<Boolean>("running") == true,
                )
            } else if (call.method == "hide") {
                manager.cancel(WDE_ID)
            }
            result.success(null)
        }
    }

    private fun wdeButton(label: String, action: String, code: Int): Notification.Action =
        Notification.Action.Builder(
            Icon.createWithResource(this, android.R.drawable.ic_menu_save),
            label,
            PendingIntent.getBroadcast(
                this,
                code,
                Intent(WDE_ACTION).setPackage(packageName).putExtra("do", action),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        ).build()

    private fun showWdeNotice(
        manager: NotificationManager,
        title: String,
        text: String,
        running: Boolean,
    ) {
        if (Build.VERSION.SDK_INT >= 33 && !askedNotify &&
            checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
        ) {
            askedNotify = true
            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), WDE_ID)
        }
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel("booknew_wde", "Quét truyện", NotificationManager.IMPORTANCE_LOW),
            )
        }
        val builder =
            if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "booknew_wde")
            else @Suppress("DEPRECATION") Notification.Builder(this)
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("wde_open", true)
        builder
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(running)
            .setOnlyAlertOnce(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    this, WDE_ID, open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .addAction(
                if (running) wdeButton("Tạm dừng", "pause", 1) else wdeButton("Quét tiếp", "resume", 2),
            )
            .addAction(wdeButton("Lưu", "save", 3))
        manager.notify(WDE_ID, builder.build())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("wde_open", false)) wde?.invokeMethod("action", "open")
    }

    override fun onDestroy() {
        if (isFinishing) {
            getSystemService(NotificationManager::class.java).cancel(WDE_ID)
            MediaService.onAction = null
            MediaService.hide()
        }
        if (wde != null) {
            unregisterReceiver(wdeReceiver)
            wde = null
        }
        super.onDestroy()
    }

    /** Giải mã MP3/M4A/OGG/FLAC… bằng bộ giải mã có sẵn của máy, lấy tối đa [seconds] giây đầu. */
    private fun toWav(input: String, output: String, seconds: Int) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(input)
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    extractor.selectTrack(i)
                    format = f
                    break
                }
            }
            val source = format ?: error("Tệp không có âm thanh")
            val decoder = MediaCodec.createDecoderByType(source.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(source, null, null, 0)
            decoder.start()

            var rate = source.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = source.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var isFloat = false
            val pcm = ByteArrayOutputStream()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var idle = 0
            while (idle < 500 && pcm.size() < seconds * rate * channels * 2) {
                if (!inputDone) {
                    val i = decoder.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val n = extractor.readSampleData(decoder.getInputBuffer(i)!!, 0)
                        if (n < 0) {
                            decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(i, 0, n, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val o = decoder.dequeueOutputBuffer(info, 10_000)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val f = decoder.outputFormat
                    rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    isFloat = f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                        f.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                } else if (o >= 0) {
                    idle = 0
                    val buffer = decoder.getOutputBuffer(o)!!
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    if (isFloat) {
                        val floats = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
                        while (floats.hasRemaining()) {
                            val v = (floats.get().coerceIn(-1f, 1f) * 32767).toInt()
                            pcm.write(v and 0xff)
                            pcm.write((v shr 8) and 0xff)
                        }
                    } else {
                        val bytes = ByteArray(info.size)
                        buffer.get(bytes)
                        pcm.write(bytes)
                    }
                    decoder.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                } else {
                    idle++
                }
            }
            val data = pcm.toByteArray()
            require(data.isNotEmpty()) { "Không giải mã được tệp âm thanh" }
            val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
            header.put("RIFF".toByteArray()).putInt(36 + data.size).put("WAVE".toByteArray())
            header.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort())
            header.putInt(rate).putInt(rate * channels * 2).putShort((channels * 2).toShort()).putShort(16)
            header.put("data".toByteArray()).putInt(data.size)
            File(output).outputStream().use {
                it.write(header.array())
                it.write(data)
            }
        } finally {
            codec?.release()
            extractor.release()
        }
    }
}
