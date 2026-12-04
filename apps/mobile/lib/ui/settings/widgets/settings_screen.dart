import 'package:material_ui/material_ui.dart';
import 'package:on_device_ai/on_device_ai.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../data/services/sync_api/sync_api_client.dart';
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        PageHeader(title: l.titleSettings, showMonth: false),
        const SizedBox(height: 12),
        const _Account(),
        const _Appearance(),
        const _Preferences(),
        const _Ai(),
        const _Bank(),
        const _Wallets(),
        const _Categories(type: EntryType.expense),
        const _Categories(type: EntryType.income),
        const _Backup(),
      ].map((w) => Padding(padding: const EdgeInsets.only(bottom: 12), child: w)).toList(),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.trailing});
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text(title, style: context.text.titleMedium)), ?trailing]),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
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
      const SizedBox(height: 6),
      _SwitchRow(title: l.setBubble, subtitle: l.setBubbleHint, value: vm.bubbleEnabled, onChanged: vm.setBubbleEnabled),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: vm.resetBubble, child: Text(l.setBubbleReset))),
    ]);
  }
}

/// Account & sync (FR-080–FR-083): guest mode until the user signs in with Google.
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

  Future<void> _syncNow() async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    try {
      final n = await vm.syncNow();
      showToast(n > 0 ? l.syncDoneN(n) : l.syncDone);
    } catch (e) {
      showToast(l.syncErrorX(syncErrorText(l, e)), error: true);
    }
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
    return _Section(title: l.setAccount, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: fin.card2, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(Icons.verified_user_outlined, color: fin.income),
          const SizedBox(width: 10),
          Expanded(child: Text(l.googleSignedIn(vm.accountEmail), style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      ),
      const SizedBox(height: 10),
      Text(l.syncInfo(_ago(l, vm.lastSync), vm.pending), style: context.text.bodySmall),
      if (vm.syncError.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: fin.expenseSoft, borderRadius: BorderRadius.circular(12)),
          child: Text(vm.syncError, style: TextStyle(color: fin.expense, fontWeight: FontWeight.w600)),
        ),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(l.googleHint, style: context.text.bodySmall)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: _signOut, child: Text(l.googleSignOut))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton(onPressed: _syncNow, child: Text(l.setSyncNow))),
      ]),
    ]);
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

/// One-time import from the v1 Google Sheet (Apps Script URL + sync key).
class _SheetImportSheet extends StatefulWidget {
  const _SheetImportSheet();

  @override
  State<_SheetImportSheet> createState() => _SheetImportSheetState();
}

class _SheetImportSheetState extends State<_SheetImportSheet> {
  late final _url = TextEditingController(text: context.read<SettingsViewModel>().sheetUrl);
  late final _key = TextEditingController(text: context.read<SettingsViewModel>().sheetKey);
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    final url = _url.text.trim(), key = _key.text.trim();
    if (!SyncApiClient.isValidUrl(url)) return showToast(l.setBadUrl, error: true);
    if (key.isEmpty) return showToast(l.setNeedKey, error: true);
    if (!vm.online) return showToast(l.setNeedOnline, error: true);
    setState(() => _busy = true);
    try {
      final n = await vm.importFromSheet(url, key);
      if (mounted) Navigator.of(context).pop();
      showToast(l.impDone(n));
    } catch (e) {
      showToast(l.impFail(syncErrorText(l, e)), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(l.sheetImport),
        Text(l.sheetImportHint, style: context.text.bodySmall),
        FieldLabel(l.setUrl),
        TextField(controller: _url, autocorrect: false, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'https://script.google.com/macros/s/…/exec')),
        FieldLabel(l.setKey),
        TextField(controller: _key, autocorrect: false, decoration: InputDecoration(hintText: l.setKeyPh)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _import,
          child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.sheetImportBtn),
        ),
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
  CloudAiStatus? _cloud;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final vm = context.read<SettingsViewModel>();
    final nano = await vm.onDeviceStatus();
    final cloud = await vm.cloudStatus();
    if (mounted) {
      setState(() {
        _nano = nano;
        _cloud = cloud;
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
    final cloudText = switch (_cloud) {
      null => (l.loading, null),
      CloudAiStatus.needSignIn => (l.aiNeedSignIn, null),
      CloudAiStatus.offline => (l.aiOffline, null),
      CloudAiStatus.ready => ('${l.aiReady} · ${vm.cloudModel}', ready),
      CloudAiStatus.notConfigured => (l.aiNotConfigured, null),
      CloudAiStatus.unavailable => (l.aiUnavailable, null),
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
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.setBankHintNative, style: context.text.bodySmall)),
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
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => showAppSheet<void>(context, (_) => const _SheetImportSheet()),
        icon: const Icon(Icons.table_chart_outlined),
        label: Text(l.sheetImport),
      ),
    ]);
  }
}
