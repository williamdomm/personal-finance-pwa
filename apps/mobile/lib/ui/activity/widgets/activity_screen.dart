import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/ledger.dart';
import '../../../domain/models/records.dart';
import '../../../utils/dates.dart';
import '../../add_transaction/view_models/transactions_view_model.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shell/view_models/shell_view_model.dart';
import '../../shell/widgets/page_header.dart';

/// Activity: list with filters and search, or month calendar (FR-050–FR-052).
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String _wallet = '';
  EntryType? _type;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final l = context.l;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        PageHeader(title: l.titleActivity),
        const SizedBox(height: 8),
        Segmented<ActivityView>(
          items: [(ActivityView.list, l.actList), (ActivityView.calendar, l.actCalendar)],
          value: vm.activityView,
          onChanged: vm.setActivityView,
        ),
        const SizedBox(height: 12),
        if (vm.activityView == ActivityView.list) ..._list(context, vm) else ..._calendar(context, vm),
      ],
    );
  }

  List<Widget> _list(BuildContext context, ShellViewModel vm) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final ledger = vm.ledger;
    final q = fold(_query.trim()).toLowerCase();
    final list = ledger.monthTx(vm.month).where((t) {
      if (_wallet.isNotEmpty && t.walletId != _wallet && t.toWalletId != _wallet) return false;
      if (_type != null && t.type != _type) return false;
      if (q.isEmpty) return true;
      final hay = [
        t.note,
        l.categoryName(ledger.category(t.categoryId)),
        l.walletName(ledger.wallet(t.walletId)),
        if (t.toWalletId.isNotEmpty) l.walletName(ledger.wallet(t.toWalletId)),
      ].join(' ');
      return fold(hay).toLowerCase().contains(q);
    }).toList();
    final sums = Totals.of(list);
    final groups = <String, List<Transaction>>{};
    for (final t in list) {
      (groups[t.date] ??= []).add(t);
    }
    return [
      AppCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: l.actSearch.replaceFirst('🔍 ', ''),
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          // One-tap filters: type, then wallet (tap the selected wallet again to clear it).
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (v, label) in <(EntryType?, String)>[
                (null, l.actAllTypes),
                (EntryType.expense, l.expenses),
                (EntryType.income, l.income),
                (EntryType.transfer, l.transfer),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _type == v,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _type = v),
                  ),
                ),
              Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 6), color: fin.line),
              for (final w in ledger.wallets)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${w.icon} ${l.walletName(w)}'),
                    selected: _wallet == w.id,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _wallet = _wallet == w.id ? '' : w.id),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Text.rich(TextSpan(style: context.text.bodySmall, children: [
            TextSpan(text: '${l.actCount(list.length)} · '),
            TextSpan(text: '+${f.money(sums.income)}', style: TextStyle(color: fin.income, fontWeight: FontWeight.w700)),
            const TextSpan(text: ' · '),
            TextSpan(text: '−${f.money(sums.expense)}', style: TextStyle(color: fin.expense, fontWeight: FontWeight.w700)),
          ])),
        ]),
      ),
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: AppCard(child: EmptyState('🗓️', l.actEmptyMonth))),
      for (final e in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
          child: Row(children: [
            Expanded(child: Text(f.dayLong(e.key, todayLabel: l.today), style: TextStyle(fontWeight: FontWeight.w700, color: fin.muted))),
            ..._dayTotals(context, Totals.of(e.value)),
          ]),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(children: [
            for (final t in e.value) TxTile(tx: t, ledger: ledger, showDate: false, onTap: () => openTxForm(context, tx: t), onDelete: () => deleteWithUndo(context.l, context.read<TransactionsViewModel>(), t)),
          ]),
        ),
      ],
    ];
  }

  List<Widget> _dayTotals(BuildContext context, Totals s) {
    final f = context.fmt, fin = context.fin;
    return [
      if (s.income > 0) Text('+${f.money(s.income)} ', style: TextStyle(color: fin.income, fontWeight: FontWeight.w700, fontSize: 13)),
      if (s.expense > 0) Text('−${f.money(s.expense)}', style: TextStyle(color: fin.expense, fontWeight: FontWeight.w700, fontSize: 13)),
    ];
  }

  List<Widget> _calendar(BuildContext context, ShellViewModel vm) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final ledger = vm.ledger;
    final month = vm.month;
    final list = ledger.monthTx(month);
    final byDay = <String, (int inc, int exp, int tr)>{};
    for (final t in list) {
      final o = byDay[t.date] ?? (0, 0, 0);
      byDay[t.date] = switch (t.type) {
        EntryType.income => (o.$1 + t.amount, o.$2, o.$3),
        EntryType.expense => (o.$1, o.$2 + t.amount, o.$3),
        EntryType.transfer => (o.$1, o.$2, o.$3 + 1),
      };
    }
    final sums = Totals.of(list);
    final days = daysInMonth(month);
    final lead = firstWeekdayIndex(month);
    final passed = thisMonth() == month ? int.parse(todayIso().substring(8)) : days;
    final spendDays = byDay.values.where((o) => o.$2 > 0).length;
    final avg = passed > 0 ? (sums.expense / passed / 1000).round() * 1000 : 0;
    final sel = vm.selectedDay;
    final dayList = list.where((t) => t.date == sel).toList();
    final ds = Totals.of(dayList);
    final today = todayIso();

    Widget stat(String label, int v, Color c) => Expanded(
          child: Column(children: [
            Text(label, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
            Text(f.short(v), style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 18)),
          ]),
        );

    return [
      AppCard(
        child: Column(children: [
          Row(children: [
            stat(l.income, sums.income, fin.income),
            stat(l.expenses, sums.expense, fin.expense),
            stat(l.net, sums.net, sums.net < 0 ? fin.expense : fin.income),
          ]),
          const SizedBox(height: 8),
          Text(l.calAvg(f.short(avg), spendDays), style: context.text.bodySmall, textAlign: TextAlign.center),
        ]),
      ),
      const SizedBox(height: 12),
      AppCard(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: .62,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          children: [
            for (final (i, w) in f.calendarWeekdays.indexed)
              Center(child: Text(w, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: i == 6 ? fin.expense : fin.muted))),
            for (var i = 0; i < lead; i++) const SizedBox(),
            for (var d = 1; d <= days; d++)
              Builder(builder: (_) {
                final iso = '$month-${d.toString().padLeft(2, '0')}';
                final o = byDay[iso];
                final selected = iso == sel;
                final sunday = (lead + d - 1) % 7 == 6;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => vm.selectDay(iso),
                  child: Container(
                    decoration: BoxDecoration(
                      color: iso == today ? context.colors.primaryContainer : (o != null ? fin.card2 : null),
                      borderRadius: BorderRadius.circular(12),
                      border: selected ? Border.all(color: context.colors.primary, width: 2) : null,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      Text('$d', style: TextStyle(fontWeight: FontWeight.w700, color: sunday ? fin.expense : null)),
                      if (o != null && o.$1 > 0)
                        FittedBox(child: Text('+${f.compact(o.$1)}', style: TextStyle(fontSize: 10, color: fin.income, fontWeight: FontWeight.w700))),
                      if (o != null && o.$2 > 0)
                        FittedBox(child: Text('−${f.compact(o.$2)}', style: TextStyle(fontSize: 10, color: fin.expense, fontWeight: FontWeight.w700))),
                      if (o != null && o.$3 > 0 && o.$1 == 0 && o.$2 == 0) const Text('🔁', style: TextStyle(fontSize: 10)),
                    ]),
                  ),
                );
              }),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${f.dayLong(sel, todayLabel: l.today)}/${sel.substring(0, 4)}', style: context.text.titleMedium)),
            FilledButton.tonalIcon(
              onPressed: () => openAddSheet(context, date: sel),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(l.add),
            ),
          ]),
          if (dayList.isEmpty)
            EmptyState('🌤️', l.calEmptyDay)
          else ...[
            const SizedBox(height: 4),
            Text.rich(TextSpan(style: context.text.bodySmall, children: [
              TextSpan(text: '${l.actCount(dayList.length)} · '),
              TextSpan(text: '${l.calIn} ${f.money(ds.income)}', style: TextStyle(color: fin.income)),
              const TextSpan(text: ' · '),
              TextSpan(text: '${l.calOut} ${f.money(ds.expense)}', style: TextStyle(color: fin.expense)),
            ])),
            for (final t in dayList) TxTile(tx: t, ledger: ledger, showDate: false, onTap: () => openTxForm(context, tx: t), onDelete: () => deleteWithUndo(context.l, context.read<TransactionsViewModel>(), t)),
          ],
        ]),
      ),
    ];
  }
}
