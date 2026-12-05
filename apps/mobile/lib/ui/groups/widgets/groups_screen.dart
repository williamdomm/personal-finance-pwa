import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/groups_repository.dart';
import '../../../data/repositories/sync_repository.dart';
import '../../../data/services/groups/groups_service.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../shell/widgets/page_header.dart';
import '../view_models/groups_view_model.dart';
import 'member_avatar.dart';

/// Localised message for a failed group action.
String groupErrorText(AppLocalizations l, Object e) {
  if (e is GroupException && e.offline) return l.setNeedOnline;
  if (e is GroupException) return l.grpFailed(e.message);
  return l.grpFailed(syncErrorText(l, e));
}

/// "Groups & split bills" (FR-100): list, create, join with a code; sign-in prompt for guests.
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (c) => GroupsViewModel(c.read<GroupsRepository>(), c.read<AuthRepository>(), c.read<SyncRepository>()),
        child: const _GroupsView(),
      );
}

class _GroupsView extends StatelessWidget {
  const _GroupsView();

  Future<void> _signIn(BuildContext context) async {
    final vm = context.read<GroupsViewModel>();
    final l = context.l;
    if (!vm.online) return showToast(l.setNeedOnline, error: true);
    try {
      if (await vm.signIn()) showToast(l.googleWelcome);
    } catch (e) {
      showToast(l.googleFailed(syncErrorText(l, e)), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<GroupsViewModel>();
    final l = context.l, fin = context.fin;
    return Scaffold(
      appBar: AppBar(title: Text(l.grpTitle)),
      body: !vm.signedIn
          ? ListView(padding: const EdgeInsets.all(16), children: [
              AppCard(
                child: Column(children: [
                  const Text('👥', style: TextStyle(fontSize: 44)),
                  const SizedBox(height: 8),
                  Text(l.grpSignInTitle, style: context.text.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text(l.grpSignInHint, style: context.text.bodySmall, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(onPressed: () => _signIn(context), icon: const Icon(Icons.account_circle_outlined), label: Text(l.googleSignIn)),
                ]),
              ),
            ])
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => showAppSheet<void>(context, (_) => _NameSheet(vm: vm)),
                    icon: const Icon(Icons.group_add_rounded),
                    label: Text(l.grpCreate),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showAppSheet<void>(context, (_) => _JoinSheet(vm: vm)),
                    icon: const Icon(Icons.vpn_key_outlined),
                    label: Text(l.grpJoin),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              if (vm.loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else if (vm.error != null && vm.groups.isEmpty)
                AppCard(child: EmptyState('📡', vm.online ? groupErrorText(l, vm.error!) : l.setNeedOnline))
              else if (vm.groups.isEmpty)
                AppCard(child: EmptyState('👥', l.grpEmpty))
              else
                for (final g in vm.groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => context.push('/groups/${g.id}'),
                      child: Row(children: [
                        SizedBox(
                          width: 56,
                          height: 36,
                          child: Stack(children: [
                            for (final (i, m) in g.members.take(3).indexed)
                              Positioned(left: i * 10.0, child: MemberAvatar(uid: m.uid, name: m.name, photoUrl: m.photoUrl, size: 34)),
                          ]),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            Text(l.grpMembers(g.members.length), style: context.text.bodySmall),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: fin.muted),
                      ]),
                    ),
                  ),
            ]),
    );
  }
}

/// Create a group.
class _NameSheet extends StatefulWidget {
  const _NameSheet({required this.vm});
  final GroupsViewModel vm;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l;
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    try {
      final id = await widget.vm.create(name);
      if (mounted) Navigator.of(context).pop();
      showToast(l.grpCreated);
      router.push('/groups/$id');
    } catch (e) {
      showToast(groupErrorText(l, e), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.grpCreate),
      FieldLabel(l.grpName),
      TextField(controller: _name, autofocus: true, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: l.grpNamePh), onSubmitted: (_) => _save()),
      const SizedBox(height: 8),
      FilledButton(onPressed: _busy ? null : _save, child: _busy ? const _Spinner() : Text(l.grpCreate)),
    ]);
  }
}

/// Join a group with an invite code.
class _JoinSheet extends StatefulWidget {
  const _JoinSheet({required this.vm});
  final GroupsViewModel vm;

  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final l = context.l;
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    try {
      final id = await widget.vm.join(code);
      if (mounted) Navigator.of(context).pop();
      showToast(l.grpJoined);
      router.push('/groups/$id');
    } catch (e) {
      showToast(groupErrorText(l, e), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.grpJoin),
      FieldLabel(l.grpCode),
      TextField(
        controller: _code,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        maxLength: 8,
        style: const TextStyle(fontSize: 22, letterSpacing: 4, fontWeight: FontWeight.w800),
        decoration: InputDecoration(hintText: l.grpCodePh, hintStyle: const TextStyle(fontSize: 15, letterSpacing: 0)),
        onSubmitted: (_) => _join(),
      ),
      const SizedBox(height: 8),
      FilledButton(onPressed: _busy ? null : _join, child: _busy ? const _Spinner() : Text(l.grpJoin)),
    ]);
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
