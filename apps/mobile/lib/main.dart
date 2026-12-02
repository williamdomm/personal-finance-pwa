import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'app.dart';
import 'config/dependencies.dart';

/// Personal Finance – offline-first money tracking that syncs to the user's own Google Sheet.
Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  // Keep the themed launch screen until the first frame is drawn (FR-095).
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final deps = await Dependencies.create();
  runApp(PersonalFinanceApp(deps: deps));

  binding.addPostFrameCallback((_) {
    FlutterNativeSplash.remove();
    deps.start();
  });
}
