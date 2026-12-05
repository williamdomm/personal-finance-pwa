import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/ledger.dart';
import '../../../routing/routes.dart';
import '../../../utils/dates.dart';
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
    final h = DateTime.now().hour;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        PageHeader(
          title: h < 12 ? l.greetMorning : (h < 18 ? l.greetAfternoon : l.greetEvening),
          subtitle: '${f.weekdayLong(todayIso())}, ${f.date(todayIso())}',
        ),
        const SizedBox(height: 8),
        if (vm.inboxCount > 0) ...[
          AppCard(
            onTap: () => openInbox(context),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Text('📥', style: TextStyle(fontSize: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.homeInboxN(vm.inboxCount), style: const TextStyle(fontWeight: FontWeight.w800)),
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
        AppCard(
          onTap: () => context.push(Routes.groups),
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const IconTile('👥'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.grpTitle, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(l.grpHomeHint, style: context.text.bodySmall),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: fin.muted),
          ]),
        ),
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
                Text(a.level == BudgetLevel.over ? '⚠️' : '🔔'),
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
                  for (final t in recent) TxTile(tx: t, ledger: ledger, onTap: () => openTxForm(context, tx: t)),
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
        boxShadow: [BoxShadow(color: const Color(0xFF6D5DFC).withValues(alpha: .35), blurRadius: 30, offset: const Offset(0, 12))],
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
                          style: TextStyle(color: b < 0 ? const Color(0xFFFFC2CC) : Colors.white, fontWeight: FontWeight.w800)),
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
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: income ? fin.incomeSoft : fin.expenseSoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(income ? Icons.south_west_rounded : Icons.north_east_rounded, color: color, size: 20),
        ),
        const SizedBox(height: 12),
        Text(income ? l.income : l.expenses, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(f.short(value), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 4),
        Text(
          d == null ? l.homeNoLast : '${d > 0 ? '▲' : d < 0 ? '▼' : '='} ${l.homeVsLast(d.abs().toString())}',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: good == null ? fin.muted : (good ? fin.income : fin.expense)),
        ),
      ]),
    );
  }
}
