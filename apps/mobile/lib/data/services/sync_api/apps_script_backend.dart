import 'sync_api_client.dart';
import 'sync_backend.dart';

/// The user's own Apps Script web app + Google Sheet (v1 contract, NFR-022).
class AppsScriptBackend implements SyncBackend {
  AppsScriptBackend(this._api, this.url, this.key);

  final SyncApiClient _api;
  final String url;
  final String key;

  @override
  String get id => 'sheets';

  @override
  Future<SyncResponse> sync(int since, Map<String, List<Map<String, Object?>>> changes) async {
    final res = await _api.sync(url, key, since, changes);
    return SyncResponse(
      cursor: (res['serverTs'] as num?)?.toInt() ?? since,
      changes: (res['changes'] as Map?)?.cast<String, Object?>() ?? const {},
    );
  }
}
