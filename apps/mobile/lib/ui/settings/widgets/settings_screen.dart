import 'package:material_ui/material_ui.dart';
import 'package:on_device_ai/on_device_ai.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../inbox/view_models/inbox_view_model.dart';
import '../../inbox/widgets/inbox_sheet.dart';
import '../../shell/widgets/page_header.dart';
import '../view_models/settings_view_model.dart';
import 'forms.dart';

/// The theme actually shown now (auto = dark 18:00–06:00).
bool isDarkNow(ThemePref p) => switch (p) {
      ThemePref.dark => true,
      ThemePref.light => false,
      ThemePref.auto => DateTime.now().hour >= 18 || DateTime.now().hour < 6,
    };

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        PageHeader(title: l.titleSettings, showMonth: false),
        const SizedBox(height: 12),
        const _Account(),
        const _Appearance(),
        // Everything else: one short list; each row opens its section in a sheet.
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            const _LockRow(),
            _NavRow(Icons.account_balance_wallet_outlined, l.setWallets, (_) => const _Wallets()),
            _NavRow(Icons.category_outlined, l.setCategories, (_) => const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Categories(type: EntryType.expense),
                  SizedBox(height: 20),
                  _Categories(type: EntryType.income),
                ])),
            _NavRow(Icons.notifications_active_outlined, l.setBank, (_) => const _Bank()),
            _NavRow(Icons.auto_awesome_outlined, l.setAi, (_) => const _Ai()),
            _NavRow(Icons.tune_rounded, l.setPrefs, (_) => const _Preferences()),
            _NavRow(Icons.backup_outlined, l.setBackup, (_) => const _Backup(), last: true),
          ]),
        ),
      ].map((w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w)).toList(),
    );
  }
}

/// App lock on / off (FR-098); both directions need the fingerprint / face / PIN.
class _LockRow extends StatefulWidget {
  const _LockRow();

  @override
  State<_LockRow> createState() => _LockRowState();
}

class _LockRowState extends State<_LockRow> {
  bool _busy = false;

  Future<void> _toggle(bool on) async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final err = await vm.setAppLock(on, l.lockReason);
      if (err == 'unsupported') return showToast(l.lockUnsupported, error: true);
      if (err == null) showToast(on ? l.lockOn : l.lockOff);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = context.select<SettingsViewModel, bool>((s) => s.appLock);
    final l = context.l, fin = context.fin;
    return Column(children: [
      InkWell(
        onTap: () => _toggle(!on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            Icon(Icons.fingerprint_rounded, color: context.colors.primary, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.lockTitle, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text(l.lockSub, style: context.text.bodySmall),
              ]),
            ),
            Switch(value: on, onChanged: _busy ? null : _toggle),
          ]),
        ),
      ),
      Divider(height: 1, indent: 52, color: fin.line),
    ]);
  }
}

/// Marks content shown inside a settings sheet, where sections drop their own card.
class _InSheet extends InheritedWidget {
  const _InSheet({required super.child});
  static bool of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<_InSheet>() != null;
  @override
  bool updateShouldNotify(_InSheet old) => false;
}

class _NavRow extends StatelessWidget {
  const _NavRow(this.icon, this.title, this.builder, {this.last = false});
  final IconData icon;
  final String title;
  final WidgetBuilder builder;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final fin = context.fin;
    return Column(children: [
      InkWell(
        onTap: () => showAppSheet<void>(context, (c) => _InSheet(child: builder(c))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Icon(icon, color: context.colors.primary, size: 22),
            const SizedBox(width: 14),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
            Icon(Icons.chevron_right_rounded, color: fin.muted),
          ]),
        ),
      ),
      if (!last) Divider(height: 1, indent: 52, color: fin.line),
    ]);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.trailing});
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(title, style: _InSheet.of(context) ? context.text.headlineSmall : context.text.titleMedium)), ?trailing]),
      const SizedBox(height: 8),
      ...children,
    ]);
    return _InSheet.of(context) ? body : AppCard(child: body);
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: subtitle == null ? null : Text(subtitle!, style: context.text.bodySmall),
        value: value,
        onChanged: onChanged,
      );
}

class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l, fin = context.fin;
    final dark = isDarkNow(vm.theme);
    final current = vm.language.isEmpty ? Localizations.localeOf(context).languageCode : vm.language;
    return _Section(title: l.setAppearance, children: [
      FieldLabel(l.setLanguage),
      Segmented<String>(items: const [('vi', '🇻🇳 Tiếng Việt'), ('en', '🇬🇧 English')], value: current, onChanged: vm.setLanguage),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.setTheme, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${dark ? l.themeDark : l.themeLight}${vm.theme == ThemePref.auto ? ' · ${l.themeAutoShort}' : ''}', style: context.text.bodySmall),
          ]),
        ),
        // Sun / moon switch (FR-091)
        GestureDetector(
          onTap: () => vm.setTheme(dark ? ThemePref.light : ThemePref.dark),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 72,
            height: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: dark ? const Color(0xFF262150) : const Color(0xFFFFF3C4), borderRadius: BorderRadius.circular(99)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: dark ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: dark ? const Color(0xFF8B7DFF) : Colors.white, shape: BoxShape.circle),
                child: Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, size: 18, color: dark ? Colors.white : fin.warning),
              ),
            ),
          ),
        ),
      ]),
      _SwitchRow(
        title: l.themeAuto,
        subtitle: l.themeAutoHint,
        value: vm.theme == ThemePref.auto,
        onChanged: (on) => vm.setTheme(on ? ThemePref.auto : (dark ? ThemePref.dark : ThemePref.light)),
      ),
    ]);
  }
}

class _Preferences extends StatelessWidget {
  const _Preferences();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l;
    return _Section(title: l.setPrefs, children: [
      FieldLabel(l.setDefWallet),
      DropdownButtonFormField<String>(
        initialValue: vm.defaultWallet.isEmpty ? null : vm.defaultWallet,
        items: [for (final w in vm.ledger.wallets) DropdownMenuItem(value: w.id, child: Text('${w.icon}  ${l.walletName(w)}'))],
        onChanged: (v) async {
          if (v == null) return;
          await vm.setDefaultWallet(v);
          showToast(l.setWalletSaved);
        },
      ),
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.setDefWalletHint, style: context.text.bodySmall)),
    ]);
  }
}

/// Account (FR-080–FR-083): guest mode until the user signs in with Google.
class _Account extends StatefulWidget {
  const _Account();

  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  bool _busy = false;

  String _ago(AppLocalizations l, int ms) {
    if (ms == 0) return l.timeNever;
    final s = (DateTime.now().millisecondsSinceEpoch - ms) ~/ 1000;
    if (s < 60) return l.timeNow;
    if (s < 3600) return l.timeMin(s ~/ 60);
    if (s < 86400) return l.timeHour(s ~/ 3600);
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${context.fmt.date(d.toIso8601String().substring(0, 10))} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _signIn() async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    if (!vm.online) return showToast(l.setNeedOnline, error: true);
    setState(() => _busy = true);
    try {
      if (await vm.signIn()) showToast(l.googleWelcome);
    } catch (e) {
      showToast(l.googleFailed(syncErrorText(l, e)), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    final keep = await showAppSheet<bool>(context, (ctx) => _SignOutSheet(pending: vm.pending));
    if (keep == null) return;
    await vm.signOut(keepData: keep);
    showToast(keep ? l.googleSignedOut : l.signOutRemoved);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l, fin = context.fin;
    if (!vm.signedIn) {
      return _Section(title: l.setAccount, children: [
        Row(children: [
          Icon(Icons.person_outline_rounded, color: fin.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(l.guestTitle, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(l.guestHint, style: context.text.bodySmall)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _busy ? null : _signIn,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.account_circle_outlined),
          label: Text(l.googleSignIn),
        ),
      ]);
    }
    // Compact: who is signed in, sync status in one line, Sign out as a text action.
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: context.colors.primaryContainer, shape: BoxShape.circle),
            child: Text(
              (vm.accountName.isNotEmpty ? vm.accountName : vm.accountEmail).characters.first.toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: context.colors.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(vm.accountName.isNotEmpty ? vm.accountName : vm.accountEmail,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Row(children: [
                Icon(vm.syncError.isEmpty ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                    size: 15, color: vm.syncError.isEmpty ? fin.income : fin.expense),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    vm.syncing ? l.syncing : (vm.pending == 0 ? l.syncedAgo(_ago(l, vm.lastSync)) : l.syncInfo(_ago(l, vm.lastSync), vm.pending)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ),
              ]),
            ]),
          ),
          TextButton(onPressed: _signOut, child: Text(l.googleSignOut)),
        ]),
        if (vm.syncError.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10, right: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: fin.expenseSoft, borderRadius: BorderRadius.circular(12)),
            child: Text('${l.syncErrorX(vm.syncError)}\n${l.syncAutoRetry}', style: TextStyle(color: fin.expense, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}

/// Asks what happens to the data on this phone when signing out: keep (true) or remove (false).
class _SignOutSheet extends StatelessWidget {
  const _SignOutSheet({required this.pending});
  final int pending;

  @override
  Widget build(BuildContext context) {
    final l = context.l, fin = context.fin;
    Widget option(IconData icon, String title, String hint, bool value, {Color? color}) => Card(
          margin: const EdgeInsets.only(top: 10),
          child: ListTile(
            leading: Icon(icon, color: color),
            title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
            subtitle: Text(hint),
            onTap: () => Navigator.of(context).pop(value),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(l.signOutTitle),
        Text(l.signOutHint, style: context.text.bodyMedium),
        if (pending > 0)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: fin.expenseSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(l.signOutPending(pending), style: TextStyle(color: fin.expense, fontWeight: FontWeight.w600)),
          ),
        option(Icons.phone_android_rounded, l.signOutKeep, l.signOutKeepHint, true),
        option(Icons.delete_outline_rounded, l.signOutRemove, l.signOutRemoveHint, false, color: fin.expense),
      ]),
    );
  }
}

class _Ai extends StatefulWidget {
  const _Ai();

  @override
  State<_Ai> createState() => _AiState();
}

class _AiState extends State<_Ai> {
  AiModelStatus? _nano;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final vm = context.read<SettingsViewModel>();
    final nano = await vm.onDeviceStatus();
    if (mounted) {
      setState(() {
        _nano = nano;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l, fin = context.fin;
    final ready = TextStyle(color: fin.income, fontWeight: FontWeight.w700);
    final nanoText = switch (_nano) {
      null => (l.loading, null),
      AiModelStatus.available => (l.aiReady, ready),
      AiModelStatus.downloadable => (l.aiNotDl, null),
      AiModelStatus.downloading => (l.aiDling, null),
      AiModelStatus.unavailable => (l.aiUnsupported, null),
    };
    final cloudText = switch (vm.cloudStatus()) {
      CloudAiStatus.needSignIn => (l.aiNeedSignIn, null),
      CloudAiStatus.offline => (l.aiOffline, null),
      CloudAiStatus.ready => ('${l.aiReady} · ${vm.cloudModel}', ready),
    };
    Widget row(String label, (String, TextStyle?) value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Flexible(child: Text(value.$1, textAlign: TextAlign.right, style: value.$2 ?? context.text.bodySmall)),
          ]),
        );
    return _Section(title: l.setAi, children: [
      _SwitchRow(title: l.setAiOn, value: vm.aiEnabled, onChanged: vm.setAiEnabled),
      row(l.setAiNano, nanoText),
      row(l.setAiCloud, cloudText),
      if (_nano == AiModelStatus.downloadable)
        OutlinedButton(
          onPressed: () async {
            try {
              await vm.downloadModel();
              showToast(l.aiDlStarted);
              Future.delayed(const Duration(seconds: 4), _refresh);
            } catch (e) {
              showToast('$e', error: true);
            }
          },
          child: Text(l.setAiDl),
        ),
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.setAiHint, style: context.text.bodySmall)),
    ]);
  }
}

class _Bank extends StatefulWidget {
  const _Bank();

  @override
  State<_Bank> createState() => _BankState();
}

class _BankState extends State<_Bank> with WidgetsBindingObserver {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's notification-access screen: refresh the status (FR-021).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final on = await context.read<SettingsViewModel>().notificationsEnabled();
    if (mounted) setState(() => _enabled = on);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final inbox = context.watch<InboxViewModel>();
    final l = context.l, fin = context.fin;
    return _Section(title: l.setBank, children: [
      if (vm.notificationsSupported) ...[
        Text(
          _enabled == null ? l.setChecking : (_enabled! ? l.setNotifOn : l.setNotifOff),
          style: TextStyle(fontWeight: FontWeight.w700, color: _enabled == null ? fin.muted : (_enabled! ? fin.income : fin.expense)),
        ),
        // How-to only while access is off; once it works there's nothing to explain.
        if (_enabled != true) Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.setBankHintNative, style: context.text.bodySmall)),
      ],
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => openInbox(context), child: Text(l.setInbox(inbox.items.length)))),
        if (vm.notificationsSupported) ...[
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () async {
                try {
                  await vm.openNotificationSettings();
                } catch (_) {
                  showToast(l.setNativeErr, error: true);
                }
              },
              child: Text(_enabled == true ? l.setSettingsBtn : l.setEnable),
            ),
          ),
        ],
      ]),
    ]);
  }
}

class _Wallets extends StatelessWidget {
  const _Wallets();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    return _Section(
      title: l.setWallets,
      trailing: TextButton(onPressed: () => openWalletForm(context, null), child: Text(l.setAddWallet)),
      children: [
        if (vm.ledger.wallets.isEmpty) EmptyState('👛', l.setNoWallets),
        for (final w in vm.ledger.wallets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => openWalletForm(context, w),
            leading: IconTile(w.icon),
            title: Text(l.walletName(w), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(l.setOpening(f.money(w.initial)), style: context.text.bodySmall),
            trailing: Text(f.money(vm.walletBalance(w.id)),
                style: TextStyle(fontWeight: FontWeight.w700, color: vm.walletBalance(w.id) < 0 ? fin.expense : null)),
          ),
      ],
    );
  }
}

class _Categories extends StatelessWidget {
  const _Categories({required this.type});
  final EntryType type;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    final l = context.l;
    return _Section(
      title: type == EntryType.expense ? l.setExpCats : l.setIncCats,
      trailing: TextButton(onPressed: () => openCategoryForm(context, null, type: type), child: Text(l.setAddCat)),
      children: [
        CategoryGrid(categories: vm.ledger.categoriesOf(type), onTap: (c) => openCategoryForm(context, c)),
      ],
    );
  }
}

class _Backup extends StatelessWidget {
  const _Backup();

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    return _Section(title: l.setBackup, children: [
      Text(l.setBackupHint, style: context.text.bodySmall),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: vm.exportBackup, child: Text(l.setExport))),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton(
            onPressed: () async {
              try {
                final n = await vm.importBackup();
                if (n != null) showToast(l.impDone(n));
              } on FormatException {
                showToast(l.impBad, error: true);
              } catch (e) {
                showToast(l.impFail('$e'), error: true);
              }
            },
            child: Text(l.setImport),
          ),
        ),
      ]),
    ]);
  }
}
