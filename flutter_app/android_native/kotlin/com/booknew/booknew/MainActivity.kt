package com.booknew.booknew

import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.example.audio.vieneu.ClonedTurboVoiceDraft
import com.example.audio.vieneu.VieNeuModelDownloadState
import com.example.audio.vieneu.VieNeuTextNormalizer
import com.example.audio.vieneu.VieNeuTurboModelManager
import com.example.audio.vieneu.VieNeuTurboStreamPlayer
import com.example.audio.vieneu.VieNeuTurboVoiceRepository
import com.example.audio.vieneu.VieNeuVoiceCloner
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** Cầu nối giữa giao diện Flutter và bộ máy giọng VieNeu v3 Turbo (ONNX) chạy trên Android. */
class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var sink: EventChannel.EventSink? = null
    private var draft: ClonedTurboVoiceDraft? = null
    private val player by lazy { VieNeuTurboStreamPlayer(applicationContext) }

    private fun emit(vararg data: Pair<String, Any?>) {
        main.post { sink?.success(mapOf(*data)) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "booknew/vieneu/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                }
            }
        )
        scope.launch {
            VieNeuTurboModelManager.state.collect { emitModel(it) }
        }
        MethodChannel(messenger, "booknew/vieneu").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (t: Throwable) {
                result.error("vieneu", t.message ?: t.javaClass.simpleName, null)
            }
        }
    }

    private fun modelMap(state: VieNeuModelDownloadState): Map<String, Any?> = when (state) {
        is VieNeuModelDownloadState.NotDownloaded -> mapOf(
            "phase" to "notDownloaded", "progress" to 0.0,
            "text" to "Chưa tải mô hình VieNeu v3 Turbo"
        )
        is VieNeuModelDownloadState.Downloading -> mapOf(
            "phase" to "downloading", "progress" to state.overallProgress.toDouble(),
            "text" to "Đang tải ${state.fileIndex}/${state.totalFiles}: ${state.currentFileName} " +
                "(${VieNeuTurboModelManager.formatBytes(state.fileBytesDownloaded)})"
        )
        is VieNeuModelDownloadState.Ready -> mapOf(
            "phase" to "ready", "progress" to 1.0,
            "text" to "VieNeu v3 Turbo đã sẵn sàng (" +
                "${VieNeuTurboModelManager.formatBytes(state.totalSizeBytes)})"
        )
        is VieNeuModelDownloadState.Error -> mapOf(
            "phase" to "error", "progress" to 0.0, "text" to state.message
        )
    }

    private fun emitModel(state: VieNeuModelDownloadState) {
        emit("type" to "model", "model" to modelMap(state))
    }

    private fun voices(): List<Map<String, Any?>> =
        VieNeuTurboVoiceRepository.loadVoiceCatalog(applicationContext).map {
            mapOf(
                "name" to it.name,
                "tag" to it.shortTag,
                "description" to it.displayDescription,
                "isCustom" to it.isCustom
            )
        }

    private fun speed(call: MethodCall): Float =
        (call.argument<Double>("speed") ?: 1.0).toFloat().coerceIn(0.6f, 1.6f)

    private fun voiceName(call: MethodCall): String =
        call.argument<String>("voice")?.takeIf { it.isNotBlank() }
            ?: VieNeuTurboVoiceRepository.DEFAULT_VOICE_NAME

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val app = applicationContext
        when (call.method) {
            "status" -> result.success(modelMap(VieNeuTurboModelManager.refreshStatus(app)))
            "download" -> {
                VieNeuTurboModelManager.startDownload(app)
                result.success(null)
            }
            "cancelDownload" -> {
                VieNeuTurboModelManager.cancelDownload(app)
                result.success(null)
            }
            "deleteModels" -> {
                player.releaseEngine()
                VieNeuTurboModelManager.deleteModels(app)
                result.success(null)
            }
            "voices" -> result.success(voices())
            "preview" -> {
                requireModels()
                val onBusy = { busy: Boolean -> emit("type" to "synthesizing", "value" to busy) }
                val onDone = { emit("type" to "previewDone") }
                val onError = { m: String -> emit("type" to "error", "message" to m) }
                val text = call.argument<String>("text")
                val voice = if (call.argument<Boolean>("draft") == true) {
                    VieNeuTurboVoiceRepository.DRAFT_VOICE_KEY
                } else {
                    voiceName(call)
                }
                if (text.isNullOrBlank()) {
                    player.previewVoice(voice, speed(call), onBusy, onDone, onError)
                } else {
                    player.previewCustomText(text, voice, speed(call), onBusy, onDone, onError)
                }
                result.success(null)
            }
            "speak" -> {
                requireModels()
                speak(call)
                result.success(null)
            }
            "stop" -> {
                player.stop()
                result.success(null)
            }
            "clone" -> clone(call, result)
            "saveClone" -> {
                val d = draft ?: throw IllegalStateException("Chưa có bản nháp giọng nhân bản")
                val meta = VieNeuTurboVoiceRepository.saveCustomVoice(
                    context = app,
                    rawName = call.argument<String>("name").orEmpty(),
                    rawDescription = call.argument<String>("description").orEmpty(),
                    speakerEmb = d.voiceData.speakerEmb,
                    refCodes = d.voiceData.refCodes,
                    refFrames = d.voiceData.refFrames,
                    refSeconds = d.durationSec,
                    sourceFileName = d.sourceFileName,
                    denoised = d.denoised
                )
                draft = null
                VieNeuTurboVoiceRepository.clearDraftVoice()
                result.success(meta.name)
            }
            "deleteVoice" -> {
                VieNeuTurboVoiceRepository.deleteCustomVoice(app, call.argument<String>("name").orEmpty())
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun requireModels() {
        if (!VieNeuTurboModelManager.areAllModelsReady(applicationContext)) {
            throw IllegalStateException("Hãy tải mô hình VieNeu trong mục Studio trước")
        }
    }

    private fun speak(call: MethodCall) {
        val paragraphs = call.argument<List<String>>("paragraphs").orEmpty()
        val start = call.argument<Int>("start") ?: 0
        val voice = voiceName(call)
        val rate = speed(call)
        val items = paragraphs.withIndex()
            .filter { it.index >= start && it.value.isNotBlank() }
            .map {
                VieNeuTurboStreamPlayer.ChapterParagraphItem(
                    paragraphIndex = it.index,
                    sentences = listOf(it.value),
                    voiceName = voice,
                    speakerLabel = voice,
                    speed = rate,
                    fullParagraphText = it.value
                )
            }
        player.playChapterQueue(
            items = items,
            bookId = call.argument<String>("bookId"),
            sentencePauseMs = VieNeuTextNormalizer.SENTENCE_PAUSE_MS,
            interParagraphPauseMs = call.argument<Int>("pauseMs") ?: 380,
            onSynthesizingChanged = { emit("type" to "synthesizing", "value" to it) },
            onItemStarted = { index, _, _, _, _ -> emit("type" to "paragraph", "index" to index) },
            onChapterCompleted = { emit("type" to "chapterDone") },
            onError = { emit("type" to "error", "message" to it) }
        )
    }

    private fun clone(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path").orEmpty()
        player.stop()
        scope.launch {
            try {
                val made = VieNeuVoiceCloner.cloneTurboFromUri(
                    context = applicationContext,
                    audioUri = Uri.fromFile(File(path)),
                    voiceName = call.argument<String>("name").orEmpty(),
                    enableNoiseReduction = call.argument<Boolean>("denoise") ?: true
                ) { status, _ -> emit("type" to "clone", "text" to status) }
                draft = made
                VieNeuTurboVoiceRepository.setDraftVoice(made.voiceData)
                main.post { result.success(null) }
            } catch (t: Throwable) {
                main.post { result.error("clone", t.message ?: "Không nhân bản được giọng", null) }
            }
        }
    }

    override fun onDestroy() {
        scope.cancel()
        player.shutdown()
        super.onDestroy()
    }
}
