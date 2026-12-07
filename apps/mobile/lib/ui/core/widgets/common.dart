import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:vn_finance_parser/vn_finance_parser.dart';

import '../../../domain/models/ledger.dart';
import '../../../domain/models/records.dart';
import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// Parses `#rrggbb`.
Color hexColor(String hex, [Color fallback = const Color(0xFF94A3B8)]) {
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return fallback;
  return Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);
}

/// White rounded surface used for every grouped block.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: context.colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(kRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// "Top spending ……… See report".
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 0, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: context.text.titleMedium)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Emoji illustration + one line of guidance.
class EmptyState extends StatelessWidget {
  const EmptyState(this.emoji, this.text, {super.key});
  final String emoji;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Column(children: [
          Text(emoji, style: const TextStyle(fontSize: 40)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.fin.muted, height: 1.4)),
        ]),
      );
}

/// Rounded tinted square with an emoji (category / wallet icon).
class IconTile extends StatelessWidget {
  const IconTile(String this.emoji, {super.key, this.color, this.size = 44}) : icon = null;

  /// A Material icon instead of an emoji (UI chrome; emoji are for user categories / wallets).
  const IconTile.icon(IconData this.icon, {super.key, this.color, this.size = 44}) : emoji = null;
  final String? emoji;
  final IconData? icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: (color ?? context.fin.muted).withValues(alpha: color == null ? .12 : .14),
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: icon != null
            ? Icon(icon, size: size * .5, color: color ?? context.fin.muted)
            : Text(emoji!, style: TextStyle(fontSize: size * .5)),
      );
}

/// Progress bar; green < 80 %, amber 80–99 %, rose ≥ 100 % unless [color] is given.
class MoneyBar extends StatelessWidget {
  const MoneyBar({super.key, required this.value, required this.max, this.color});
  final int value;
  final int max;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    final pct = max > 0 ? value / max * 100 : 0;
    final c = color ?? (value > max ? context.fin.expense : (pct >= 80 ? context.fin.warning : context.fin.income));
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(value: p, minHeight: 8, backgroundColor: context.fin.card2, color: c),
    );
  }
}

/// One transaction row: icon, category, "date · wallet · note", signed amount (FR-050).
class TxTile extends StatelessWidget {
  const TxTile({super.key, required this.tx, required this.ledger, this.showDate = true, this.onTap, this.onDelete});
  final Transaction tx;
  final Ledger ledger;
  final bool showDate;
  final VoidCallback? onTap;

  /// Swipe left to delete (the caller shows Undo).
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l, f = context.fmt, fin = context.fin;
    final String icon, name, where, sign;
    final Color color, amountColor;
    if (tx.isTransfer) {
      icon = '🔁';
      color = fin.transfer;
      name = l.transfer;
      where = '${l.walletName(ledger.wallet(tx.walletId))} → ${l.walletName(ledger.wallet(tx.toWalletId))}';
      sign = '';
      amountColor = fin.transfer;
    } else {
      final c = ledger.category(tx.categoryId);
      icon = c?.icon ?? '❔';
      color = hexColor(c?.color ?? '');
      name = l.categoryName(c);
      where = l.walletName(ledger.wallet(tx.walletId));
      final inc = tx.type == EntryType.income;
      sign = inc ? '+' : '−';
      amountColor = inc ? fin.income : context.colors.onSurface;
    }
    final sub = [if (showDate) f.date(tx.date), where, if (tx.note.isNotEmpty) tx.note].join(' · ');
    final tile = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          IconTile(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(sub, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 8),
          Text('$sign${f.money(tx.amount)}',
              style: TextStyle(fontWeight: FontWeight.w700, color: amountColor, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
    if (onDelete == null) return tile;
    return Dismissible(
      key: ValueKey('tx-${tx.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete!(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        decoration: BoxDecoration(color: fin.expenseSoft, borderRadius: BorderRadius.circular(14)),
        child: Icon(Icons.delete_outline_rounded, color: fin.expense),
      ),
      child: tile,
    );
  }
}

enum MoneyFlow { income, expense, net }

/// An amount with its direction arrow: ↙ income (green), ↗ expense (rose), trend for net.
class FlowAmount extends StatelessWidget {
  const FlowAmount(this.flow, this.text, {super.key, this.value = 0, this.size = 13, this.bold = true});
  final MoneyFlow flow;
  final String text;

  /// Only for [MoneyFlow.net]: picks the trend arrow and colour.
  final int value;
  final double size;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final fin = context.fin;
    final (icon, color) = switch (flow) {
      MoneyFlow.income => (Icons.south_west_rounded, fin.income),
      MoneyFlow.expense => (Icons.north_east_rounded, fin.expense),
      MoneyFlow.net => value < 0 ? (Icons.trending_down_rounded, fin.expense) : (Icons.trending_up_rounded, fin.income),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: size + 2, color: color),
      const SizedBox(width: 3),
      Text(text,
          style: TextStyle(
              color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
    ]);
  }
}

/// Pill segmented control (Quick / Manual, List / Calendar, …).
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.value, required this.onChanged, this.icons});
  final List<(T, String)> items;

  /// Optional Hugeicons shown before each label (same order as [items]).
  final List<List<List<dynamic>>>? icons;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final fin = context.fin;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: dark ? fin.card2 : fin.line, borderRadius: BorderRadius.circular(kControlRadius)),
      child: Row(children: [
        for (final (i, (v, label)) in items.indexed)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (v != value) {
                  HapticFeedback.selectionClick();
                  onChanged(v);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: v == value ? (dark ? const Color(0xFF2C3247) : context.colors.surfaceContainerLowest) : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: v == value ? [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 8, offset: const Offset(0, 2))] : null,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icons != null) ...[
                    HugeIcon(icon: icons![i], size: 18, strokeWidth: v == value ? 2 : 1.6, color: v == value ? context.colors.primary : fin.muted),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600, color: v == value ? context.colors.onSurface : fin.muted)),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Grid of category buttons (emoji + name).
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key, required this.categories, this.selected, required this.onTap});
  final List<Category> categories;
  final String? selected;
  final ValueChanged<Category> onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: .95,
      children: [
        for (final c in categories)
          Material(
            color: c.id == selected ? context.colors.primaryContainer : context.fin.card2,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onTap(c),
              child: Container(
                decoration: c.id == selected
                    ? BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: context.colors.primary, width: 1.5))
                    : null,
                padding: const EdgeInsets.all(4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(c.icon, style: const TextStyle(fontSize: 22)),
                  const SizedBox(height: 4),
                  _CategoryLabel(l.categoryName(c)),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}

/// Category name under its emoji: one long word scales down instead of breaking mid-word.
class _CategoryLabel extends StatelessWidget {
  const _CategoryLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15);
    if (!text.trim().contains(' ')) {
      return FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: style));
    }
    return Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style);
  }
}

/// Field label above an input.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 0, 8),
        child: Text(text.toUpperCase(), style: context.text.labelSmall),
      );
}

/// A wrapping row of single-choice chips (wallets, dates).
class ChipChoices<T> extends StatelessWidget {
  const ChipChoices({super.key, required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (v, label) in items)
          ChoiceChip(
            label: Text(label),
            selected: v == value,
            showCheckmark: false,
            onSelected: (_) {
              HapticFeedback.selectionClick();
              onChanged(v);
            },
          ),
      ]);
}
