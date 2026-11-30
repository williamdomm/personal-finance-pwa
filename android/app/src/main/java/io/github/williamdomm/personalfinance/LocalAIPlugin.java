package io.github.williamdomm.personalfinance;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import com.google.mlkit.genai.common.DownloadCallback;
import com.google.mlkit.genai.common.FeatureStatus;
import com.google.mlkit.genai.common.GenAiException;
import com.google.mlkit.genai.prompt.GenerateContentRequest;
import com.google.mlkit.genai.prompt.GenerateContentResponse;
import com.google.mlkit.genai.prompt.GenerativeModel;
import com.google.mlkit.genai.prompt.Generation;
import com.google.mlkit.genai.prompt.TextPart;
import com.google.mlkit.genai.prompt.java.GenerativeModelFutures;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/**
 * On-device AI with Gemini Nano (ML Kit GenAI Prompt API, runs in Android's AICore).
 * Works offline on supported phones; nothing is sent to a server.
 * JS: Capacitor.registerPlugin('LocalAI')
 *   status()            → { status: 'available' | 'downloadable' | 'downloading' | 'unavailable' }
 *   download()          → starts downloading the model (status becomes 'downloading')
 *   generate({prompt})  → { text }
 */
@CapacitorPlugin(name = "LocalAI")
public class LocalAIPlugin extends Plugin {

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private GenerativeModel model;
    private GenerativeModelFutures futures;

    private synchronized GenerativeModelFutures client() {
        if (futures == null) {
            model = Generation.INSTANCE.getClient();
            futures = GenerativeModelFutures.from(model);
        }
        return futures;
    }

    private static String statusName(int s) {
        if (s == FeatureStatus.AVAILABLE) return "available";
        if (s == FeatureStatus.DOWNLOADABLE) return "downloadable";
        if (s == FeatureStatus.DOWNLOADING) return "downloading";
        return "unavailable";
    }

    @PluginMethod
    public void status(PluginCall call) {
        executor.execute(() -> {
            JSObject res = new JSObject();
            try {
                Integer s = client().checkStatus().get(15, TimeUnit.SECONDS);
                res.put("status", statusName(s == null ? FeatureStatus.UNAVAILABLE : s));
            } catch (Throwable t) {
                // Older Android versions or phones without AICore end up here
                res.put("status", "unavailable");
                res.put("error", String.valueOf(t.getMessage()));
            }
            call.resolve(res);
        });
    }

    @PluginMethod
    public void download(PluginCall call) {
        executor.execute(() -> {
            try {
                client().download(new DownloadCallback() {
                    @Override public void onDownloadStarted(long bytesToDownload) { }
                    @Override public void onDownloadProgress(long totalBytesDownloaded) { }
                    @Override public void onDownloadCompleted() { }
                    @Override public void onDownloadFailed(GenAiException e) { }
                });
                call.resolve();
            } catch (Throwable t) {
                call.reject("Could not start the model download: " + t.getMessage());
            }
        });
    }

    @PluginMethod
    public void generate(PluginCall call) {
        String prompt = call.getString("prompt");
        if (prompt == null || prompt.isEmpty()) {
            call.reject("prompt is required");
            return;
        }
        executor.execute(() -> {
            try {
                GenerateContentRequest.Builder builder = new GenerateContentRequest.Builder(new TextPart(prompt));
                builder.setTemperature(0.1f);
                builder.setTopK(1);
                GenerateContentResponse response = client().generateContent(builder.build()).get(60, TimeUnit.SECONDS);
                String text = response.getCandidates().isEmpty() ? "" : response.getCandidates().get(0).getText();
                JSObject res = new JSObject();
                res.put("text", text == null ? "" : text);
                call.resolve(res);
            } catch (Throwable t) {
                call.reject("On-device AI failed: " + t.getMessage());
            }
        });
    }

    @Override
    protected void handleOnDestroy() {
        try {
            if (model != null) model.close();
        } catch (Throwable ignored) {
        }
        executor.shutdown();
    }
}
