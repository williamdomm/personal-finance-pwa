import 'package:on_device_ai/on_device_ai.dart';

/// Thin wrapper around the `on_device_ai` plugin (Gemini Nano on Android).
class OnDeviceAiService {
  OnDeviceAiService([OnDeviceAi? plugin]) : _plugin = plugin ?? OnDeviceAi();

  final OnDeviceAi _plugin;

  Future<AiModelStatus> status() async {
    try {
      return await _plugin.status();
    } catch (_) {
      return AiModelStatus.unavailable;
    }
  }

  Future<void> download() => _plugin.download();

  /// Returns null when the model is not available or generation fails.
  Future<String?> generate(String prompt) async {
    try {
      if (await _plugin.status() != AiModelStatus.available) return null;
      return await _plugin.generate(prompt);
    } catch (_) {
      return null;
    }
  }
}
