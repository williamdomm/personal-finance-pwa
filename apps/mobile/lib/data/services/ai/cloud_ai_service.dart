import 'package:cloud_functions/cloud_functions.dart';

/// Why an online AI call failed. The UI maps it to a localised message.
enum CloudAiError { signedOut, quota, unavailable }

class CloudAiException implements Exception {
  const CloudAiException(this.kind, [this.detail = '']);
  final CloudAiError kind;
  final String detail;

  @override
  String toString() => detail.isEmpty ? kind.name : '${kind.name}: $detail';
}

/// Online step of quick add: the Python Cloud Function `parse_quick_add` (backend/firebase/functions).
/// The server builds the prompt from the sentence and the category / wallet names, calls Gemini
/// Flash-Lite, enforces sign-in and a daily limit, and returns `{items: [...], left: n}`.
class CloudAiService {
  CloudAiService([FirebaseFunctions? functions])
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: region);

  /// Where the Python functions run (Tier 1 region: compute stays in the free tier).
  static const region = 'us-central1';
  static const model = 'Gemini Flash-Lite';

  final FirebaseFunctions _functions;

  /// [request]: `text`, `today`, `expenseCategories`, `incomeCategories`, `wallets`, `defaultWallet`.
  Future<Map<String, Object?>> parseQuickAdd(Map<String, Object?> request) async {
    try {
      final res = await _functions
          .httpsCallable('parse_quick_add', options: HttpsCallableOptions(timeout: const Duration(seconds: 30)))
          .call<Object?>(request);
      final data = res.data;
      return data is Map ? data.cast<String, Object?>() : const {};
    } on FirebaseFunctionsException catch (e) {
      throw CloudAiException(
        switch (e.code) {
          'unauthenticated' => CloudAiError.signedOut,
          'resource-exhausted' => CloudAiError.quota,
          _ => CloudAiError.unavailable,
        },
        e.message ?? e.code,
      );
    }
  }
}
