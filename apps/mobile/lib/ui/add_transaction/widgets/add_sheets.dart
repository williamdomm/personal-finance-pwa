import 'package:hugeicons/hugeicons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../data/services/speech/speech_service.dart';
import '../../../domain/models/ledger.dart';
import '../../../domain/models/plans.dart';
import '../../../domain/models/records.dart';
import '../../../domain/use_cases/parse_quick_add.dart';
import '../../../utils/dates.dart';
import '../../../utils/format.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../../plans/view_models/plans_view_model.dart';
import '../view_models/transactions_view_model.dart';

/// Localised display name of a wallet / category id (for the parsers and AI prompt).
String Function(String id) displayNameResolver(BuildContext context, Ledger ledger) {
  final l = context.l;
  return (id) {
    final w = ledger.wallet(id);
    if (w != null) return l.walletName(w);
    return l.categoryName(ledger.category(id));
  };
}

/// Opens the add sheet in the last used mode (FR-010). [voice] starts dictation (hold the bar's "+").
Future<void> openAddSheet(BuildContext host, {bool voice = false, String? date}) async {
  final vm = host.read<TransactionsViewModel>();
  await showAppSheet<void>(host, (_) => _AddSheet(host: host, voice: voice, date: date, manual: !voice && vm.addMode == 'manual'));
}

/// One sheet for both add modes: the Quick / Manual switch swaps the content in place
/// (no new sheet), the height animates, and text typed in Quick carries over to Manual.
class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.host, required this.voice, this.date, required this.manual});
  final BuildContext host;
  final bool voice;
  final String? date;
  final bool manual;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  late bool _manual = widget.manual;
  Transaction? _draft;
  final _quickText = TextEditingController();
  int _gen = 0;

  @override
  void dispose() {
    _quickText.dispose();
    super.dispose();
  }

  void _setMode(bool manual) {
    if (manual == _manual) return;
    final vm = context.read<TransactionsViewModel>();
    if (manual) {
      final text = _quickText.text.trim();
      _draft = text.isEmpty
          ? null
          : vm.firstOfflineDraft(text, displayNameResolver(context, vm.ledger)) ??
              Transaction(id: '', type: EntryType.expense, amount: 0, walletId: vm.defaultWallet, date: widget.date ?? todayIso(), note: text, createdAt: '', updatedAt: 0);
    }
    _show(manual);
    vm.setAddMode(manual ? 'manual' : 'quick');
  }

  /// Switch to Manual with a pre-filled draft (category shortcut, nothing parsed).
  void _toManual(Transaction draft) {
    _draft = draft;
    _show(true);
  }

  void _show(bool manual) {
    HapticFeedback.selectionClick();
    setState(() {
      _manual = manual;
      _gen++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(header: true, label: l.qTitle, child: _ModeSwitch(manual: _manual, onChanged: _setMode)),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 140),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
          child: _manual
              ? _TxForm(key: ValueKey('manual$_gen'), host: widget.host, draft: _draft, date: widget.date, embedded: true)
              : _QuickSheet(
                  key: ValueKey('quick$_gen'),
                  host: widget.host,
                  voice: widget.voice && _gen == 0,
                  date: widget.date,
                  controller: _quickText,
                  onManual: _toManual,
                ),
        ),
      ),
    ]);
  }
}

/// Deletes a transaction and offers Undo (swipe-to-delete and the form's Delete button).
Future<void> deleteWithUndo(AppLocalizations l, TransactionsViewModel vm, Transaction t) async {
  HapticFeedback.mediumImpact();
  await vm.delete([t.id]);
  showToast(l.txDeleted, actionLabel: l.undo, onAction: () => vm.restore(t));
}

/* ======================= Quick ======================= */

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.manual, required this.onChanged});
  final bool manual;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Segmented<bool>(
        items: [(false, l.qModeQuick), (true, l.qModeManual)],
        icons: const [HugeIcons.strokeRoundedFlash, HugeIcons.strokeRoundedPencilEdit01],
        value: manual,
        onChanged: onChanged,
      ),
    );
  }
}

class _QuickSheet extends StatefulWidget {
  const _QuickSheet({super.key, required this.host, required this.voice, this.date, required this.controller, required this.onManual});
  final BuildContext host;
  final bool voice;
  final String? date;

  /// Owned by the add sheet, so the text survives switching modes.
  final TextEditingController controller;

  /// Shows the Manual form in the same sheet with this draft.
  final ValueChanged<Transaction> onManual;

  @override
  State<_QuickSheet> createState() => _QuickSheetState();
}

class _QuickSheetState extends State<_QuickSheet> {
  TextEditingController get _ctrl => widget.controller;
  final _focus = FocusNode();
  final _speech = SpeechService();
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.voice ? _voice() : _focus.requestFocus());
  }

  @override
  void dispose() {
    _speech.stop();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _voice() async {
    final l = context.l;
    HapticFeedback.lightImpact();
    setState(() => _listening = true);
    try {
      final text = await _speech.listenOnce(
        lang: Localizations.localeOf(context).languageCode,
        onPartial: (t) => _ctrl.text = t,
      );
      if (!mounted) return;
      if (text.trim().isNotEmpty) {
        _ctrl.text = text;
        await _submit();
      }
    } catch (e) {
      showToast(l.qVoiceErr('$e'), error: true);
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _submit() async {
    final text = _ctrl.text.trim();
    final vm = context.read<TransactionsViewModel>();
    if (text.isEmpty || vm.parsing) return;
    final l = context.l;
    final host = widget.host;
    final drafts = await vm.parse(text, displayNameResolver(context, vm.ledger));
    if (!mounted || !host.mounted) return;
    final f = context.fmt;
    if (vm.quotaReached(drafts)) showToast(l.aiQuota);
    if (drafts.items.isEmpty) {
      showToast(l.qNoAmount, error: true);
      widget.onManual(Transaction(id: '', type: EntryType.expense, amount: 0, walletId: vm.defaultWallet, date: widget.date ?? todayIso(), note: text, createdAt: '', updatedAt: 0));
      return;
    }
    Navigator.of(context).pop();
    // One clear item ("phở 45k"): save straight away with Undo; otherwise review first.
    final one = drafts.items.length == 1 ? drafts.items.single : null;
    if (drafts.confident && one != null && (one.isTransfer || one.categoryId.isNotEmpty)) {
      final ids = await vm.saveAll([one]);
      final what = one.isTransfer ? l.transfer : l.categoryName(vm.ledger.category(one.categoryId));
      showToast(l.qAddedOne('$what ${f.short(one.amount)}'),
          actionLabel: l.undo, onAction: () => vm.delete(ids));
      return;
    }
    await openPreview(host, drafts.items, drafts.source);
  }

  Future<void> _repeat(Transaction t) async {
    final vm = context.read<TransactionsViewModel>();
    final l = context.l, f = context.fmt;
    final label = '${t.note.isNotEmpty ? t.note : l.categoryName(vm.ledger.category(t.categoryId))} ${f.short(t.amount)}';
    Navigator.of(context).pop();
    final rec = await vm.repeat(t);
    showToast(l.qAddedOne(label), actionLabel: l.undo, onAction: () => vm.delete([rec.id]));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TransactionsViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final freq = vm.frequent;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        decoration: BoxDecoration(
          color: fin.card2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.colors.primary.withValues(alpha: .5), width: 1.5),
        ),
        child: Row(children: [
          Icon(Icons.auto_awesome, color: context.colors.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: _listening ? l.qListening : l.qPh,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: l.qVoice,
            onPressed: _listening ? _speech.stop : _voice,
            icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_none_rounded),
            style: IconButton.styleFrom(backgroundColor: _listening ? fin.expenseSoft : context.colors.primaryContainer),
          ),
          const SizedBox(width: 4),
          IconButton.filled(
            tooltip: l.qSend,
            onPressed: vm.parsing ? null : _submit,
            icon: vm.parsing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.arrow_upward_rounded),
          ),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text(l.qHint, style: context.text.bodySmall)),
      if (freq.isNotEmpty) ...[
        FieldLabel(l.qRepeat),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in freq)
            ActionChip(
              avatar: Text(vm.ledger.category(t.categoryId)?.icon ?? '❔'),
              label: Text.rich(TextSpan(children: [
                TextSpan(text: '${_cut(t.note.isNotEmpty ? t.note : l.categoryName(vm.ledger.category(t.categoryId)), 18)} · '),
                TextSpan(
                    text: f.short(t.amount),
                    style: TextStyle(fontWeight: FontWeight.w800, color: t.type == EntryType.income ? fin.income : fin.expense)),
              ])),
              onPressed: () => _repeat(t),
              shape: const StadiumBorder(),
              side: BorderSide(color: fin.line),
            ),
        ]),
      ],
      FieldLabel(l.qByCat),
      CategoryGrid(
        categories: vm.topCategories,
        onTap: (c) => widget.onManual(
            Transaction(id: '', type: EntryType.expense, amount: 0, categoryId: c.id, walletId: vm.defaultWallet, date: widget.date ?? todayIso(), createdAt: '', updatedAt: 0)),
      ),
    ]);
  }

  static String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
}

/* ======================= Preview ======================= */

/// Shows parsed drafts for review before saving (FR-014).
Future<void> openPreview(BuildContext host, List<Transaction> drafts, ParseSource source) =>
    showAppSheet<void>(host, (_) => _PreviewSheet(host: host, drafts: drafts, source: source));

class _PreviewSheet extends StatefulWidget {
  const _PreviewSheet({required this.host, required this.drafts, required this.source});
  final BuildContext host;
  final List<Transaction> drafts;
  final ParseSource source;

  @override
  State<_PreviewSheet> createState() => _PreviewSheetState();
}

class _PreviewSheetState extends State<_PreviewSheet> {
  late final List<Transaction> _items = [...widget.drafts];

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TransactionsViewModel>();
    final l = context.l;
    final badge = switch (widget.source) {
      ParseSource.offline => l.qOffline,
      ParseSource.onDevice => l.qNano,
      ParseSource.online => l.qCloud,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.qAddN(_items.length)),
      Align(
        alignment: Alignment.centerLeft,
        child: Chip(label: Text(badge), visualDensity: VisualDensity.compact, side: BorderSide.none, backgroundColor: context.colors.primaryContainer),
      ),
      const SizedBox(height: 8),
      for (final d in _items)
        DraftCard(
          draft: d,
          ledger: vm.ledger,
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _items.remove(d));
                if (_items.isEmpty) Navigator.of(context).pop();
              },
              child: Text(l.remove),
            ),
            FilledButton.tonal(
              onPressed: () {
                Navigator.of(context).pop();
                final rest = [..._items]..remove(d);
                openTxForm(widget.host, draft: d, onSaved: rest.isEmpty ? null : () => openPreview(widget.host, rest, widget.source));
              },
              child: Text(l.edit),
            ),
          ],
        ),
      Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel))),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () async {
                Navigator.of(context).pop();
                final ids = await vm.saveAll(_items);
                showToast(l.txAddedN(ids.length), actionLabel: l.undo, onAction: () => vm.delete(ids));
              },
              child: Text(_items.length > 1 ? l.saveAll : l.save),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// A draft transaction (preview or bank inbox) with action buttons.
class DraftCard extends StatelessWidget {
  const DraftCard({super.key, required this.draft, required this.ledger, required this.actions, this.top});
  final Transaction draft;
  final Ledger ledger;
  final List<Widget> actions;

  /// Optional row under the summary (the inbox's one-tap category chips).
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final c = ledger.category(draft.categoryId);
    final tr = draft.isTransfer;
    final where = tr
        ? '${l.walletName(ledger.wallet(draft.walletId))} → ${l.walletName(ledger.wallet(draft.toWalletId))}'
        : l.walletName(ledger.wallet(draft.walletId));
    final catLabel = tr ? l.transfer : (draft.categoryId.isEmpty ? l.qChooseCat : l.categoryName(c));
    final color = tr ? fin.transfer : (draft.type == EntryType.income ? fin.income : context.colors.onSurface);
    final sign = tr ? '' : (draft.type == EntryType.income ? '+' : '−');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(color: fin.card2, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Row(children: [
          IconTile(tr ? '🔁' : (c?.icon ?? '❔'), color: tr ? fin.transfer : hexColor(c?.color ?? '')),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(draft.note.isNotEmpty ? draft.note : catLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
              Text('$catLabel · $where · ${f.date(draft.date)}', style: context.text.bodySmall),
            ]),
          ),
          Text('$sign${f.money(draft.amount)}', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
        ]),
        if (top != null) Padding(padding: const EdgeInsets.only(top: 8), child: top),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [for (final a in actions) Padding(padding: const EdgeInsets.only(left: 6), child: a)]),
      ]),
    );
  }
}

/* ======================= Manual form ======================= */

/// Add or edit a transaction (FR-001–FR-004). [draft] pre-fills a new one; [inboxId]
/// removes the inbox item once saved.
Future<void> openTxForm(BuildContext host, {Transaction? tx, Transaction? draft, String? date, String? inboxId, VoidCallback? onSaved}) {
  final vm = host.read<TransactionsViewModel>();
  if (vm.ledger.wallets.isEmpty) {
    showToast(host.l.txNeedWallet, error: true);
    return Future.value();
  }
  return showAppSheet<void>(host, (_) => _TxForm(host: host, tx: tx, draft: draft, date: date, inboxId: inboxId, onSaved: onSaved));
}

class _TxForm extends StatefulWidget {
  const _TxForm({super.key, required this.host, this.tx, this.draft, this.date, this.embedded = false, this.inboxId, this.onSaved});
  final BuildContext host;
  final Transaction? tx;
  final Transaction? draft;
  final String? date;

  /// Inside the add sheet, which shows the title and the mode switch.
  final bool embedded;
  final String? inboxId;
  final VoidCallback? onSaved;

  @override
  State<_TxForm> createState() => _TxFormState();
}

class _TxFormState extends State<_TxForm> {
  late EntryType _type;
  late String _categoryId;
  late String _walletId;
  late String _toWalletId;
  late String _date;

  /// "Repeat" on a new transaction: also creates a recurring one (FR-110).
  Freq? _repeat;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _amountFocus = FocusNode();

  bool get _isEdit => widget.tx != null;

  @override
  void initState() {
    super.initState();
    final vm = context.read<TransactionsViewModel>();
    final src = widget.tx ?? widget.draft;
    _type = src?.type ?? EntryType.expense;
    _categoryId = src?.categoryId ?? '';
    _walletId = (src?.walletId.isNotEmpty ?? false) ? src!.walletId : vm.defaultWallet;
    final other = vm.ledger.wallets.where((w) => w.id != _walletId).firstOrNull ?? vm.ledger.wallets.first;
    _toWalletId = (src?.toWalletId.isNotEmpty ?? false) ? src!.toWalletId : other.id;
    _date = src?.date ?? widget.date ?? todayIso();
    _note.text = src?.note ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final amt = src?.amount ?? 0;
      if (amt > 0) _amount.text = context.fmt.digits(amt);
      if (!_isEdit && amt == 0) _amountFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vm = context.read<TransactionsViewModel>();
    final l = context.l;
    final t = (widget.tx ?? Transaction(id: '', type: _type, amount: 0, walletId: _walletId, date: _date, createdAt: '', updatedAt: 0)).copyWith(
      type: _type,
      amount: parseMoney(_amount.text),
      categoryId: _type == EntryType.transfer ? '' : _categoryId,
      walletId: _walletId,
      toWalletId: _type == EntryType.transfer ? _toWalletId : '',
      date: _date,
      note: _note.text.trim(),
    );
    final err = vm.validate(t);
    if (err != null) {
      showToast(
          switch (err) {
            TxFormError.amount => l.txNeedAmount,
            TxFormError.category => l.txNeedCat,
            TxFormError.sameWallet => l.txSameWallet,
            TxFormError.date => l.txNeedDate,
          },
          error: true);
      return;
    }
    final plans = context.read<PlansViewModel>();
    final repeat = _repeat;
    Navigator.of(context).pop();
    final old = widget.tx;
    final rec = await vm.save(t, inboxId: widget.inboxId);
    if (repeat != null && !t.isTransfer) {
      await plans.saveRecurring(Recurring(
        id: '',
        type: t.type,
        amount: t.amount,
        categoryId: t.categoryId,
        walletId: t.walletId,
        note: t.note,
        freq: repeat,
        startDate: t.date,
        lastDate: t.date,
        updatedAt: 0,
      ));
    }
    if (widget.inboxId != null) {
      showToast(l.txAdded);
    } else {
      showToast(_isEdit ? l.txUpdated : l.txAdded,
          actionLabel: l.undo, onAction: () => old != null ? vm.restore(old) : vm.delete([rec.id]));
    }
    widget.onSaved?.call();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: parseDay(_date),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = isoDay(d));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TransactionsViewModel>();
    final l = context.l, f = context.fmt, fin = context.fin;
    final cats = vm.ledger.categoriesOf(_type == EntryType.income ? EntryType.income : EntryType.expense);
    if (_type != EntryType.transfer && !cats.any((c) => c.id == _categoryId)) {
      _categoryId = cats.firstOrNull?.id ?? '';
    }
    final tr = _type == EntryType.transfer;
    final title = _isEdit ? l.txEdit : ((widget.draft?.amount ?? 0) > 0 ? l.txReview : l.txNew);
    final amountColor = switch (_type) { EntryType.income => fin.income, EntryType.transfer => fin.transfer, _ => fin.expense };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!widget.embedded) SheetTitle(title),
      Segmented<EntryType>(
        items: [(EntryType.expense, l.expense), (EntryType.income, l.income), (EntryType.transfer, l.transfer)],
        icons: const [HugeIcons.strokeRoundedArrowUpRight01, HugeIcons.strokeRoundedArrowDownLeft01, HugeIcons.strokeRoundedArrowDataTransferHorizontal],
        value: _type,
        onChanged: (t) => setState(() => _type = t),
      ),
      FieldLabel(l.txAmount(Fmt.currency)),
      TextField(
        controller: _amount,
        focusNode: _amountFocus,
        keyboardType: TextInputType.number,
        inputFormatters: [MoneyInputFormatter(f)],
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: amountColor, fontFeatures: const [FontFeature.tabularFigures()]),
        decoration: const InputDecoration(hintText: '0'),
      ),
      if (!tr) ...[
        FieldLabel(l.txCategory),
        if (cats.isEmpty) Text(l.txNoCats, style: context.text.bodySmall),
        CategoryGrid(categories: cats, selected: _categoryId, onTap: (c) => setState(() => _categoryId = c.id)),
      ],
      // One tap instead of dropdowns / the date picker for the common choices.
      FieldLabel(tr ? l.txFrom : l.txWallet),
      ChipChoices<String>(
        items: [for (final w in vm.ledger.wallets) (w.id, '${w.icon} ${l.walletName(w)}')],
        value: _walletId,
        onChanged: (v) => setState(() => _walletId = v),
      ),
      if (tr) ...[
        FieldLabel(l.txTo),
        ChipChoices<String>(
          items: [for (final w in vm.ledger.wallets) (w.id, '${w.icon} ${l.walletName(w)}')],
          value: _toWalletId,
          onChanged: (v) => setState(() => _toWalletId = v),
        ),
      ],
      FieldLabel(l.txDate),
      Builder(builder: (_) {
        final today = todayIso(), yesterday = isoDay(DateTime.now().subtract(const Duration(days: 1)));
        final other = _date != today && _date != yesterday;
        return ChipChoices<String>(
          items: [
            (today, l.today),
            (yesterday, l.yesterday),
            ('', other ? '${f.weekdayLong(_date)}, ${f.date(_date)}' : '${l.txPickDate}…'),
          ],
          value: other ? '' : _date,
          onChanged: (v) => v.isEmpty ? _pickDate() : setState(() => _date = v),
        );
      }),
      FieldLabel(l.txNote),
      TextField(controller: _note, maxLength: 500, decoration: InputDecoration(hintText: l.txOptional, counterText: '')),
      if (!_isEdit && widget.inboxId == null && !tr) ...[
        FieldLabel(l.recRepeat),
        ChipChoices<Freq?>(
          items: [(null, l.recNone), (Freq.weekly, l.recWeekly), (Freq.monthly, l.recMonthly), (Freq.yearly, l.recYearly)],
          value: _repeat,
          onChanged: (v) => setState(() => _repeat = v),
        ),
      ],
      FormActions(
        onSave: _save,
        onDelete: _isEdit
            ? () async {
                Navigator.of(context).pop();
                await deleteWithUndo(l, vm, widget.tx!);
              }
            : null,
      ),
    ]);
  }
}
