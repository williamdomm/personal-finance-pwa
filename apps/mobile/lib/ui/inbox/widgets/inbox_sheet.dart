import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InboxViewModel>();
    final l = context.l;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(l.ibTitle),
      Text(l.ibHint, style: context.text.bodySmall),
      const SizedBox(height: 12),
      if (vm.items.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: FilledButton(
            onPressed: () async {
              final n = await vm.confirmAll();
              showToast(l.txAddedN(n));
            },
            child: Text(l.ibAddAll),
          ),
        ),
      if (vm.items.isEmpty) EmptyState('📭', l.ibEmpty),
      for (final it in vm.items)
        DraftCard(
          draft: _asTx(it),
          ledger: vm.ledger,
          actions: [
            TextButton(onPressed: () => vm.skip(it.id), child: Text(l.skip)),
            OutlinedButton(
              onPressed: () {
                Navigator.of(context).pop();
                openTxForm(widget.host, draft: _asTx(it), inboxId: it.id);
              },
              child: Text(l.edit),
            ),
            FilledButton(
              onPressed: () async {
                await vm.confirm(it.id);
                showToast(l.txAdded);
              },
              child: Text(l.add),
            ),
          ],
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
