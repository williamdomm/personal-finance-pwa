import 'package:fl_chart/fl_chart.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/ledger.dart';
import '../../../utils/dates.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../settings/widgets/forms.dart';
import '../../shell/view_models/shell_view_model.dart';
import '../../shell/widgets/page_header.dart';

/// Insights: reports and budgets (FR-060, FR-061).
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final l = context.l;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        PageHeader(title: l.titleInsights),
        const SizedBox(height: 8),
        Segmented<InsightsView>(
          items: [(InsightsView.reports, l.insReports), (InsightsView.budgets, l.insBudgets)],
          icons: const [HugeIcons.strokeRoundedPieChart01, HugeIcons.strokeRoundedTarget02],
          value: vm.insightsView,
          onChanged: vm.setInsightsView,
        ),
        const SizedBox(height: 12),
        if (vm.insightsView == InsightsView.reports) ..._reports(context, vm) else ..._budgets(context, vm),
      ],
    );
  }

  List<Widget> _reports(BuildContext context, ShellViewModel vm) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final ledger = vm.ledger;
    final isExp = vm.reportType == EntryType.expense;
    final rows = ledger.byCategory(vm.month, vm.reportType);
    final total = rows.fold(0, (s, r) => s + r.$2);
    final months = [for (var i = -5; i <= 0; i++) shiftMonth(vm.month, i)];
    final sums = [for (final m in months) Totals.of(ledger.monthTx(m))];
    final maxY = sums.fold(0, (m, s) => [m, s.income, s.expense].reduce((a, b) => a > b ? a : b));

    return [
      AppCard(
        child: Column(children: [
          Segmented<EntryType>(
            items: [(EntryType.expense, l.expenses), (EntryType.income, l.income)],
            icons: const [HugeIcons.strokeRoundedArrowUpRight01, HugeIcons.strokeRoundedArrowDownLeft01],
            value: vm.reportType,
            onChanged: vm.setReportType,
          ),
          const SizedBox(height: 16),
          Text(isExp ? l.repTotalExp : l.repTotalInc, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
          Text(f.money(total), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: isExp ? context.colors.onSurface : fin.income, fontFeatures: const [FontFeature.tabularFigures()])),
          if (rows.isEmpty)
            EmptyState('📊', l.repNoData)
          else ...[
            SizedBox(
              height: 220,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 62,
                  sections: [
                    for (final (id, a) in rows)
                      PieChartSectionData(value: a.toDouble(), color: hexColor(ledger.category(id)?.color ?? ''), radius: 38, showTitle: false),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final (id, a) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: hexColor(ledger.category(id)?.color ?? ''), shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Text('${ledger.category(id)?.icon ?? '❔'} '),
                  Expanded(child: Text(l.categoryName(ledger.category(id)), style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text(f.money(a), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 52,
                    child: Text('${(a / total * 100).toStringAsFixed(0)}%', maxLines: 1, textAlign: TextAlign.right, style: context.text.bodySmall),
                  ),
                ]),
              ),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.repSixMonths, style: context.text.titleMedium),
          const SizedBox(height: 8),
          Row(children: [
            _legend(fin.income, l.income),
            const SizedBox(width: 16),
            _legend(fin.expense, l.expenses),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                maxY: maxY == 0 ? 1 : maxY * 1.15,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(color: fin.line, strokeWidth: 1),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (g, _, rod, _) => BarTooltipItem(f.money(rod.toY.round()), const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (v, meta) =>
                          v == meta.max ? const SizedBox() : Text(f.compact(v.round()), style: TextStyle(fontSize: 10, color: fin.muted)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(f.monthShort(int.parse(months[v.toInt()].substring(5))),
                            style: TextStyle(fontSize: 11, color: fin.muted, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (final (i, s) in sums.indexed)
                    BarChartGroupData(x: i, barsSpace: 4, barRods: [
                      BarChartRodData(toY: s.income.toDouble(), color: fin.income, width: 12, borderRadius: BorderRadius.circular(6)),
                      BarChartRodData(toY: s.expense.toDouble(), color: fin.expense, width: 12, borderRadius: BorderRadius.circular(6)),
                    ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final (i, m) in months.indexed.toList().reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text(f.month(m), style: const TextStyle(fontWeight: FontWeight.w600))),
                FlowAmount(MoneyFlow.income, f.short(sums[i].income), bold: false),
                const SizedBox(width: 10),
                FlowAmount(MoneyFlow.expense, f.short(sums[i].expense), bold: false),
                const SizedBox(width: 10),
                FlowAmount(MoneyFlow.net, f.short(sums[i].net.abs()), value: sums[i].net),
              ]),
            ),
        ]),
      ),
    ];
  }

  Widget _legend(Color c, String label) => Row(children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      ]);

  List<Widget> _budgets(BuildContext context, ShellViewModel vm) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final ledger = vm.ledger;
    final items = ledger.budgetUsage(vm.month);
    final limit = items.fold(0, (s, u) => s + u.budget.limit);
    final spent = items.fold(0, (s, u) => s + u.spent);
    return [
      if (items.isNotEmpty) ...[
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.budSpentOf, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
            Text.rich(TextSpan(children: [
              TextSpan(text: f.short(spent), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              TextSpan(text: ' / ${f.short(limit)}', style: TextStyle(fontSize: 16, color: fin.muted, fontWeight: FontWeight.w600)),
            ])),
            const SizedBox(height: 10),
            MoneyBar(value: spent, max: limit),
            const SizedBox(height: 8),
            Text(limit - spent >= 0 ? l.budLeft(f.money(limit - spent)) : l.budOver(f.money(spent - limit)),
                style: TextStyle(color: limit - spent >= 0 ? fin.muted : fin.expense, fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (items.isEmpty) EmptyState('🎯', l.budEmpty),
          for (final u in items)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => openBudgetForm(context, u.budget),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  IconTile(ledger.category(u.budget.categoryId)?.icon ?? '❔', color: hexColor(ledger.category(u.budget.categoryId)?.color ?? '')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Text(l.categoryName(ledger.category(u.budget.categoryId)), style: const TextStyle(fontWeight: FontWeight.w700))),
                        Text('${u.percent.toStringAsFixed(0)}%', style: context.text.bodySmall),
                      ]),
                      const SizedBox(height: 6),
                      MoneyBar(value: u.spent, max: u.budget.limit),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(child: Text('${f.short(u.spent)} / ${f.short(u.budget.limit)}', style: context.text.bodySmall)),
                        Text(
                          u.spent <= u.budget.limit ? l.budLeft(f.short(u.budget.limit - u.spent)) : l.budOverShort(f.short(u.spent - u.budget.limit)),
                          style: context.text.bodySmall?.copyWith(color: u.spent > u.budget.limit ? fin.expense : null),
                        ),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => openBudgetForm(context, null), child: Text(l.budAdd)),
        ]),
      ),
    ];
  }
}
