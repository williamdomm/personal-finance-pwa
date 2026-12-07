import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repositories/auth_repository.dart';
import '../data/repositories/groups_repository.dart';
import '../data/repositories/inbox_repository.dart';
import '../data/repositories/ledger_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/sync_repository.dart';
import '../data/services/ai/cloud_ai_service.dart';
import '../data/services/ai/on_device_ai_service.dart';
import '../data/services/database/app_database.dart';
import '../data/services/device_auth/device_auth_service.dart';
import '../data/services/groups/groups_service.dart';
import '../data/services/notifications/bank_notification_service.dart';
import '../ui/add_transaction/view_models/transactions_view_model.dart';
import '../ui/inbox/view_models/inbox_view_model.dart';
import '../ui/plans/view_models/plans_view_model.dart';
import '../ui/settings/view_models/settings_view_model.dart';
import '../ui/shell/view_models/shell_view_model.dart';
import 'firebase_options.dart';

/// Services → repositories → view models, created once at startup.
class Dependencies {
  Dependencies._(this.db, this.ai, this.cloudAi, this.notifications, this.ledger, this.settings, this.auth, this.sync, this.inbox, this.groups);

  final AppDatabase db;
  final OnDeviceAiService ai;
  final CloudAiService cloudAi;
  final BankNotificationService notifications;
  final LedgerRepository ledger;
  final SettingsRepository settings;
  final AuthRepository auth;
  final SyncRepository sync;
  final InboxRepository inbox;
  final GroupsRepository groups;
  final DeviceAuthService deviceAuth = DeviceAuthService();

  static Future<Dependencies> create() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // No Firestore disk cache: personal data has its own SQLite copy, and group data (other
    // people's money) must not stay on the phone after sign-out. Groups need a connection.
    final firestore = FirebaseFirestore.instance..settings = const Settings(persistenceEnabled: false);
    final auth = AuthRepository(FirebaseAuth.instance, GoogleSignIn.instance);
    final db = AppDatabase();
    final ai = OnDeviceAiService();
    final cloudAi = CloudAiService();
    final notifications = BankNotificationService();
    final settings = SettingsRepository(await SharedPreferences.getInstance(), const FlutterSecureStorage());
    await settings.load();
    final ledger = LedgerRepository(db);
    await ledger.load();
    final sync = SyncRepository(db, ledger, auth, firestore);
    final inbox = InboxRepository(db, ledger, settings, notifications);
    final groups = GroupsRepository(GroupsService(firestore), auth);
    return Dependencies._(db, ai, cloudAi, notifications, ledger, settings, auth, sync, inbox, groups);
  }

  /// Starts background work (sync, notification queue) after the first frame.
  Future<void> start() async {
    await auth.start();
    await sync.start();
    await inbox.start();
  }

  List<SingleChildWidget> get providers => [
        ChangeNotifierProvider.value(value: settings),
        Provider.value(value: deviceAuth),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: groups),
        ChangeNotifierProvider.value(value: sync),
        ChangeNotifierProvider(create: (_) => ShellViewModel(ledger, inbox)),
        ChangeNotifierProvider(create: (_) => TransactionsViewModel(ledger, settings, inbox, sync, cloudAi, ai)),
        ChangeNotifierProvider(create: (_) => SettingsViewModel(ledger, settings, sync, auth, ai, notifications, deviceAuth)),
        ChangeNotifierProvider(create: (_) => InboxViewModel(inbox, ledger)),
        ChangeNotifierProvider(create: (_) => PlansViewModel(ledger, settings, inbox)),
      ];
}
