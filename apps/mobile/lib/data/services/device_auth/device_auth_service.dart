import 'package:local_auth/local_auth.dart';

/// Fingerprint / face with the phone's PIN, pattern or password as fallback (app lock, FR-098).
class DeviceAuthService {
  DeviceAuthService([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();
  final LocalAuthentication _auth;

  /// True when the phone has a screen lock (biometrics or PIN / pattern / password).
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Shows the system prompt; false if cancelled or failed.
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on LocalAuthException {
      return false;
    }
  }
}
