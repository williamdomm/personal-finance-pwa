import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/ledger.dart';
import '../../../routing/routes.dart';
import '../../../utils/dates.dart';
import '../../add_transaction/view_models/transactions_view_model.dart';
import '../../plans/view_models/plans_view_model.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../inbox/widgets/inbox_sheet.dart';
import '../../settings/widgets/forms.dart';
import '../../shell/view_models/shell_view_model.dart';
import '../../shell/widgets/page_header.dart';

/// Home dashboard (FR-040–FR-045).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final ledger = vm.ledger;
    final now = Totals.of(ledger.monthTx(vm.month));
    final prev = Totals.of(ledger.monthTx(shiftMonth(vm.month, -1)));
    final top = ledger.byCategory(vm.month, EntryType.expense).take(4).toList();
    final alerts = ledger.budgetUsage(vm.month).where((u) => u.level != BudgetLevel.ok).toList();
    final recent = ledger.transactions.take(5).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        PageHeader(
          title: switch (DateTime.now().hour) { < 12 => l.greetMorning, < 18 => l.greetAfternoon, _ => l.greetEvening },
          subtitle: '${f.weekdayLong(todayIso())}, ${f.date(todayIso())}',
        ),
        if (vm.inboxCount > 0) ...[
          AppCard(
            onTap: () => openInbox(context),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              IconTile.icon(Icons.inbox_rounded, color: context.colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.homeInboxN(vm.inboxCount), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(l.homeInboxFrom, style: context.text.bodySmall),
                ]),
              ),
              Text(l.homeReview, style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        _BalanceHero(ledger: ledger),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _MonthTile(income: true, value: now.income, previous: prev.income)),
          const SizedBox(width: 12),
          Expanded(child: _MonthTile(income: false, value: now.expense, previous: prev.expense)),
        ]),
        const SizedBox(height: 12),
        _BudgetCard(usage: ledger.budgetUsage(vm.month), month: vm.month, hasSpending: now.expense > 0),
        const _Shortcuts(),
        const SizedBox(height: 12),
        if (alerts.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final a in alerts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (a.level == BudgetLevel.over ? fin.expense : fin.warning).withValues(alpha: .12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Icon(a.level == BudgetLevel.over ? Icons.warning_amber_rounded : Icons.notifications_active_outlined,
                    size: 20, color: a.level == BudgetLevel.over ? fin.expense : fin.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    a.level == BudgetLevel.over
                        ? l.alertOver(l.categoryName(ledger.category(a.budget.categoryId)), f.short(a.spent - a.budget.limit), a.percent.toStringAsFixed(0))
                        : l.alertNear(l.categoryName(ledger.category(a.budget.categoryId)), a.percent.toStringAsFixed(0)),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
        ],
        if (top.isNotEmpty) ...[
          SectionHeader(l.homeTop, action: l.homeSeeReport, onAction: () {
            vm.setInsightsView(InsightsView.reports);
            context.go('/insights');
          }),
          AppCard(
            child: Column(children: [
              for (final (i, (id, amount)) in top.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Row(children: [
                  Text('${ledger.category(id)?.icon ?? '❔'}  '),
                  Expanded(child: Text(l.categoryName(ledger.category(id)), style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(f.money(amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 8),
                MoneyBar(value: amount, max: top.first.$2, color: hexColor(ledger.category(id)?.color ?? '')),
              ],
            ]),
          ),
        ],
        SectionHeader(l.homeRecent, action: l.seeAll, onAction: () {
          vm.setActivityView(ActivityView.list);
          context.go('/activity');
        }),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: recent.isEmpty
              ? EmptyState('🧾', l.homeEmpty)
              : Column(children: [
                  for (final t in recent) TxTile(tx: t, ledger: ledger, onTap: () => openTxForm(context, tx: t), onDelete: () => deleteWithUndo(context.l, context.read<TransactionsViewModel>(), t)),
                ]),
        ),
      ],
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.ledger});
  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 0, 20),
      decoration: BoxDecoration(
        gradient: context.fin.hero,
        borderRadius: BorderRadius.circular(kRadius + 4),
        boxShadow: [BoxShadow(color: context.colors.primary.withValues(alpha: .18), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.homeBalance, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(f.money(ledger.totalBalance),
              style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1, fontFeatures: [FontFeature.tabularFigures()])),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 20),
            itemCount: ledger.wallets.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final w = ledger.wallets[i];
              final b = ledger.walletBalance(w.id);
              return Material(
                color: Colors.white.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => openWalletForm(context, w),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('${w.icon} ${l.walletName(w)}', style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                      Text(f.money(b),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _MonthTile extends StatelessWidget {
  const _MonthTile({required this.income, required this.value, required this.previous});
  final bool income;
  final int value;
  final int previous;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final color = income ? fin.income : fin.expense;
    final d = previous == 0 ? null : ((value - previous) / previous * 100).round();
    // More income is good; more spending is bad.
    final good = d == null ? null : (income ? d >= 0 : d <= 0);
    // Compact: arrow + label on one line, the amount, and the change vs last month only when known.
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(income ? Icons.south_west_rounded : Icons.north_east_rounded, color: color, size: 18),
          const SizedBox(width: 6),
          Text(income ? l.income : l.expenses, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(f.short(value), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
        ),
        if (d != null) ...[
          const SizedBox(height: 2),
          Text(
            '${d > 0 ? '▲' : d < 0 ? '▼' : '='} ${l.homeVsLast(d.abs().toString())}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: good! ? fin.income : fin.expense),
          ),
        ],
      ]),
    );
  }
}

/// Whole-month budget at a glance (sum of all category budgets); tap → Insights › Budgets.
/// Without budgets: a one-line prompt, shown only once there is spending to budget.
class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.usage, required this.month, required this.hasSpending});
  final List<BudgetUsage> usage;
  final String month;
  final bool hasSpending;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt, fin = context.fin;
    void open() {
      context.read<ShellViewModel>().setInsightsView(InsightsView.budgets);
      context.go('/insights');
    }

    if (usage.isEmpty) {
      if (!hasSpending) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          onTap: open,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Icon(Icons.savings_outlined, color: context.colors.primary, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(l.homeBudgetSet, style: const TextStyle(fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right_rounded, color: fin.muted),
          ]),
        ),
      );
    }
    final limit = usage.fold(0, (s, u) => s + u.budget.limit);
    final spent = usage.fold(0, (s, u) => s + u.spent);
    final now = DateTime.now();
    final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
    final daysLeft = (y == now.year && m == now.month) ? DateTime(y, m + 1, 0).day - now.day + 1 : 0;
    final over = spent > limit;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: open,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(l.homeBudget, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600))),
            Text('${f.short(spent)} / ${f.short(limit)}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
          const SizedBox(height: 8),
          MoneyBar(value: spent, max: limit),
          const SizedBox(height: 6),
          Text(
            over ? l.homeBudgetOver(f.short(spent - limit)) : l.homeBudgetLeft(f.short(limit - spent), daysLeft),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: over ? fin.expense : fin.muted),
          ),
        ]),
      ),
    );
  }
}

/// Groups · Recurring · Debts · Savings: one row of compact tiles, each with its key number.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt;
    Widget tile(List<List<dynamic>> icon, String label, String value, String route) => Expanded(
          child: AppCard(
            onTap: () => context.push(route),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Column(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: context.colors.primaryContainer, borderRadius: BorderRadius.circular(13)),
                child: HugeIcon(icon: icon, color: context.colors.primary, size: 22, strokeWidth: 1.8),
              ),
              const SizedBox(height: 6),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(fontSize: 11.5)),
            ]),
          ),
        );
    final net = p.owedToMe - p.iOwe;
    return Row(children: [
      tile(HugeIcons.strokeRoundedUserGroup, l.plansGroups, l.plansGroupsHint, Routes.groups),
      const SizedBox(width: 8),
      tile(HugeIcons.strokeRoundedRepeat, l.plansRecurring, p.recurring.isEmpty ? '–' : l.recCount(p.recurring.length), Routes.recurring),
      const SizedBox(width: 8),
      tile(HugeIcons.strokeRoundedAgreement01, l.plansDebts, p.openDebts.isEmpty ? '–' : '${net >= 0 ? '+' : '−'}${f.short(net.abs())}', Routes.debts),
      const SizedBox(width: 8),
      tile(HugeIcons.strokeRoundedPiggyBank, l.plansGoals, p.goals.isEmpty ? '–' : f.short(p.totalSaved), Routes.goals),
    ]);
  }
}
