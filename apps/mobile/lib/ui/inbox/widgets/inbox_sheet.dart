import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/records.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/inbox_view_model.dart';

/// Bank inbox sheet (FR-022–FR-026).
Future<void> openInbox(BuildContext host) => showAppSheet<void>(host, (_) => _InboxSheet(host: host));

class _InboxSheet extends StatefulWidget {
  const _InboxSheet({required this.host});
  final BuildContext host;

  @override
  State<_InboxSheet> createState() => _InboxSheetState();
}

class _InboxSheetState extends State<_InboxSheet> {
  final _paste = TextEditingController();

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Transaction _asTx(InboxItem i) => Transaction(
        id: '',
        type: i.type,
        amount: i.amount,
        categoryId: i.categoryId,
        walletId: i.walletId,
        date: i.date,
        note: i.note,
        createdAt: '',
        updatedAt: 0,
      );

  Future<void> _add(InboxViewModel vm, InboxItem it, {String? categoryId}) async {
    final l = context.l;
    HapticFeedback.lightImpact();
    final undo = await vm.confirm(it, categoryId: categoryId);
    showToast(l.txAdded, actionLabel: l.undo, onAction: undo);
  }

  Future<void> _skip(InboxViewModel vm, InboxItem it) async {
    final l = context.l;
    final undo = await vm.skip(it);
    showToast(l.ibSkipped, actionLabel: l.undo, onAction: undo);
  }

  static Widget _swipeBg(BuildContext context, String label, IconData icon, Color color, Alignment align) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: align,
        decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(18)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InboxViewModel>();
    final l = context.l;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.ibTitle),
      if (vm.items.isNotEmpty) ...[Text(l.ibHint, style: context.text.bodySmall), const SizedBox(height: 12)],
      if (vm.items.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: FilledButton(
            onPressed: () async {
              final (n, undo) = await vm.confirmAll();
              showToast(l.txAddedN(n), actionLabel: l.undo, onAction: undo);
            },
            child: Text(l.ibAddAll),
          ),
        ),
      if (vm.items.isEmpty) EmptyState('📭', l.ibEmpty),
      // Swipe right = add, left = skip; a category chip adds with that category (one tap).
      for (final it in vm.items)
        Dismissible(
          key: ValueKey('inbox-${it.id}'),
          background: _swipeBg(context, l.add, Icons.check_rounded, context.fin.income, Alignment.centerLeft),
          secondaryBackground: _swipeBg(context, l.skip, Icons.close_rounded, context.fin.muted, Alignment.centerRight),
          onDismissed: (dir) => dir == DismissDirection.startToEnd ? _add(vm, it) : _skip(vm, it),
          child: DraftCard(
            draft: _asTx(it),
            ledger: vm.ledger,
            top: it.type == EntryType.transfer
                ? null
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final c in vm.suggestions(it))
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            avatar: Text(c.icon),
                            label: Text(l.categoryName(c)),
                            backgroundColor: c.id == it.categoryId ? context.colors.primaryContainer : null,
                            onPressed: () => _add(vm, it, categoryId: c.id),
                          ),
                        ),
                    ]),
                  ),
            actions: [
              TextButton(onPressed: () => _skip(vm, it), child: Text(l.skip)),
              TextButton(
                onPressed: () {
                  final host = widget.host;
                  Navigator.of(context).pop();
                  // Back to the inbox after saving while there is more to review.
                  openTxForm(host, draft: _asTx(it), inboxId: it.id, onSaved: () {
                    if (host.mounted && vm.items.isNotEmpty) openInbox(host);
                  });
                },
                child: Text(l.edit),
              ),
            ],
          ),
        ),
      FieldLabel(l.ibPaste),
      TextField(
        controller: _paste,
        minLines: 3,
        maxLines: 5,
        decoration: const InputDecoration(hintText: 'TK 1903… PS:-85,000VND SD:4,512,300VND ND: HIGHLANDS COFFEE'),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.close))),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () async {
                final text = _paste.text.trim();
                if (text.isEmpty) return;
                if (await vm.addText(text)) {
                  _paste.clear();
                } else {
                  showToast(l.ibNone, error: true);
                }
              },
              child: Text(l.ibRead),
            ),
          ),
        ]),
      ),
    ]);
  }
}
