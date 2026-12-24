package com.booknew.booknew

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-1, 2] =====
// Đăng ký mọi kênh Kotlin; đưa app ra sau; đổi giọng mẫu sang WAV.
// Khi làm iOS phải viết lại bằng Swift, xem GHI_CHU_IOS.md cùng thư mục.

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

/** Được chép vào khung Android trong bước build (xem build-flutter-apk.yml). */
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VieNeuNative.register(flutterEngine.dartExecutor.binaryMessenger)
        ExtRuntime.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // [KOTLIN-IOS-6] Trình phát YouTube nghe nền (kênh booknew/yt)
        YtPlayer.register(this, flutterEngine.dartExecutor.binaryMessenger)
        //region [KOTLIN-IOS-1] Đưa app ra sau (kênh booknew/media)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booknew/media")
            .setMethodCallHandler { call, result ->
                if (call.method == "toBack") moveTaskToBack(true)
                result.success(null)
            }
        //endregion [KOTLIN-IOS-1]
        //region [KOTLIN-IOS-2] Kênh booknew/audio: đổi âm thanh sang WAV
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
        //endregion [KOTLIN-IOS-2]
    }

    //region [KOTLIN-IOS-6] Đóng app thì hủy luôn trình phát YouTube
    override fun onDestroy() {
        YtPlayer.dispose(notify = true)
        super.onDestroy()
    }
    //endregion [KOTLIN-IOS-6]

    //region [KOTLIN-IOS-2] Giải mã MP3/M4A sang WAV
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
    //endregion [KOTLIN-IOS-2]
}
