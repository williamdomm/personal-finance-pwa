import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'config/dependencies.dart';
import 'data/repositories/inbox_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'routing/router.dart';
import 'ui/core/l10n/l10n.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/widgets/feedback.dart';
import 'ui/shell/widgets/app_lock.dart';
import 'ui/inbox/widgets/inbox_sheet.dart';
import 'ui/shell/widgets/app_shell.dart';

class PersonalFinanceApp extends StatefulWidget {
  const PersonalFinanceApp({super.key, required this.deps});
  final Dependencies deps;

  @override
  State<PersonalFinanceApp> createState() => _PersonalFinanceAppState();
}

class _PersonalFinanceAppState extends State<PersonalFinanceApp> with WidgetsBindingObserver {
  final GoRouter _router = buildRouter();
  Timer? _themeTimer;
  StreamSubscription<List<SharedMediaFile>>? _shareSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleThemeTick();
    widget.deps.inbox.onNewItems = (n, {recurring = false}) => showToast((recurring ? _l?.recDueN(n) : _l?.ibNewN(n)) ?? '');
    _listenForShares();
  }

  AppLocalizations? get _l {
    final ctx = _router.routerDelegate.navigatorKey.currentContext;
    return ctx == null ? null : AppLocalizations.of(ctx);
  }

  /// Text shared from another app (bank SMS) goes to the inbox (FR-025).
  void _listenForShares() {
    Future<void> handle(List<SharedMediaFile> files) async {
      final text = files.where((f) => f.type == SharedMediaType.text || f.type == SharedMediaType.url).map((f) => f.path).join('\n');
      if (text.trim().isEmpty) return;
      final ok = await widget.deps.inbox.add(IncomingMessage(text: text, source: 'share'));
      final ctx = _router.routerDelegate.navigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      if (ok) {
        openInbox(ctx);
      } else {
        showToast(AppLocalizations.of(ctx).ibShareNone, error: true);
      }
    }

    try {
      _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen(handle);
      ReceiveSharingIntent.instance.getInitialMedia().then((files) {
        handle(files);
        ReceiveSharingIntent.instance.reset();
      });
    } catch (_) {
      // Sharing is not available on this platform.
    }
  }

  /// Auto theme switches at 06:00 and 18:00 even while the app stays open.
  void _scheduleThemeTick() {
    _themeTimer?.cancel();
    final now = DateTime.now();
    final next = now.hour < 6
        ? DateTime(now.year, now.month, now.day, 6)
        : now.hour < 18
            ? DateTime(now.year, now.month, now.day, 18)
            : DateTime(now.year, now.month, now.day + 1, 6);
    _themeTimer = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (mounted) setState(_scheduleThemeTick);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_scheduleThemeTick);
  }

  @override
  void dispose() {
    _themeTimer?.cancel();
    _shareSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: widget.deps.providers,
      child: Consumer<SettingsRepository>(builder: (context, settings, _) {
        final mode = themeModeOf(settings.theme);
        final dark = mode == ThemeMode.dark;
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        ));
        return MaterialApp.router(
          onGenerateTitle: (ctx) => 'Finance',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: messengerKey,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: mode,
          locale: settings.language.isEmpty ? null : Locale(settings.language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Phone language decides when the user has not chosen (FR-090): Vietnamese if vi, else English.
          localeResolutionCallback: (locale, supported) =>
              locale?.languageCode == 'vi' ? const Locale('vi') : const Locale('en'),
          routerConfig: _router,
          builder: (context, child) => AppLock(child: ToastHost(child: child ?? const SizedBox.shrink())),
        );
      }),
    );
  }
}
