import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/plans.dart';
import '../../../utils/dates.dart';
import '../../../utils/format.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/plans_view_model.dart';
import 'goal_plant.dart';

/* ============================== Shared bits ============================== */

class _PlanScaffold extends StatelessWidget {
  const _PlanScaffold({required this.title, required this.addLabel, required this.onAdd, required this.children});
  final String title;
  final String addLabel;
  final VoidCallback onAdd;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
          label: Text(addLabel),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 110), children: children),
      );
}

class _AmountField extends StatelessWidget {
  const _AmountField(this.controller, {this.autofocus = false});
  final TextEditingController controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        inputFormatters: [MoneyInputFormatter(context.fmt)],
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
        decoration: const InputDecoration(hintText: '0'),
      );
}

String _addDays(String iso, int days) => isoDay(parseDay(iso).add(Duration(days: days)));
String _addMonths(String iso, int months) {
  final d = parseDay(iso);
  final last = DateTime(d.year, d.month + months + 1, 0).day;
  return isoDay(DateTime(d.year, d.month + months, d.day > last ? last : d.day));
}

/// Date as chips: the given presets (value → label) plus "Other day…" with the picker.
class _DateChips extends StatelessWidget {
  const _DateChips({required this.value, required this.presets, required this.onChanged, this.allowEmpty = false});
  final String value;
  final List<(String, String)> presets;
  final ValueChanged<String> onChanged;
  final bool allowEmpty;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt;
    final known = presets.any((p) => p.$1 == value);
    return ChipChoices<String>(
      items: [
        ...presets,
        ('…', known || (value.isEmpty && allowEmpty) ? '${l.txPickDate}…' : '${f.date(value)}/${value.substring(0, 4)}'),
      ],
      value: known ? value : (value.isEmpty && allowEmpty ? '' : '…'),
      onChanged: (v) async {
        if (v != '…') return onChanged(v);
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: value.isEmpty ? now : parseDay(value),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) onChanged(isoDay(d));
      },
    );
  }
}

/* ============================== Recurring ============================== */

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final list = vm.recurring;
    String freqLabel(Freq q) => switch (q) { Freq.weekly => l.recWeekly, Freq.monthly => l.recMonthly, Freq.yearly => l.recYearly };
    return _PlanScaffold(
      title: l.recTitle,
      addLabel: l.recAdd,
      onAdd: () => openRecurringForm(context),
      children: [
        if (list.isEmpty)
          AppCard(child: EmptyState('🔁', l.recEmpty))
        else ...[
          if (vm.monthlyRecurringExpense > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(l.recPerMonth(f.short(vm.monthlyRecurringExpense)), style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
            ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final r in list)
                InkWell(
                  onTap: () => openRecurringForm(context, r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      IconTile(vm.ledger.category(r.categoryId)?.icon ?? '🔁', color: hexColor(vm.ledger.category(r.categoryId)?.color ?? '')),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.note.isNotEmpty ? r.note : l.categoryName(vm.ledger.category(r.categoryId)),
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                          Text('${freqLabel(r.freq)} · ${l.recNext(f.date(r.next(vm.today)))}${r.auto ? ' · ${l.recAuto}' : ''}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                        ]),
                      ),
                      Text('${r.type == EntryType.income ? '+' : '−'}${f.money(r.amount)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: r.type == EntryType.income ? fin.income : context.colors.onSurface,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
      ],
    );
  }
}

Future<void> openRecurringForm(BuildContext context, [Recurring? r]) =>
    showAppSheet<void>(context, (_) => _RecurringForm(existing: r));

class _RecurringForm extends StatefulWidget {
  const _RecurringForm({this.existing});
  final Recurring? existing;

  @override
  State<_RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<_RecurringForm> {
  late EntryType _type = widget.existing?.type ?? EntryType.expense;
  late String _cat = widget.existing?.categoryId ?? '';
  late String _wallet = widget.existing?.walletId ?? context.read<PlansViewModel>().defaultWallet;
  late Freq _freq = widget.existing?.freq ?? Freq.monthly;
  late String _start = widget.existing?.startDate ?? todayIso();
  late bool _auto = widget.existing?.auto ?? false;
  final _amount = TextEditingController();
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final a = widget.existing?.amount ?? 0;
      if (a > 0) _amount.text = context.fmt.digits(a);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<PlansViewModel>();
    final l = context.l;
    final amount = parseMoney(_amount.text);
    if (amount <= 0) return showToast(l.plansNeedAmount, error: true);
    final base = widget.existing;
    final r = Recurring(
      id: base?.id ?? '',
      type: _type,
      amount: amount,
      categoryId: _cat,
      walletId: _wallet,
      note: _note.text.trim(),
      freq: _freq,
      startDate: _start,
      // A changed schedule starts over from the new first date.
      lastDate: base != null && base.startDate == _start && base.freq == _freq ? base.lastDate : '',
      auto: _auto,
      updatedAt: 0,
    );
    Navigator.of(context).pop();
    await vm.saveRecurring(r);
    showToast(l.recSaved);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l;
    final cats = vm.ledger.categoriesOf(_type);
    if (!cats.any((c) => c.id == _cat)) _cat = cats.firstOrNull?.id ?? '';
    final today = todayIso();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(widget.existing == null ? l.recAdd : l.recEdit),
      Segmented<EntryType>(
        items: [(EntryType.expense, l.expense), (EntryType.income, l.income)],
        value: _type,
        onChanged: (t) => setState(() => _type = t),
      ),
      FieldLabel(l.txAmount(Fmt.currency)),
      _AmountField(_amount, autofocus: widget.existing == null),
      FieldLabel(l.txCategory),
      CategoryGrid(categories: cats, selected: _cat, onTap: (c) => setState(() => _cat = c.id)),
      FieldLabel(l.recFreq),
      ChipChoices<Freq>(
        items: [(Freq.weekly, l.recWeekly), (Freq.monthly, l.recMonthly), (Freq.yearly, l.recYearly)],
        value: _freq,
        onChanged: (v) => setState(() => _freq = v),
      ),
      FieldLabel(l.recStart),
      _DateChips(value: _start, presets: [(today, l.today)], onChanged: (v) => setState(() => _start = v)),
      FieldLabel(l.txWallet),
      ChipChoices<String>(
        items: [for (final w in vm.ledger.wallets) (w.id, '${w.icon} ${l.walletName(w)}')],
        value: _wallet,
        onChanged: (v) => setState(() => _wallet = v),
      ),
      FieldLabel(l.txNote),
      TextField(controller: _note, maxLength: 200, decoration: InputDecoration(hintText: l.txOptional, counterText: '')),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _auto,
        onChanged: (v) => setState(() => _auto = v),
        title: Text(l.recAuto, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(l.recAutoHint),
      ),
      FormActions(
        onSave: _save,
        onDelete: widget.existing == null
            ? null
            : () async {
                final old = widget.existing!;
                Navigator.of(context).pop();
                await vm.delete(old.id);
                showToast(l.recDeleted, actionLabel: l.undo, onAction: () => vm.restore(old));
              },
      ),
    ]);
  }
}

/* ============================== Debts ============================== */

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  bool _settled = false;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final list = _settled ? vm.settledDebts : vm.openDebts;
    Widget total(String label, int v, Color c) => Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(f.money(v),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
        );
    return _PlanScaffold(
      title: l.debtTitle,
      addLabel: l.debtAdd,
      onAdd: () => openDebtForm(context),
      children: [
        Row(children: [
          total(l.debtOwedToMe, vm.owedToMe, fin.income),
          const SizedBox(width: 12),
          total(l.debtIOwe, vm.iOwe, fin.expense),
        ]),
        const SizedBox(height: 12),
        Segmented<bool>(items: [(false, l.debtOpen), (true, l.debtSettled)], value: _settled, onChanged: (v) => setState(() => _settled = v)),
        const SizedBox(height: 12),
        if (list.isEmpty)
          AppCard(child: EmptyState('🤝', l.debtEmpty))
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [for (final d in list) _DebtRow(d)]),
          ),
      ],
    );
  }
}

class _DebtRow extends StatelessWidget {
  const _DebtRow(this.d);
  final Debt d;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final lent = d.kind == DebtKind.lent;
    final overdue = d.overdue(vm.today);
    final sub = [
      lent ? l.debtLent : l.debtBorrowed,
      f.date(d.date),
      if (overdue) l.debtOverdue else if (d.dueDate.isNotEmpty && !d.settled) '${l.debtDue} ${f.date(d.dueDate)}',
      if (d.note.isNotEmpty) d.note,
    ].join(' · ');
    return InkWell(
      onTap: () => openDebtDetail(context, d),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: (lent ? fin.income : fin.expense).withValues(alpha: .14),
              child: Text(d.person.characters.first.toUpperCase(),
                  style: TextStyle(fontWeight: FontWeight.w800, color: lent ? fin.income : fin.expense)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.person, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(color: overdue ? fin.expense : null)),
              ]),
            ),
            Text(f.money(d.settled ? d.amount : d.left),
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: d.settled ? fin.muted : (lent ? fin.income : fin.expense),
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
          if (!d.settled && d.paid > 0) ...[
            const SizedBox(height: 8),
            MoneyBar(value: d.paid, max: d.amount, color: lent ? fin.income : fin.expense),
          ],
        ]),
      ),
    );
  }
}

Future<void> openDebtDetail(BuildContext context, Debt d) => showAppSheet<void>(context, (_) => _DebtDetail(id: d.id));

class _DebtDetail extends StatefulWidget {
  const _DebtDetail({required this.id});
  final String id;

  @override
  State<_DebtDetail> createState() => _DebtDetailState();
}

class _DebtDetailState extends State<_DebtDetail> {
  final _pay = TextEditingController();

  @override
  void dispose() {
    _pay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final d = vm.ledger.plan(widget.id);
    if (d is! Debt || d.deleted) return const SizedBox.shrink();
    final lent = d.kind == DebtKind.lent;
    Future<void> pay(int amount) async {
      if (amount <= 0) return showToast(l.plansNeedAmount, error: true);
      final before = d;
      HapticFeedback.lightImpact();
      await vm.addPayment(d, amount > d.left ? d.left : amount);
      _pay.clear();
      showToast(l.debtPaymentSaved, actionLabel: l.undo, onAction: () => vm.restore(before));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: SheetTitle(lent ? l.debtLentTo(d.person) : l.debtBorrowedFrom(d.person))),
        IconButton(
          tooltip: l.edit,
          onPressed: () {
            Navigator.of(context).pop();
            openDebtForm(context, d);
          },
          icon: const Icon(Icons.edit_outlined),
        ),
      ]),
      Text(d.settled ? l.debtSettled : l.debtLeft(f.money(d.left)),
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: d.settled ? fin.income : (lent ? fin.income : fin.expense))),
      const SizedBox(height: 4),
      Text(l.debtPaidOf(f.money(d.paid), f.money(d.amount)), style: context.text.bodySmall),
      const SizedBox(height: 10),
      MoneyBar(value: d.paid, max: d.amount, color: lent ? fin.income : fin.expense),
      if (!d.settled) ...[
        FieldLabel(l.debtRecord),
        Row(children: [
          Expanded(child: _AmountField(_pay)),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => pay(parseMoney(_pay.text)), child: Text(l.save)),
        ]),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: () => pay(d.left), child: Text(l.debtPaidAll))),
      ],
      if (d.payments.isNotEmpty) ...[
        FieldLabel(l.debtPayments),
        for (final p in d.payments.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text(f.date(p.date), style: context.text.bodySmall)),
              Text(f.money(p.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
      ],
    ]);
  }
}

Future<void> openDebtForm(BuildContext context, [Debt? d]) => showAppSheet<void>(context, (_) => _DebtForm(existing: d));

class _DebtForm extends StatefulWidget {
  const _DebtForm({this.existing});
  final Debt? existing;

  @override
  State<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends State<_DebtForm> {
  late DebtKind _kind = widget.existing?.kind ?? DebtKind.lent;
  late final _person = TextEditingController(text: widget.existing?.person ?? '');
  final _amount = TextEditingController();
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late String _date = widget.existing?.date ?? todayIso();
  late String _due = widget.existing?.dueDate ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final a = widget.existing?.amount ?? 0;
      if (a > 0) _amount.text = context.fmt.digits(a);
    });
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<PlansViewModel>();
    final l = context.l;
    final person = _person.text.trim();
    final amount = parseMoney(_amount.text);
    if (person.isEmpty) return showToast(l.debtNeedPerson, error: true);
    if (amount <= 0) return showToast(l.plansNeedAmount, error: true);
    final base = widget.existing;
    final d = (base ?? Debt(id: '', person: '', kind: _kind, amount: 0, date: _date, updatedAt: 0))
        .copyWith(person: person, kind: _kind, amount: amount, date: _date, dueDate: _due, note: _note.text.trim());
    Navigator.of(context).pop();
    await vm.saveDebt(d);
    showToast(l.debtSaved);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<PlansViewModel>();
    final l = context.l;
    final today = todayIso(), yesterday = _addDays(today, -1);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(widget.existing == null ? l.debtAdd : l.debtEdit),
      Segmented<DebtKind>(
        items: [(DebtKind.lent, l.debtLent), (DebtKind.borrowed, l.debtBorrowed)],
        value: _kind,
        onChanged: (k) => setState(() => _kind = k),
      ),
      FieldLabel(l.debtPerson),
      TextField(
        controller: _person,
        autofocus: widget.existing == null,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: l.debtPersonPh),
      ),
      if (vm.people.isNotEmpty && widget.existing == null) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in vm.people) ActionChip(label: Text(p), onPressed: () => setState(() => _person.text = p)),
        ]),
      ],
      FieldLabel(l.txAmount(Fmt.currency)),
      _AmountField(_amount),
      FieldLabel(l.txDate),
      _DateChips(value: _date, presets: [(today, l.today), (yesterday, l.yesterday)], onChanged: (v) => setState(() => _date = v)),
      FieldLabel(l.debtDue),
      _DateChips(
        value: _due,
        allowEmpty: true,
        presets: [('', l.debtNoDue), (_addDays(_date, 7), l.debtIn1w), (_addMonths(_date, 1), l.debtIn1m)],
        onChanged: (v) => setState(() => _due = v),
      ),
      FieldLabel(l.txNote),
      TextField(controller: _note, maxLength: 200, decoration: InputDecoration(hintText: l.txOptional, counterText: '')),
      FormActions(
        onSave: _save,
        onDelete: widget.existing == null
            ? null
            : () async {
                final old = widget.existing!;
                Navigator.of(context).pop();
                await vm.delete(old.id);
                showToast(l.debtDeleted, actionLabel: l.undo, onAction: () => vm.restore(old));
              },
      ),
    ]);
  }
}

/* ============================== Goals ============================== */

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    return _PlanScaffold(
      title: l.goalTitle,
      addLabel: l.goalAdd,
      onAdd: () => openGoalForm(context),
      children: [
        if (vm.goals.isEmpty)
          AppCard(child: EmptyState('🌱', l.goalEmpty))
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(l.goalTotal(f.money(vm.totalSaved)), style: TextStyle(color: fin.muted, fontWeight: FontWeight.w600)),
          ),
          for (final g in vm.goals)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                onTap: () => openGoalDetail(context, g),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    GoalPlant(species: plantOf(g.id), progress: g.target == 0 ? 0 : g.saved / g.target, size: 64),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${g.icon} ${g.name}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text(l.goalSavedOf(f.short(g.saved), f.short(g.target)), style: context.text.bodySmall),
                      ]),
                    ),
                    Text('${g.target == 0 ? 0 : (g.saved * 100 / g.target).clamp(0, 999).round()}%',
                        style: TextStyle(fontWeight: FontWeight.w800, color: g.reached ? fin.income : context.colors.primary)),
                  ]),
                  const SizedBox(height: 10),
                  MoneyBar(value: g.saved, max: g.target, color: g.reached ? fin.income : context.colors.primary),
                  if (g.reached || g.deadline.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      g.reached ? '🎉 ${l.goalReached}' : l.goalPerMonth(f.short(g.perMonth(vm.today)), f.month(g.deadline.substring(0, 7))),
                      style: context.text.bodySmall,
                    ),
                  ],
                ]),
              ),
            ),
        ],
      ],
    );
  }
}

Future<void> openGoalDetail(BuildContext context, Goal g) => showAppSheet<void>(context, (_) => _GoalDetail(id: g.id));

class _GoalDetail extends StatefulWidget {
  const _GoalDetail({required this.id});
  final String id;

  @override
  State<_GoalDetail> createState() => _GoalDetailState();
}

class _GoalDetailState extends State<_GoalDetail> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlansViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final g = vm.ledger.plan(widget.id);
    if (g is! Goal || g.deleted) return const SizedBox.shrink();
    Future<void> add(int amount) async {
      if (amount == 0) return showToast(l.plansNeedAmount, error: true);
      final before = g;
      HapticFeedback.lightImpact();
      await vm.deposit(g, amount);
      _amount.clear();
      showToast(amount > 0 ? l.goalAdded(f.short(amount), g.name) : l.goalWithdraw,
          actionLabel: l.undo, onAction: () => vm.restore(before));
    }

    final species = plantOf(g.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The goal's plant, larger as the goal fills up (FR-112).
      Center(child: GoalPlant(species: species, progress: g.target == 0 ? 0 : g.saved / g.target, size: 190)),
      Center(child: Text(l.goalGrows(plantName(l, species)), style: context.text.bodySmall)),
      const SizedBox(height: 12),
      Row(children: [
        Text(g.icon, style: const TextStyle(fontSize: 28)),
        const SizedBox(width: 10),
        Expanded(child: SheetTitle(g.name)),
        IconButton(
          tooltip: l.edit,
          onPressed: () {
            Navigator.of(context).pop();
            openGoalForm(context, g);
          },
          icon: const Icon(Icons.edit_outlined),
        ),
      ]),
      Text(l.goalSavedOf(f.money(g.saved), f.money(g.target)),
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: g.reached ? fin.income : null)),
      const SizedBox(height: 10),
      MoneyBar(value: g.saved, max: g.target, color: g.reached ? fin.income : context.colors.primary),
      if (!g.reached && g.deadline.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(l.goalPerMonth(f.short(g.perMonth(vm.today)), f.month(g.deadline.substring(0, 7))), style: context.text.bodySmall),
      ],
      FieldLabel(l.goalDeposit),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in const [100000, 500000, 1000000, 2000000])
          ActionChip(label: Text('+${v >= 1000000 ? '${v ~/ 1000000}${Localizations.localeOf(context).languageCode == 'vi' ? 'tr' : 'M'}' : '${v ~/ 1000}k'}'), onPressed: () => add(v)),
      ]),
      const SizedBox(height: 10),
      _AmountField(_amount),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => add(-parseMoney(_amount.text)), child: Text(l.goalWithdraw))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton(onPressed: () => add(parseMoney(_amount.text)), child: Text(l.goalDeposit))),
      ]),
      if (g.deposits.isNotEmpty) ...[
        FieldLabel(l.goalDeposits),
        for (final d in g.deposits.reversed.take(30))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text(f.date(d.date), style: context.text.bodySmall)),
              Text('${d.amount > 0 ? '+' : '−'}${f.money(d.amount.abs())}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: d.amount > 0 ? fin.income : fin.expense)),
            ]),
          ),
      ],
    ]);
  }
}

Future<void> openGoalForm(BuildContext context, [Goal? g]) => showAppSheet<void>(context, (_) => _GoalForm(existing: g));

class _GoalForm extends StatefulWidget {
  const _GoalForm({this.existing});
  final Goal? existing;

  @override
  State<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<_GoalForm> {
  static const _icons = ['🎯', '🏍️', '🚗', '🏠', '✈️', '📱', '💻', '💍', '🎓', '👶', '🏥', '🎁'];
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  final _target = TextEditingController();
  late String _icon = widget.existing?.icon ?? '🎯';
  late String _deadline = widget.existing?.deadline ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final a = widget.existing?.target ?? 0;
      if (a > 0) _target.text = context.fmt.digits(a);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<PlansViewModel>();
    final l = context.l;
    final name = _name.text.trim(), target = parseMoney(_target.text);
    if (name.isEmpty) return showToast(l.goalNeedName, error: true);
    if (target <= 0) return showToast(l.goalNeedTarget, error: true);
    final g = (widget.existing ?? Goal(id: '', name: '', target: 0, updatedAt: 0))
        .copyWith(name: name, icon: _icon, target: target, deadline: _deadline);
    Navigator.of(context).pop();
    await vm.saveGoal(g);
    showToast(l.goalSaved);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<PlansViewModel>();
    final l = context.l;
    final today = todayIso();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(widget.existing == null ? l.goalAdd : l.goalEdit),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in _icons)
          ChoiceChip(
            label: Text(e, style: const TextStyle(fontSize: 20)),
            selected: _icon == e,
            showCheckmark: false,
            onSelected: (_) => setState(() => _icon = e),
          ),
      ]),
      FieldLabel(l.goalName),
      TextField(controller: _name, autofocus: widget.existing == null, decoration: InputDecoration(hintText: l.goalNamePh)),
      FieldLabel(l.goalTarget),
      _AmountField(_target),
      FieldLabel(l.goalDeadline),
      _DateChips(
        value: _deadline,
        allowEmpty: true,
        presets: [('', l.goalNoDeadline), (_addMonths(today, 6), l.goalIn6m), (_addMonths(today, 12), l.goalIn1y)],
        onChanged: (v) => setState(() => _deadline = v),
      ),
      FormActions(
        onSave: _save,
        onDelete: widget.existing == null
            ? null
            : () async {
                final old = widget.existing!;
                Navigator.of(context).pop();
                await vm.delete(old.id);
                showToast(l.goalDeleted, actionLabel: l.undo, onAction: () => vm.restore(old));
              },
      ),
    ]);
  }
}

String plantName(AppLocalizations l, PlantSpecies s) => switch (s) {
      PlantSpecies.sunflower => l.plantSunflower,
      PlantSpecies.tulip => l.plantTulip,
      PlantSpecies.rose => l.plantRose,
      PlantSpecies.daisy => l.plantDaisy,
      PlantSpecies.lavender => l.plantLavender,
      PlantSpecies.lotus => l.plantLotus,
      PlantSpecies.cherry => l.plantCherry,
      PlantSpecies.apple => l.plantApple,
      PlantSpecies.bonsai => l.plantBonsai,
      PlantSpecies.cactus => l.plantCactus,
    };
