import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/inbox_repository.dart';
import '../data/repositories/ledger_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/sync_repository.dart';
import '../data/services/ai/cloud_ai_service.dart';
import '../data/services/ai/on_device_ai_service.dart';
import '../data/services/database/app_database.dart';
import '../data/services/notifications/bank_notification_service.dart';
import '../data/services/sync_api/sync_api_client.dart';
import '../ui/add_transaction/view_models/transactions_view_model.dart';
import '../ui/inbox/view_models/inbox_view_model.dart';
import '../ui/settings/view_models/settings_view_model.dart';
import '../ui/shell/view_models/shell_view_model.dart';
import 'firebase_options.dart';

/// Services → repositories → view models, created once at startup.
class Dependencies {
  Dependencies._(this.db, this.api, this.ai, this.cloudAi, this.notifications, this.ledger, this.settings, this.auth, this.sync, this.inbox);

  final AppDatabase db;
  final SyncApiClient api;
  final OnDeviceAiService ai;
  final CloudAiService cloudAi;
  final BankNotificationService notifications;
  final LedgerRepository ledger;
  final SettingsRepository settings;
  final AuthRepository auth;
  final SyncRepository sync;
  final InboxRepository inbox;

  static Future<Dependencies> create() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    final firestore = FirebaseFirestore.instance
      // The app keeps its own SQLite copy; no second offline cache.
      ..settings = const Settings(persistenceEnabled: false);
    final auth = AuthRepository(FirebaseAuth.instance, GoogleSignIn.instance);
    final db = AppDatabase();
    final api = SyncApiClient();
    final ai = OnDeviceAiService();
    final cloudAi = CloudAiService();
    final notifications = BankNotificationService();
    final settings = SettingsRepository(await SharedPreferences.getInstance(), const FlutterSecureStorage());
    await settings.load();
    final ledger = LedgerRepository(db);
    await ledger.load();
    final sync = SyncRepository(db, api, ledger, settings, auth, firestore);
    final inbox = InboxRepository(db, ledger, settings, notifications);
    return Dependencies._(db, api, ai, cloudAi, notifications, ledger, settings, auth, sync, inbox);
  }

  /// Starts background work (sync, notification queue) after the first frame.
  Future<void> start() async {
    await auth.start();
    await sync.start();
    await inbox.start();
  }

  List<SingleChildWidget> get providers => [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => ShellViewModel(ledger, settings, sync, inbox)),
        ChangeNotifierProvider(create: (_) => TransactionsViewModel(ledger, settings, inbox, sync, cloudAi, ai)),
        ChangeNotifierProvider(create: (_) => SettingsViewModel(ledger, settings, sync, auth, ai, cloudAi, notifications)),
        ChangeNotifierProvider(create: (_) => InboxViewModel(inbox, ledger)),
      ];
}
