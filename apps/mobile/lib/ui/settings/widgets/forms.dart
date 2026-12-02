import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/records.dart';
import '../../../utils/format.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/settings_view_model.dart';

const _emojis = ['🍜', '☕', '🍺', '🛒', '🛵', '🚗', '⛽', '🏠', '💡', '📱', '🌐', '🛍️', '👕', '💄', '🎮', '🎬', '✈️', '💊', '🏋️', '📚', '👪', '👶',
  '🐶', '🎁', '💼', '📈', '🏦', '💰', '💵', '💳', '🐷', '🔧', '❤️', '📦'];

const _colors = ['#ef4444', '#f97316', '#eab308', '#22c55e', '#14b8a6', '#0ea5e9', '#3b82f6', '#6366f1', '#8b5cf6', '#a855f7',
  '#ec4899', '#f43f5e', '#64748b', '#65a30d', '#0d9488', '#0284c7'];

/// Emoji field with a row of suggestions.
class _EmojiPicker extends StatelessWidget {
  const _EmojiPicker({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 80,
          child: TextField(controller: controller, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24), maxLength: 8, decoration: const InputDecoration(counterText: '')),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final e in _emojis)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => controller.text = e,
              child: Padding(padding: const EdgeInsets.all(6), child: Text(e, style: const TextStyle(fontSize: 22))),
            ),
        ]),
      ]);
}

/* ---------------- Wallet ---------------- */

Future<void> openWalletForm(BuildContext host, Wallet? wallet) => showAppSheet<void>(host, (_) => _WalletForm(host: host, wallet: wallet));

class _WalletForm extends StatefulWidget {
  const _WalletForm({required this.host, this.wallet});
  final BuildContext host;
  final Wallet? wallet;

  @override
  State<_WalletForm> createState() => _WalletFormState();
}

class _WalletFormState extends State<_WalletForm> {
  final _name = TextEditingController();
  final _initial = TextEditingController();
  late final _icon = TextEditingController(text: widget.wallet?.icon ?? '💳');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = widget.wallet;
    if (w != null && _name.text.isEmpty) {
      _name.text = context.l.walletName(w);
      if (w.initial != 0) _initial.text = '${w.initial < 0 ? '-' : ''}${context.fmt.digits(w.initial.abs())}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    final w = widget.wallet;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(w == null ? l.wNew : l.wEdit),
      FieldLabel(l.wName),
      TextField(controller: _name, maxLength: 40, decoration: InputDecoration(hintText: l.wNamePh, counterText: '')),
      FieldLabel(l.wOpening(Fmt.currency)),
      TextField(
        controller: _initial,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        inputFormatters: [MoneyInputFormatter(context.fmt, allowNegative: true)],
        decoration: const InputDecoration(hintText: '0'),
      ),
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.wOpeningHint, style: context.text.bodySmall)),
      FieldLabel(l.wIcon),
      _EmojiPicker(controller: _icon),
      FormActions(
        onSave: () async {
          final err = await vm.saveWallet(w, _name.text, parseMoney(_initial.text, allowNegative: true), _icon.text,
              displayNameResolver(context, vm.ledger));
          if (err != null) return showToast(err == WalletError.name ? l.wNeedName : l.wDup, error: true);
          if (context.mounted) Navigator.of(context).pop();
          showToast(l.wSaved);
        },
        onDelete: w == null
            ? null
            : () async {
                final err = await vm.deleteWallet(w.id);
                if (err != null) return showToast(l.wInUse, error: true);
                if (context.mounted) Navigator.of(context).pop();
                showToast(l.wDeleted);
              },
      ),
    ]);
  }
}

/* ---------------- Category ---------------- */

Future<void> openCategoryForm(BuildContext host, Category? category, {EntryType type = EntryType.expense}) =>
    showAppSheet<void>(host, (_) => _CategoryForm(category: category, type: type));

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({this.category, required this.type});
  final Category? category;
  final EntryType type;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  final _name = TextEditingController();
  late final _icon = TextEditingController(text: widget.category?.icon ?? '📦');
  late EntryType _type = widget.category?.type ?? widget.type;
  late String _color = widget.category?.color ?? '#6d5dfc';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.category != null && _name.text.isEmpty) _name.text = context.l.categoryName(widget.category);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    final c = widget.category;
    final used = c != null && vm.categoryUsed(c.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(c == null ? l.cNew : l.cEdit),
      IgnorePointer(
        ignoring: used,
        child: Opacity(
          opacity: used ? .5 : 1,
          child: Segmented<EntryType>(
            items: [(EntryType.expense, l.expense), (EntryType.income, l.income)],
            value: _type,
            onChanged: (t) => setState(() => _type = t),
          ),
        ),
      ),
      if (used) Padding(padding: const EdgeInsets.only(top: 6), child: Text(l.cLocked, style: context.text.bodySmall)),
      FieldLabel(l.cName),
      TextField(controller: _name, maxLength: 30, decoration: const InputDecoration(counterText: '')),
      FieldLabel(l.wIcon),
      _EmojiPicker(controller: _icon),
      FieldLabel(l.cColor),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final hex in _colors)
          GestureDetector(
            onTap: () => setState(() => _color = hex),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: hexColor(hex),
                shape: BoxShape.circle,
                border: Border.all(color: _color.toLowerCase() == hex ? context.colors.onSurface : Colors.transparent, width: 3),
              ),
            ),
          ),
      ]),
      FormActions(
        onSave: () async {
          final err = await vm.saveCategory(c, _name.text, _type, _icon.text, _color, displayNameResolver(context, vm.ledger));
          if (err != null) return showToast(err == CategoryError.name ? l.cNeedName : l.cDup, error: true);
          if (context.mounted) Navigator.of(context).pop();
          showToast(l.cSaved);
        },
        onDelete: c == null
            ? null
            : () async {
                final err = await vm.deleteCategory(c.id);
                if (err != null) return showToast(l.cInUse, error: true);
                if (context.mounted) Navigator.of(context).pop();
                showToast(l.cDeleted);
              },
      ),
    ]);
  }
}

/* ---------------- Budget ---------------- */

Future<void> openBudgetForm(BuildContext host, Budget? budget) {
  final vm = host.read<SettingsViewModel>();
  if (vm.budgetCategories(budget).isEmpty) {
    showToast(host.l.bAllSet, error: true);
    return Future.value();
  }
  return showAppSheet<void>(host, (_) => _BudgetForm(budget: budget));
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm({this.budget});
  final Budget? budget;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final _limit = TextEditingController();
  String? _categoryId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = widget.budget;
    if (b != null && _limit.text.isEmpty) _limit.text = context.fmt.digits(b.limit);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SettingsViewModel>();
    final l = context.l;
    final cats = vm.budgetCategories(widget.budget);
    _categoryId ??= widget.budget?.categoryId ?? cats.first.id;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(widget.budget == null ? l.bNew : l.bEdit),
      FieldLabel(l.bCat),
      DropdownButtonFormField<String>(
        initialValue: _categoryId,
        items: [for (final c in cats) DropdownMenuItem(value: c.id, child: Text('${c.icon}  ${l.categoryName(c)}'))],
        onChanged: (v) => setState(() => _categoryId = v),
      ),
      FieldLabel(l.bLimit(Fmt.currency)),
      TextField(
        controller: _limit,
        keyboardType: TextInputType.number,
        inputFormatters: [MoneyInputFormatter(context.fmt)],
        decoration: const InputDecoration(hintText: '0'),
      ),
      FormActions(
        onSave: () async {
          final limit = parseMoney(_limit.text);
          if (limit <= 0) return showToast(l.bNeedLimit, error: true);
          await vm.saveBudget(widget.budget, _categoryId!, limit);
          if (context.mounted) Navigator.of(context).pop();
          showToast(l.bSaved);
        },
        onDelete: widget.budget == null
            ? null
            : () async {
                await vm.deleteBudget(widget.budget!.id);
                if (context.mounted) Navigator.of(context).pop();
                showToast(l.bDeleted);
              },
      ),
    ]);
  }
}
