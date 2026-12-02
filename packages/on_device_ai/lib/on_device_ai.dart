/// On-device generative AI (Gemini Nano via ML Kit GenAI Prompt API on Android).
library;

import 'package:flutter/services.dart';

enum AiModelStatus { available, downloadable, downloading, unavailable }

class OnDeviceAi {
  static const _channel = MethodChannel('io.github.williamdomm/on_device_ai');

  Future<AiModelStatus> status() async {
    final s = await _channel.invokeMethod<String>('status');
    return AiModelStatus.values.asNameMap()[s] ?? AiModelStatus.unavailable;
  }

  /// Starts downloading the model in the background.
  Future<void> download() => _channel.invokeMethod<void>('download');

  /// Generates text for [prompt] (low temperature, for structured output).
  Future<String> generate(String prompt) async => await _channel.invokeMethod<String>('generate', {'prompt': prompt}) ?? '';
}
