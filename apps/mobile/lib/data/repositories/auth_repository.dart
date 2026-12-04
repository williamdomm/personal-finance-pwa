import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The signed-in Google account (Firebase Authentication). On Android the web client id
/// for Google sign-in comes from google-services.json (`default_web_client_id`).
class AuthRepository extends ChangeNotifier {
  AuthRepository(this._auth, this._google);

  final FirebaseAuth _auth;
  final GoogleSignIn _google;
  StreamSubscription<User?>? _sub;
  bool _initialized = false;

  User? get user => _auth.currentUser;
  bool get signedIn => user != null;
  String get email => user?.email ?? '';
  String get name => user?.displayName ?? '';

  Future<void> start() async {
    _sub = _auth.authStateChanges().listen((_) => notifyListeners());
  }

  Future<void> _init() async {
    if (_initialized) return;
    await _google.initialize();
    _initialized = true;
  }

  /// Shows the system account picker and signs in to Firebase. Returns false if cancelled.
  Future<bool> signIn() async {
    await _init();
    final GoogleSignInAccount account;
    try {
      account = await _google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    final idToken = account.authentication.idToken;
    await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    notifyListeners();
    return true;
  }

  Future<void> signOut() async {
    await _auth.signOut();
    try {
      await _init();
      await _google.signOut();
    } catch (_) {}
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
