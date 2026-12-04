import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

/// Why an online AI call failed. The UI maps it to a localised message.
enum CloudAiError { notConfigured, quota, badResponse, unavailable }

class CloudAiException implements Exception {
  const CloudAiException(this.kind, [this.detail = '']);
  final CloudAiError kind;
  final String detail;

  @override
  String toString() => detail.isEmpty ? kind.name : '${kind.name}: $detail';
}

/// Online Gemini through Firebase AI Logic (Gemini Developer API, available on the Spark plan).
/// The prompt is built by the app (see `buildPrompt`); the model answers with one JSON object.
class CloudAiService {
  CloudAiService([this._ai, this.modelName = defaultModel]);

  static const defaultModel = 'gemini-2.5-flash-lite';

  final FirebaseAI? _ai;
  final String modelName;
  GenerativeModel? _model;

  GenerativeModel get _gen => _model ??= (_ai ?? FirebaseAI.googleAI()).generativeModel(
        model: modelName,
        generationConfig: GenerationConfig(responseMimeType: 'application/json'),
      );

  /// Returns the parsed JSON object produced by the model.
  Future<Object?> generate(String prompt) async {
    final GenerateContentResponse res;
    try {
      res = await _gen.generateContent([Content.text(prompt.length > 6000 ? prompt.substring(0, 6000) : prompt)]);
    } on FirebaseAIException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('config not found') || m.contains('not enabled')) throw CloudAiException(CloudAiError.notConfigured, e.message);
      if (m.contains('quota') || m.contains('429') || m.contains('resource exhausted')) {
        throw CloudAiException(CloudAiError.quota, e.message);
      }
      throw CloudAiException(CloudAiError.unavailable, e.message);
    }
    final match = RegExp(r'\{[\s\S]*\}').firstMatch(res.text ?? '');
    if (match == null) throw const CloudAiException(CloudAiError.badResponse);
    try {
      return jsonDecode(match.group(0)!);
    } on FormatException {
      throw const CloudAiException(CloudAiError.badResponse);
    }
  }

  /// A tiny request to check that online AI is set up for this project.
  Future<void> check() => generate('Reply with the JSON object {"ok": true}.');
}
