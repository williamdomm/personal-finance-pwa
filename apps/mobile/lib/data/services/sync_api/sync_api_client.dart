import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Why a call to the Apps Script API failed. The UI maps it to a localised message.
enum SyncErrorKind { unreachable, timeout, badData, server }

class SyncApiException implements Exception {
  const SyncApiException(this.kind, [this.detail = '']);
  final SyncErrorKind kind;
  final String detail;

  @override
  String toString() => detail.isEmpty ? kind.name : detail;
}

/// Client of the user's Google Apps Script web app (actions `ping`, `sync`, `ai`, `aiStatus`).
/// Body is JSON sent as `text/plain` – the contract shared with v1 (NFR-022).
class SyncApiClient {
  SyncApiClient([http.Client? client]) : _http = client ?? http.Client();

  final http.Client _http;
  static const timeout = Duration(seconds: 45);

  static bool isValidUrl(String url) => RegExp(r'^https://script\.google(usercontent)?\.com/').hasMatch(url);

  Future<Map<String, Object?>> call(String url, Map<String, Object?> body) async {
    http.Response res;
    try {
      // Apps Script runs doPost, then answers 302 with the result at script.googleusercontent.com,
      // which must be fetched with GET (Dart does not follow redirects of a POST by itself).
      final req = http.Request('POST', Uri.parse(url))
        ..followRedirects = false
        ..headers['Content-Type'] = 'text/plain;charset=utf-8'
        ..body = jsonEncode(body);
      res = await http.Response.fromStream(await _http.send(req).timeout(timeout)).timeout(timeout);
      final location = res.headers['location'];
      if (res.isRedirect || (res.statusCode >= 300 && res.statusCode < 400 && location != null)) {
        res = await _http.get(Uri.parse(location!)).timeout(timeout);
      }
    } on TimeoutException {
      throw const SyncApiException(SyncErrorKind.timeout);
    } on SocketException {
      throw const SyncApiException(SyncErrorKind.unreachable);
    } on http.ClientException {
      throw const SyncApiException(SyncErrorKind.unreachable);
    }
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const SyncApiException(SyncErrorKind.badData);
    }
    if (data is! Map || data['ok'] != true) {
      throw SyncApiException(SyncErrorKind.server, data is Map ? '${data['error'] ?? ''}' : '');
    }
    return data.cast<String, Object?>();
  }

  Future<void> ping(String url, String key) => call(url, {'key': key, 'action': 'ping'});

  Future<Map<String, Object?>> sync(String url, String key, int since, Map<String, Object?> changes) =>
      call(url, {'key': key, 'action': 'sync', 'since': since, 'changes': changes});

  /// Returns `{configured, model}`.
  Future<Map<String, Object?>> aiStatus(String url, String key) => call(url, {'key': key, 'action': 'aiStatus'});

  /// Returns the parsed JSON object produced by Gemini (`result`).
  Future<Object?> ai(String url, String key, String prompt) async =>
      (await call(url, {'key': key, 'action': 'ai', 'prompt': prompt}))['result'];
}
