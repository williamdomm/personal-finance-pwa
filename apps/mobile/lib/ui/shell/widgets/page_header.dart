import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/sync_repository.dart';
import '../../../data/services/sync_api/sync_api_client.dart';
import '../../../utils/dates.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../view_models/shell_view_model.dart';

/// Localised message for a sync failure.
String syncErrorText(AppLocalizations l, Object e) {
  if (e is SyncApiException) {
    return switch (e.kind) {
      SyncErrorKind.unreachable => l.syncUnreachable,
      SyncErrorKind.timeout => l.syncTimeout,
      SyncErrorKind.badData => l.syncBadData,
      SyncErrorKind.server => e.detail.isEmpty ? l.syncUnknown : e.detail,
    };
  }
  if (e is SyncOfflineException) return l.setNeedOnline;
  if (e is FirebaseException) return e.message ?? e.code;
  return '$e';
}

/// Title, optional subtitle, sync pill and (optionally) the month switcher.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.showMonth = true});
  final String title;
  final String? subtitle;
  final bool showMonth;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final l = context.l, f = context.fmt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 4),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (subtitle != null) Text(subtitle!, style: TextStyle(color: context.fin.muted, fontWeight: FontWeight.w600)),
              Text(title, style: context.text.headlineSmall?.copyWith(fontSize: 28)),
            ]),
          ),
          const _SyncPill(),
        ]),
        if (showMonth)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(tooltip: l.monthPrev, onPressed: () => vm.shiftMonthBy(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Material(
                color: context.colors.surfaceContainerLowest,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => _monthPicker(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(f.month(vm.month), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more_rounded, size: 20),
                    ]),
                  ),
                ),
              ),
              IconButton(tooltip: l.monthNext, onPressed: () => vm.shiftMonthBy(1), icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
      ]),
    );
  }

  /// Month picker with the year's expenses per month (FR-045).
  static Future<void> _monthPicker(BuildContext context) {
    final vm = context.read<ShellViewModel>();
    var year = int.parse(vm.month.substring(0, 4));
    return showAppSheet<void>(context, (ctx) {
      return StatefulBuilder(builder: (ctx, setState) {
        final l = ctx.l, f = ctx.fmt, fin = ctx.fin;
        final exp = vm.ledger.expenseByMonth(year);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetTitle(l.mpTitle),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(onPressed: () => setState(() => year--), icon: const Icon(Icons.chevron_left_rounded)),
            Text('$year', style: ctx.text.titleMedium),
            IconButton(onPressed: () => setState(() => year++), icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            children: [
              for (var m = 1; m <= 12; m++)
                Builder(builder: (_) {
                  final key = '$year-${m.toString().padLeft(2, '0')}';
                  final sel = key == vm.month, now = key == thisMonth();
                  return Material(
                    color: sel ? ctx.colors.primary : fin.card2,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        vm.setMonth(key);
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        decoration: now && !sel
                            ? BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: ctx.colors.primary))
                            : null,
                        alignment: Alignment.center,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(f.monthLabel(m), style: TextStyle(fontWeight: FontWeight.w700, color: sel ? Colors.white : null)),
                          if (exp[key] != null)
                            Text('−${f.compact(exp[key]!)}', style: TextStyle(fontSize: 11, color: sel ? Colors.white70 : fin.expense)),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          ),
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(l.mpHint, textAlign: TextAlign.center, style: ctx.text.bodySmall)),
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l.close))),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    vm.goToThisMonth();
                    Navigator.of(ctx).pop();
                  },
                  child: Text(l.mpNow),
                ),
              ),
            ]),
          ),
        ]);
      });
    });
  }
}

/// Always-visible sync status (FR-082); tap = sync now, or open Settings when not set up.
class _SyncPill extends StatelessWidget {
  const _SyncPill();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final l = context.l, fin = context.fin;
    final (text, color) = switch (vm.syncState) {
      SyncState.localOnly => (l.syncLocal, fin.muted),
      SyncState.syncing => (l.syncBusy, context.colors.primary),
      SyncState.offline => (vm.pending > 0 ? l.syncOfflineN(vm.pending) : l.syncOffline, vm.pending > 0 ? fin.warning : fin.muted),
      SyncState.error => (l.syncError, fin.expense),
      SyncState.pending => (l.syncPending(vm.pending), fin.warning),
      SyncState.synced => (l.syncOk, fin.income),
    };
    return Material(
      color: context.colors.surfaceContainerLowest,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () async {
          if (!vm.syncReady) return context.go('/settings');
          try {
            final n = await vm.syncNow();
            showToast(n > 0 ? l.syncDoneN(n) : l.syncDone);
          } catch (e) {
            showToast(l.syncErrorX(syncErrorText(l, e)), error: true);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            vm.syncState == SyncState.syncing
                ? SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 2, color: color))
                : Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}
