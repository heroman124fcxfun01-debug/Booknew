package com.booknew.booknew

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-3, 4] =====
// Tạo giọng VieNeu bằng ONNX Runtime (3) và phát âm thanh (4).
// Khi làm iOS phải viết lại bằng Swift, xem GHI_CHU_IOS.md cùng thư mục.

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.PlaybackParams
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.ZipInputStream
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt
import kotlin.random.Random
import org.json.JSONObject

/**
 * Vòng tạo giọng VieNeu v3 Turbo chạy thẳng trong Android (chuyển 1:1 từ `engine.dart`),
 * khỏi gửi qua lại Dart ở từng bước. Được chép vào khung Android khi build.
 */
class VieNeuNative(dir: String, threads: Int = 2) {
    private class Npy(val shape: IntArray, val data: FloatArray)

    private val cfg = JSONObject(File(dir, "config.json").readText())
    private val hidden = cfg.optInt("hidden_size", 768)
    private val nVq = cfg.optInt("n_vq", 16)
    private val env = OrtEnvironment.getEnvironment()
    private val heads = loadNpz(File(dir, "vieneu_v3_heads.npz"))
    private val prefill: OrtSession
    private val decode: OrtSession
    private val acoustic: OrtSession
    private val codec: OrtSession

    init {
        val options = OrtSession.SessionOptions()
        options.setIntraOpNumThreads(threads.coerceIn(2, 3))
        options.setInterOpNumThreads(1)
        options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
        options.addConfigEntry("session.intra_op.allow_spinning", "0")
        prefill = env.createSession("$dir/vieneu_prefill.onnx", options)
        decode = env.createSession("$dir/vieneu_decode_step.onnx", options)
        acoustic = env.createSession("$dir/vieneu_acoustic_cached.onnx", options)
        codec = env.createSession("$dir/moss_audio_tokenizer_decode_full.onnx", options)
    }

    fun close() {
        prefill.close()
        decode.close()
        acoustic.close()
        codec.close()
    }

    private fun head(name: String) = heads[name] ?: error("Thiếu trọng số $name")

    private fun floats(data: FloatArray, vararg shape: Long) =
        OnnxTensor.createTensor(env, FloatBuffer.wrap(data), shape)

    private fun longs(data: LongArray, vararg shape: Long) =
        OnnxTensor.createTensor(env, LongBuffer.wrap(data), shape)

    private fun read(result: OrtSession.Result, index: Int, from: Int, count: Int): FloatArray {
        val buffer = (result.get(index) as OnnxTensor).floatBuffer
        val out = FloatArray(count)
        buffer.position(from)
        buffer.get(out)
        return out
    }

    private fun anchor(speaker: FloatArray): FloatArray {
        val w = head("xvec_w")
        val b = head("xvec_b").data
        val lnW = head("xvec_ln_w").data
        val lnB = head("xvec_ln_b").data
        val eps = heads["xvec_ln_eps"]?.data?.get(0) ?: 1e-5f
        val spk = w.shape[1]
        val v = FloatArray(hidden)
        var sum = 0.0
        for (i in 0 until hidden) {
            var acc = b[i]
            for (j in 0 until min(spk, speaker.size)) acc += speaker[j] * w.data[i * spk + j]
            v[i] = acc
            sum += acc
        }
        val mean = (sum / hidden).toFloat()
        var variance = 0f
        for (x in v) variance += (x - mean) * (x - mean)
        val inv = 1f / sqrt(variance / hidden + eps)
        for (i in 0 until hidden) v[i] = (v[i] - mean) * inv * lnW[i] + lnB[i]
        return v
    }

    /** Cộng các bảng nhúng của một hàng [chữ, 16 mã âm thanh] + đặc trưng giọng. */
    private fun embedRow(textId: Int, codes: IntArray?, codeOffset: Int, anchor: FloatArray, out: FloatArray, at: Int) {
        val textEmb = head("text_emb")
        val audio = head("audio_emb")
        val vocab = audio.shape[1]
        val row = textId.coerceIn(0, textEmb.shape[0] - 1)
        for (i in 0 until hidden) out[at + i] = textEmb.data[row * hidden + i] + anchor[i]
        if (codes == null) return
        val pad = cfg.optInt("audio_pad_token_id", 1024)
        for (ch in 0 until nVq) {
            val code = codes[codeOffset + ch]
            if (code == pad || code < 0 || code >= vocab) continue
            val base = (ch * vocab + code) * hidden
            for (i in 0 until hidden) out[at + i] += audio.data[base + i]
        }
    }

    /** out[r] = tích vô hướng của [vec] với hàng r trong [mat] bắt đầu ở [offset]. */
    private fun matVec(vec: FloatArray, mat: FloatArray, offset: Int, out: FloatArray) {
        var at = offset
        for (r in out.indices) {
            var a = 0f
            var b = 0f
            var c = 0f
            var d = 0f
            var j = 0
            while (j < hidden) {
                a += vec[j] * mat[at + j]
                b += vec[j + 1] * mat[at + j + 1]
                c += vec[j + 2] * mat[at + j + 2]
                d += vec[j + 3] * mat[at + j + 3]
                j += 4
            }
            out[r] = a + b + c + d
            at += hidden
        }
    }

    /** Phạt lặp -> nhiệt độ -> top-k -> softmax -> top-p -> bốc ngẫu nhiên. */
    private fun sample(logits: FloatArray, rng: Random, seen: Set<Int>): Int {
        for (i in seen) {
            val v = logits[i]
            logits[i] = if (v < 0) v * 1.12f else v / 1.12f
        }
        val k = min(20, logits.size)
        val indices = IntArray(k)
        val values = DoubleArray(k) { Double.NEGATIVE_INFINITY }
        for (i in logits.indices) {
            val scaled = logits[i] / 0.65
            if (scaled > values[k - 1]) {
                var pos = k - 1
                while (pos > 0 && scaled > values[pos - 1]) {
                    values[pos] = values[pos - 1]
                    indices[pos] = indices[pos - 1]
                    pos--
                }
                values[pos] = scaled
                indices[pos] = i
            }
        }
        val probs = DoubleArray(k) { exp(values[it] - values[0]) }
        val sum = probs.sum()
        var active = 0
        var cum = 0.0
        var kept = 0.0
        for (i in 0 until k) {
            val p = probs[i] / sum
            if (cum >= 0.92 && i > 0) break
            cum += p
            kept += probs[i]
            active = i + 1
        }
        val u = rng.nextDouble() * kept
        var acc = 0.0
        for (i in 0 until active) {
            acc += probs[i]
            if (u <= acc) return indices[i]
        }
        return indices[active - 1]
    }

    fun synthesize(
        ids: IntArray,
        speaker: FloatArray,
        refCodes: IntArray,
        frameCount: Int,
        maxFrames: Int,
        seed: Int,
        cancelled: () -> Boolean,
    ): FloatArray {
        if (ids.isEmpty() || cancelled()) return FloatArray(0)
        val anchor = anchor(speaker)
        val textRows = intArrayOf(
            cfg.optInt("default_style_token_id", 16),
            cfg.optInt("text_prompt_start_token_id", 3),
        ) + ids + intArrayOf(cfg.optInt("text_prompt_end_token_id", 4))
        // Bỏ khung đệm cuối của bộ mã hóa (mã 455).
        var refFrames = frameCount
        if (refFrames > 1 && refCodes[(refFrames - 1) * nVq] == 455) refFrames--
        val promptLen = textRows.size + refFrames
        val prompt = FloatArray(promptLen * hidden)
        for (t in textRows.indices) embedRow(textRows[t], null, 0, anchor, prompt, t * hidden)
        val slotToken = cfg.optInt("audio_ref_slot_token_id", 7)
        for (r in 0 until refFrames) {
            embedRow(slotToken, refCodes, r * nVq, anchor, prompt, (textRows.size + r) * hidden)
        }

        val layers = cfg.optInt("num_hidden_layers", 12)
        val local = cfg.optInt("local_num_hidden_layers", 1)
        val heads = cfg.optInt("local_num_attention_heads", 8)
        val sgs = cfg.optInt("speech_generation_start_token_id", 5)
        val eos = cfg.optInt("speech_generation_end_token_id", 6)
        val textEmb = head("text_emb")
        val audioEmb = head("audio_emb")
        val vocab = audioEmb.shape[1]
        val rng = Random(seed)
        val history = Array(nVq) { ArrayDeque<Int>() }
        val textLogits = FloatArray(textEmb.shape[0])
        val audioLogits = FloatArray(vocab)
        val frames = ArrayList<Int>()
        val acNames = acoustic.outputNames.toList()
        val preNames = prefill.outputNames.toList()
        val decNames = decode.outputNames.toList()

        fun pick(vec: FloatArray, ch: Int): Int {
            matVec(vec, audioEmb.data, ch * vocab * hidden, audioLogits)
            val code = sample(audioLogits, rng, history[ch].toHashSet())
            history[ch].addLast(code)
            if (history[ch].size > 32) history[ch].removeFirst()
            return code
        }

        val emptyPast = floats(FloatArray(0), 1L, heads.toLong(), 0L, (hidden / heads).toLong())
        var backbone: OrtSession.Result? = null
        try {
            floats(prompt, 1L, promptLen.toLong(), hidden.toLong()).use { input ->
                backbone = prefill.run(mapOf("inputs_embeds" to input))
            }
            var state = read(backbone!!, 0, (promptLen - 1) * hidden, hidden)
            var first = true
            for (t in 0 until maxFrames) {
                if (cancelled()) break
                // Đầu âm thanh: 16 mã RVQ + ô dự đoán kết thúc.
                val two = FloatArray(2 * hidden)
                state.copyInto(two)
                textEmb.data.copyInto(two, hidden, sgs * hidden, (sgs + 1) * hidden)
                var ac: OrtSession.Result
                val tok = floats(two, 1L, 2L, hidden.toLong())
                val pos = longs(longArrayOf(0L, 1L), 1L, 2L)
                try {
                    val feed = HashMap<String, OnnxTensor>()
                    feed["token_emb"] = tok
                    feed["position_ids"] = pos
                    for (i in 0 until local) {
                        feed["past_k_$i"] = emptyPast
                        feed["past_v_$i"] = emptyPast
                    }
                    ac = acoustic.run(feed)
                } finally {
                    tok.close()
                    pos.close()
                }
                val codes = IntArray(nVq)
                val slot: FloatArray
                try {
                    slot = read(ac, 0, 0, hidden)
                    codes[0] = pick(read(ac, 0, hidden, hidden), 0)
                    for (ch in 1 until nVq) {
                        val base = ((ch - 1) * vocab + codes[ch - 1]) * hidden
                        val stepTok = floats(audioEmb.data.copyOfRange(base, base + hidden), 1L, 1L, hidden.toLong())
                        val stepPos = longs(longArrayOf((ch + 1).toLong()), 1L, 1L)
                        val next = try {
                            val feed = HashMap<String, OnnxTensor>()
                            feed["token_emb"] = stepTok
                            feed["position_ids"] = stepPos
                            for (i in 0 until local) {
                                feed["past_k_$i"] = ac.get(acNames[1 + i]).get() as OnnxTensor
                                feed["past_v_$i"] = ac.get(acNames[1 + local + i]).get() as OnnxTensor
                            }
                            acoustic.run(feed)
                        } finally {
                            stepTok.close()
                            stepPos.close()
                        }
                        ac.close()
                        ac = next
                        codes[ch] = pick(read(ac, 0, 0, hidden), ch)
                    }
                } finally {
                    ac.close()
                }
                for (c in codes) frames.add(c)

                matVec(slot, textEmb.data, 0, textLogits)
                var best = 0
                for (i in 1 until textLogits.size) if (textLogits[i] > textLogits[best]) best = i
                if (best == eos || t == maxFrames - 1) break

                // Bước giải mã tiếp theo của mạng chính.
                val row = FloatArray(hidden)
                embedRow(sgs, codes, 0, anchor, row, 0)
                val emb = floats(row, 1L, 1L, hidden.toLong())
                val at = longs(longArrayOf((promptLen + t).toLong()), 1L, 1L)
                val previous = backbone!!
                val names = if (first) preNames else decNames
                try {
                    val feed = HashMap<String, OnnxTensor>()
                    feed["inputs_embeds"] = emb
                    feed["position_ids"] = at
                    for (i in 0 until layers) {
                        feed["past_k_$i"] = previous.get(names[1 + i]).get() as OnnxTensor
                        feed["past_v_$i"] = previous.get(names[1 + layers + i]).get() as OnnxTensor
                    }
                    backbone = decode.run(feed)
                } finally {
                    emb.close()
                    at.close()
                }
                previous.close()
                first = false
                state = read(backbone!!, 0, 0, hidden)
            }
        } finally {
            backbone?.close()
            emptyPast.close()
        }
        if (frames.isEmpty() || cancelled()) return FloatArray(0)

        // Giải mã mã âm thanh thành sóng 48 kHz.
        val count = frames.size / nVq
        val codes = OnnxTensor.createTensor(env, IntBuffer.wrap(frames.toIntArray()), longArrayOf(1L, count.toLong(), nVq.toLong()))
        val lens = OnnxTensor.createTensor(env, IntBuffer.wrap(intArrayOf(count)), longArrayOf(1L))
        try {
            codec.run(mapOf("audio_codes" to codes, "audio_code_lengths" to lens)).use { out ->
                val tensor = out.get(0) as OnnxTensor
                val shape = tensor.info.shape
                val buffer = tensor.floatBuffer
                val data = FloatArray(buffer.remaining())
                buffer.get(data)
                if (shape.size != 3 || shape[1] <= 1L) return data
                val channels = shape[1].toInt()
                val samples = shape[2].toInt()
                val mono = FloatArray(samples)
                for (c in 0 until channels) {
                    for (i in 0 until samples) mono[i] += data[c * samples + i] / channels
                }
                return mono
            }
        } finally {
            codes.close()
            lens.close()
        }
    }

    /** Đọc `.npz` thẳng từ luồng nén, khỏi giữ thêm một bản byte lớn trong bộ nhớ. */
    private fun loadNpz(file: File): Map<String, Npy> {
        val out = HashMap<String, Npy>()
        ZipInputStream(file.inputStream().buffered()).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                if (entry.isDirectory) continue
                val input = DataInputStream(zip)
                val magic = ByteArray(8)
                input.readFully(magic)
                val lenBytes = ByteArray(if (magic[6].toInt() == 1) 2 else 4)
                input.readFully(lenBytes)
                var headerLen = 0
                for (i in lenBytes.indices) headerLen = headerLen or ((lenBytes[i].toInt() and 0xff) shl (8 * i))
                val headerBytes = ByteArray(headerLen)
                input.readFully(headerBytes)
                val header = String(headerBytes, Charsets.ISO_8859_1)
                val descr = Regex("'descr'\\s*:\\s*'([^']+)'").find(header)!!.groupValues[1]
                val shape = Regex("'shape'\\s*:\\s*\\(([^)]*)\\)").find(header)!!.groupValues[1]
                    .split(',').mapNotNull { it.trim().toIntOrNull() }.toIntArray()
                var count = 1
                for (s in shape) count *= s
                val size = descr.takeLast(1).toInt()
                val order = if (descr.startsWith(">")) ByteOrder.BIG_ENDIAN else ByteOrder.LITTLE_ENDIAN
                val data = FloatArray(count)
                val chunk = ByteArray(65536)
                var done = 0
                while (done < count) {
                    val n = min(count - done, chunk.size / size)
                    input.readFully(chunk, 0, n * size)
                    val view = ByteBuffer.wrap(chunk, 0, n * size).order(order)
                    when (size) {
                        4 -> view.asFloatBuffer().get(data, done, n)
                        8 -> for (i in 0 until n) data[done + i] = view.getDouble(i * 8).toFloat()
                        else -> for (i in 0 until n) data[done + i] = half(view.getShort(i * 2).toInt() and 0xffff)
                    }
                    done += n
                }
                out[entry.name.substringAfterLast('/').removeSuffix(".npy")] = Npy(shape, data)
            }
        }
        return out
    }

    private fun half(bits: Int): Float {
        val sign = if (bits shr 15 == 0) 1f else -1f
        val e = (bits shr 10) and 0x1F
        val m = bits and 0x3FF
        return when (e) {
            0 -> sign * m / 16777216f
            31 -> if (m == 0) sign * Float.POSITIVE_INFINITY else Float.NaN
            else -> sign * (1024 + m) * (1 shl e) / 33554432f
        }
    }

    companion object {
        private val worker = Executors.newSingleThreadExecutor()
        private val main = Handler(Looper.getMainLooper())
        private val epoch = AtomicInteger()
        private var engine: VieNeuNative? = null
        private var loaded: String? = null

        fun register(messenger: BinaryMessenger) {
            registerAudio(messenger)
            MethodChannel(messenger, "booknew/vieneu").setMethodCallHandler { call, result ->
                if (call.method == "cancel") {
                    epoch.incrementAndGet()
                    result.success(null)
                    return@setMethodCallHandler
                }
                // Lấy số lượt ngay lúc nhận lệnh để lệnh dừng gửi sau mới hủy được.
                val mine = epoch.get()
                worker.execute {
                    try {
                        val value: Any? = when (call.method) {
                            "load" -> {
                                val dir = call.argument<String>("dir")!!
                                val threads = (call.argument<Int>("threads") ?: 2).coerceIn(2, 3)
                                if (engine == null || loaded != "$dir#$threads") {
                                    engine?.close()
                                    engine = null
                                    engine = VieNeuNative(dir, threads)
                                    loaded = "$dir#$threads"
                                }
                                true
                            }
                            "synthesize" -> {
                                val cancellable = call.argument<Boolean>("cancellable") != false
                                engine!!.synthesize(
                                    call.argument<IntArray>("ids")!!,
                                    call.argument<FloatArray>("speaker")!!,
                                    call.argument<IntArray>("codes")!!,
                                    call.argument<Int>("frames")!!,
                                    call.argument<Int>("maxFrames")!!,
                                    call.argument<Int>("seed")!!,
                                ) { cancellable && epoch.get() != mine }
                            }
                            "close" -> {
                                engine?.close()
                                engine = null
                                null
                            }
                            else -> null
                        }
                        main.post { result.success(value) }
                    } catch (e: Throwable) {
                        main.post { result.error("vieneu", e.toString(), null) }
                    }
                }
            }
        }

        private val writer = Executors.newSingleThreadExecutor()
        private val playEpoch = AtomicInteger()
        private var track: AudioTrack? = null

        //region [KOTLIN-IOS-4] Phát âm thanh liền mạch (kênh booknew/vieneu_audio)
        /** Một luồng âm thanh liền mạch như app cũ: câu sau ghi nối ngay vào câu trước. */
        private fun registerAudio(messenger: BinaryMessenger) {
            MethodChannel(messenger, "booknew/vieneu_audio").setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start" -> {
                            release()
                            track = newTrack((call.argument<Double>("speed") ?: 1.0).toFloat())
                            result.success(true)
                        }
                        "write" -> {
                            val pcm = call.argument<ByteArray>("pcm")!!
                            val target = track
                            val mine = playEpoch.get()
                            writer.execute {
                                try {
                                    var offset = 0
                                    while (target != null && offset < pcm.size && playEpoch.get() == mine) {
                                        val n = target.write(pcm, offset, min(4096, pcm.size - offset))
                                        if (n <= 0) break
                                        offset += n
                                    }
                                } catch (_: Throwable) {
                                }
                                main.post { result.success(null) }
                            }
                        }
                        "position" -> result.success(track?.playbackHeadPosition ?: 0)
                        "stop" -> {
                            release()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Throwable) {
                    result.error("vieneu_audio", e.toString(), null)
                }
            }
        }
        //endregion [KOTLIN-IOS-4]

        //region [KOTLIN-IOS-4] AudioTrack
        private fun newTrack(speed: Float): AudioTrack {
            val rate = 48000
            val minimum = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val created = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(rate)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setTransferMode(AudioTrack.MODE_STREAM)
                // Bộ đệm ~1 giây (16-bit mono) cho khỏi đứt khi máy bận; chế độ tiết
                // kiệm điện hợp với giọng đọc, ít đánh thức CPU hơn.
                .setBufferSizeInBytes(maxOf(minimum * 4, rate * 2))
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_POWER_SAVING)
                .build()
            created.play()
            if (speed != 1f) created.playbackParams = PlaybackParams().setSpeed(speed).setPitch(1f)
            return created
        }
        //endregion [KOTLIN-IOS-4]

        //region [KOTLIN-IOS-4] Dừng và giải phóng AudioTrack
        private fun release() {
            playEpoch.incrementAndGet()
            val old = track ?: return
            track = null
            try {
                old.pause()
                old.flush()
            } catch (_: Throwable) {
            }
            // Giải phóng ở luồng riêng: lệnh ghi đang bị chặn (tầng phát đứng) sẽ
            // thoát ra, không kẹt hàng đợi ghi.
            Thread {
                try {
                    old.release()
                } catch (_: Throwable) {
                }
            }.start()
        }
        //endregion [KOTLIN-IOS-4]
    }
}
