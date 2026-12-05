import 'package:material_ui/material_ui.dart';

import '../../../domain/models/group.dart';
import '../../../domain/use_cases/group_balances.dart';
import '../../../utils/format.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/group_detail_view_model.dart';
import 'groups_screen.dart';
import 'member_avatar.dart';

Future<void> openGroupExpenseForm(BuildContext context, GroupDetailViewModel vm) =>
    showAppSheet<void>(context, (_) => _ExpenseForm(vm: vm));

Future<void> openSettleForm(BuildContext context, GroupDetailViewModel vm, Transfer suggestion) =>
    showAppSheet<void>(context, (_) => _SettleForm(vm: vm, suggestion: suggestion));

Future<void> openGroupExpenseDetail(BuildContext context, GroupDetailViewModel vm, GroupExpense e) =>
    showAppSheet<void>(context, (_) => _ExpenseDetail(vm: vm, expense: e));

String _who(BuildContext context, Group g, String uid, String me) => uid == me ? context.l.grpYou : g.nameOf(uid);

/// Add a shared expense: who paid, who shares it and how (equal / shares / exact), with a live preview.
class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({required this.vm});
  final GroupDetailViewModel vm;

  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late String _payer = widget.vm.me;
  late final Set<String> _people = {for (final m in widget.vm.group!.members) m.uid};
  SplitMode _mode = SplitMode.equal;
  final Map<String, TextEditingController> _weights = {};
  bool _busy = false;

  Group get _g => widget.vm.group!;
  int get _total => parseMoney(_amount.text);
  List<String> get _participants => [for (final m in _g.members) if (_people.contains(m.uid)) m.uid];

  TextEditingController _weight(String uid) => _weights.putIfAbsent(uid, () => TextEditingController(text: _mode == SplitMode.shares ? '1' : ''));

  Map<String, int> get _weightValues => {
        for (final uid in _participants) uid: parseMoney(_weight(uid).text),
      };

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _setMode(SplitMode m) => setState(() {
        _mode = m;
        for (final c in _weights.values) {
          c.text = m == SplitMode.shares ? '1' : '';
        }
      });

  Future<void> _save() async {
    final l = context.l;
    if (_title.text.trim().isEmpty) return showToast(l.grpNeedTitle, error: true);
    if (_total <= 0) return showToast(l.grpNeedAmount, error: true);
    if (_participants.isEmpty) return showToast(l.grpNeedPeople, error: true);
    if (previewSplit(_total, _mode, _participants, _weightValues) == null) return showToast(l.grpBadSplit, error: true);
    setState(() => _busy = true);
    try {
      await widget.vm.addExpense(
        title: _title.text.trim(),
        amount: _total,
        paidBy: _payer,
        mode: _mode,
        participants: _participants,
        weights: _weightValues,
      );
      if (mounted) Navigator.of(context).pop();
      showToast(l.grpSaved);
    } catch (e) {
      showToast(groupErrorText(l, e), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final me = widget.vm.me;
    final preview = previewSplit(_total, _mode, _participants, _weightValues);
    final assigned = _weightValues.values.fold(0, (a, b) => a + b);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.grpAddExpense),
      FieldLabel(l.grpExpTitle),
      TextField(controller: _title, maxLength: 120, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: l.grpExpTitlePh, counterText: '')),
      FieldLabel(l.grpAmount),
      TextField(
        controller: _amount,
        keyboardType: TextInputType.number,
        inputFormatters: [MoneyInputFormatter(f)],
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        decoration: const InputDecoration(suffixText: Fmt.currency),
        onChanged: (_) => setState(() {}),
      ),
      FieldLabel(l.grpPayer),
      DropdownButtonFormField<String>(
        initialValue: _payer,
        items: [for (final m in _g.members) DropdownMenuItem(value: m.uid, child: Text(_who(context, _g, m.uid, me)))],
        onChanged: (v) => setState(() => _payer = v ?? _payer),
      ),
      FieldLabel(l.grpSplitAmong),
      Segmented<SplitMode>(
        items: [(SplitMode.equal, l.grpModeEqual), (SplitMode.shares, l.grpModeShares), (SplitMode.exact, l.grpModeExact)],
        value: _mode,
        onChanged: _setMode,
      ),
      if (_mode == SplitMode.shares) Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.grpSharesHint, style: context.text.bodySmall)),
      const SizedBox(height: 6),
      for (final m in _g.members)
        Row(children: [
          Checkbox(value: _people.contains(m.uid), onChanged: (v) => setState(() => v == true ? _people.add(m.uid) : _people.remove(m.uid))),
          MemberAvatar(uid: m.uid, name: m.name, photoUrl: m.photoUrl, size: 30),
          const SizedBox(width: 8),
          Expanded(child: Text(_who(context, _g, m.uid, me), style: const TextStyle(fontWeight: FontWeight.w600))),
          if (_mode != SplitMode.equal && _people.contains(m.uid))
            SizedBox(
              width: _mode == SplitMode.shares ? 56 : 120,
              child: TextField(
                controller: _weight(m.uid),
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
                inputFormatters: [MoneyInputFormatter(f)],
                decoration: InputDecoration(isDense: true, hintText: _mode == SplitMode.shares ? '1' : '0'),
                onChanged: (_) => setState(() {}),
              ),
            )
          else
            Text(preview?[m.uid] == null ? '–' : f.money(preview![m.uid]!), style: TextStyle(color: fin.muted, fontWeight: FontWeight.w700)),
        ]),
      if (_mode == SplitMode.exact && _total > 0 && assigned != _total)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            assigned < _total ? l.grpExactLeft(f.money(_total - assigned)) : l.grpExactOver(f.money(assigned - _total)),
            style: TextStyle(color: fin.expense, fontWeight: FontWeight.w700),
          ),
        ),
      if (_mode == SplitMode.shares && preview != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            [for (final uid in _participants) '${_who(context, _g, uid, me)}: ${f.short(preview[uid] ?? 0)}'].join(' · '),
            style: context.text.bodySmall,
          ),
        ),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.save),
      ),
    ]);
  }
}

/// Record a payment between two members (prefilled from a suggested payment).
class _SettleForm extends StatefulWidget {
  const _SettleForm({required this.vm, required this.suggestion});
  final GroupDetailViewModel vm;
  final Transfer suggestion;

  @override
  State<_SettleForm> createState() => _SettleFormState();
}

class _SettleFormState extends State<_SettleForm> {
  late final _amount = TextEditingController(text: context.fmt.digits(widget.suggestion.amount));
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l;
    final value = parseMoney(_amount.text);
    if (value <= 0) return showToast(l.grpNeedAmount, error: true);
    setState(() => _busy = true);
    try {
      await widget.vm.settle(from: widget.suggestion.from, to: widget.suggestion.to, amount: value);
      if (mounted) Navigator.of(context).pop();
      showToast(l.grpSettledToast);
    } catch (e) {
      showToast(groupErrorText(l, e), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt;
    final g = widget.vm.group!, me = widget.vm.me, t = widget.suggestion;
    Widget person(String uid) => Column(children: [
          MemberAvatar(uid: uid, name: g.nameOf(uid), photoUrl: g.member(uid)?.photoUrl ?? '', size: 52),
          const SizedBox(height: 6),
          Text(_who(context, g, uid, me), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.grpSettleTitle),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        person(t.from),
        Icon(Icons.arrow_forward_rounded, color: context.fin.muted, size: 32),
        person(t.to),
      ]),
      FieldLabel(l.grpAmount),
      TextField(
        controller: _amount,
        keyboardType: TextInputType.number,
        inputFormatters: [MoneyInputFormatter(f)],
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        decoration: const InputDecoration(suffixText: Fmt.currency),
      ),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(l.grpMarkPaid),
      ),
    ]);
  }
}

/// Who owes what for one expense; delete for the payer, the creator or the owner.
class _ExpenseDetail extends StatelessWidget {
  const _ExpenseDetail({required this.vm, required this.expense});
  final GroupDetailViewModel vm;
  final GroupExpense expense;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt;
    final g = vm.group!, me = vm.me, e = expense;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(e.title),
      Text('${f.money(e.amount)} · ${f.date(e.date)} · ${l.grpPaidBy(_who(context, g, e.paidBy, me))}', style: context.text.bodyMedium),
      SectionHeader(l.grpSplitDetail),
      for (final entry in e.split.entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            MemberAvatar(uid: entry.key, name: g.nameOf(entry.key), photoUrl: g.member(entry.key)?.photoUrl ?? '', size: 30),
            const SizedBox(width: 10),
            Expanded(child: Text(_who(context, g, entry.key, me), style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(f.money(entry.value), style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
      if (vm.canDelete(e))
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: context.fin.expense),
            onPressed: () async {
              final nav = Navigator.of(context);
              try {
                await vm.deleteExpense(e);
                nav.pop();
                showToast(l.grpDeleted);
              } catch (err) {
                showToast(groupErrorText(l, err), error: true);
              }
            },
            child: Text(l.delete),
          ),
        ),
    ]);
  }
}
