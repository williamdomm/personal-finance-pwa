import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/repositories/groups_repository.dart';
import '../../../domain/models/group.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/group_detail_view_model.dart';
import 'group_sheets.dart';
import 'groups_screen.dart';
import 'member_avatar.dart';

/// One group (FR-101): your balance, suggested payments, expenses and payments, live for every member.
class GroupDetailScreen extends StatelessWidget {
  const GroupDetailScreen({super.key, required this.groupId});
  final String groupId;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<GroupsRepository>();
    return ChangeNotifierProvider(
      create: (_) => GroupDetailViewModel(repo.service, groupId, repo.uid ?? ''),
      child: const _GroupDetailView(),
    );
  }
}

class _GroupDetailView extends StatelessWidget {
  const _GroupDetailView();

  String _name(BuildContext context, Group g, String uid, String me) => uid == me ? context.l.grpYou : g.nameOf(uid);

  Future<void> _leave(BuildContext context, GroupDetailViewModel vm) async {
    final l = context.l;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(l.grpLeaveConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(l.grpLeave, style: TextStyle(color: context.fin.expense))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final nav = Navigator.of(context);
    try {
      await vm.leave();
      showToast(l.grpLeft);
      nav.maybePop();
    } catch (e) {
      showToast(groupErrorText(l, e), error: true);
    }
  }

  void _invite(BuildContext context, Group g) {
    final l = context.l;
    showAppSheet<void>(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(l.grpInvite),
        Text(l.grpCode, style: context.text.bodySmall, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        SelectableText(g.inviteCode, textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 8)),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: g.inviteCode));
                showToast(l.grpCodeCopied);
              },
              icon: const Icon(Icons.copy_rounded),
              label: Text(l.grpCode),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: () => SharePlus.instance.share(ShareParams(text: l.grpInviteText(g.name, g.inviteCode))),
              icon: const Icon(Icons.share_rounded),
              label: Text(l.grpInvite),
            ),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<GroupDetailViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final g = vm.group;
    if (g == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: vm.ready
              ? EmptyState('📡', vm.error == null ? l.grpLeft : groupErrorText(l, vm.error!))
              : const CircularProgressIndicator(),
        ),
      );
    }
    final me = vm.me;
    final mine = vm.myBalance;
    return Scaffold(
      appBar: AppBar(
        title: Text(g.name),
        actions: [
          IconButton(tooltip: l.grpInvite, onPressed: () => _invite(context, g), icon: const Icon(Icons.person_add_alt_1_rounded)),
          PopupMenuButton<String>(
            onSelected: (_) => _leave(context, vm),
            itemBuilder: (_) => [PopupMenuItem(value: 'leave', child: Text(l.grpLeave))],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openGroupExpenseForm(context, vm),
        icon: const Icon(Icons.add_rounded),
        label: Text(l.grpAddExpense),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 110), children: [
        // Your balance
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: fin.hero, borderRadius: BorderRadius.circular(kRadius)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              mine > 0 ? l.grpYouAreOwed(f.money(mine)) : (mine < 0 ? l.grpYouOwe(f.money(-mine)) : l.grpSettled),
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(l.grpTotal(f.money(vm.total), f.money(vm.myShare)), style: TextStyle(color: Colors.white.withValues(alpha: .85))),
            const SizedBox(height: 12),
            Wrap(spacing: -8, children: [
              for (final m in g.members) MemberAvatar(uid: m.uid, name: m.name, photoUrl: m.photoUrl, size: 30),
            ]),
          ]),
        ),
        // Suggested payments
        if (vm.plan.isNotEmpty) ...[
          SectionHeader(l.grpPlan),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(children: [
              for (final t in vm.plan)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: MemberAvatar(uid: t.from, name: g.nameOf(t.from), photoUrl: g.member(t.from)?.photoUrl ?? ''),
                  title: Text(l.grpPays(_name(context, g, t.from, me), _name(context, g, t.to, me)), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(f.money(t.amount), style: TextStyle(color: t.from == me ? fin.expense : (t.to == me ? fin.income : null), fontWeight: FontWeight.w700)),
                  trailing: t.from == me || t.to == me
                      ? TextButton(onPressed: () => openSettleForm(context, vm, t), child: Text(l.grpMarkPaid))
                      : null,
                ),
            ]),
          ),
        ],
        // Expenses
        SectionHeader(l.grpExpenses),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: vm.expenses.isEmpty
              ? EmptyState('🧾', l.grpNoExpenses)
              : Column(children: [
                  for (final e in vm.expenses)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => openGroupExpenseDetail(context, vm, e),
                      leading: MemberAvatar(uid: e.paidBy, name: g.nameOf(e.paidBy), photoUrl: g.member(e.paidBy)?.photoUrl ?? ''),
                      title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${f.date(e.date)} · ${l.grpPaidBy(_name(context, g, e.paidBy, me))}', style: context.text.bodySmall),
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(f.money(e.amount), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          e.split.containsKey(me) ? l.grpYourShare(f.short(e.split[me]!)) : l.grpNotInvolved,
                          style: context.text.bodySmall,
                        ),
                      ]),
                    ),
                ]),
        ),
        // Payments
        if (vm.settlements.isNotEmpty) ...[
          SectionHeader(l.grpPayments),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final s in vm.settlements)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Text('🤝', style: TextStyle(fontSize: 24)),
                  title: Text(l.grpPaid(_name(context, g, s.from, me), _name(context, g, s.to, me))),
                  subtitle: Text(f.date(s.date), style: context.text.bodySmall),
                  trailing: Text(f.money(s.amount), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        ],
      ]),
    );
  }
}
