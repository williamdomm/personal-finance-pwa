package io.github.williamdomm.on_device_ai

import android.os.Handler
import android.os.Looper
import com.google.mlkit.genai.common.DownloadCallback
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.common.GenAiException
import com.google.mlkit.genai.prompt.GenerateContentRequest
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.java.GenerativeModelFutures
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * On-device AI with Gemini Nano (ML Kit GenAI Prompt API, runs in Android's AICore).
 * Works offline on supported phones; nothing is sent to a server.
 *   status()          → "available" | "downloadable" | "downloading" | "unavailable"
 *   download()        → starts downloading the model
 *   generate(prompt)  → text
 */
class OnDeviceAiPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var model: GenerativeModel? = null
    private var futures: GenerativeModelFutures? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "io.github.williamdomm/on_device_ai")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        try {
            model?.close()
        } catch (_: Throwable) {
        }
        executor.shutdown()
    }

    @Synchronized
    private fun client(): GenerativeModelFutures {
        futures?.let { return it }
        val m = Generation.getClient()
        model = m
        return GenerativeModelFutures.from(m).also { futures = it }
    }

    private fun statusName(s: Int?): String = when (s) {
        FeatureStatus.AVAILABLE -> "available"
        FeatureStatus.DOWNLOADABLE -> "downloadable"
        FeatureStatus.DOWNLOADING -> "downloading"
        else -> "unavailable"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> executor.execute {
                val s = try {
                    statusName(client().checkStatus().get(15, TimeUnit.SECONDS))
                } catch (_: Throwable) {
                    "unavailable" // Older Android versions or phones without AICore end up here
                }
                main.post { result.success(s) }
            }
            "download" -> executor.execute {
                try {
                    client().download(object : DownloadCallback {
                        override fun onDownloadStarted(bytesToDownload: Long) {}
                        override fun onDownloadProgress(totalBytesDownloaded: Long) {}
                        override fun onDownloadCompleted() {}
                        override fun onDownloadFailed(e: GenAiException) {}
                    })
                    main.post { result.success(null) }
                } catch (t: Throwable) {
                    main.post { result.error("download", "Could not start the model download: ${t.message}", null) }
                }
            }
            "generate" -> {
                val prompt = call.argument<String>("prompt")
                if (prompt.isNullOrEmpty()) return result.error("args", "prompt is required", null)
                executor.execute {
                    try {
                        val req = GenerateContentRequest.Builder(TextPart(prompt)).apply {
                            temperature = 0.1f
                            topK = 1
                        }.build()
                        val res = client().generateContent(req).get(60, TimeUnit.SECONDS)
                        val text = res.candidates.firstOrNull()?.text.orEmpty()
                        main.post { result.success(text) }
                    } catch (t: Throwable) {
                        main.post { result.error("generate", "On-device AI failed: ${t.message}", null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }
}
