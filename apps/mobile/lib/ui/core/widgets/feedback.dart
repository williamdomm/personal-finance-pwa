import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../utils/format.dart';
import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// App-wide messenger, so toasts survive closing the sheet that triggered them.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Short message at the bottom; optional action such as Undo (FR-005).
/// Drawn by [ToastHost] above every route (also above open bottom sheets).
void showToast(String message, {bool error = false, String? actionLabel, VoidCallback? onAction}) {
  if (error) HapticFeedback.mediumImpact();
  _toast.value = _ToastData(message, error, actionLabel, onAction);
}

class _ToastData {
  _ToastData(this.message, this.error, this.actionLabel, this.onAction);
  final String message;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;
}

final _toast = ValueNotifier<_ToastData?>(null);

/// Wraps the app's navigator (MaterialApp.builder) and shows the current toast on top.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key, required this.child});
  final Widget child;

  @override
  State<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<ToastHost> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _toast.addListener(_changed);
  }

  @override
  void dispose() {
    _toast.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  void _changed() {
    _timer?.cancel();
    final t = _toast.value;
    if (t != null) {
      _timer = Timer(Duration(milliseconds: t.actionLabel != null ? 5000 : 2000), () {
        if (_toast.value == t) _toast.value = null;
      });
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = _toast.value;
    final media = MediaQuery.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(children: [
      widget.child,
      Positioned(
        left: 16,
        right: 16,
        bottom: media.viewInsets.bottom + media.padding.bottom + 84,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: c),
          ),
          child: t == null
              ? const SizedBox.shrink()
              // Compact pill; swipe it sideways or down to dismiss at once.
              : Dismissible(
                  key: ObjectKey(t),
                  direction: DismissDirection.horizontal,
                  onDismissed: (_) => _toast.value = null,
                  child: Dismissible(
                    key: ValueKey(t.hashCode),
                    direction: DismissDirection.down,
                    onDismissed: (_) => _toast.value = null,
                    child: Center(
                      child: Material(
                        elevation: 4,
                        shape: const StadiumBorder(),
                        color: t.error ? context.fin.expense : (dark ? const Color(0xFFE8EAF2) : const Color(0xFF1E2230)),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(18, 2, t.actionLabel == null ? 18 : 6, 2),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(
                                child: Text(t.message,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 14,
                                        color: t.error ? Colors.white : (dark ? const Color(0xFF0F172A) : Colors.white),
                                        fontWeight: FontWeight.w600)),
                              ),
                              if (t.actionLabel != null)
                                TextButton(
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  onPressed: () {
                                    _toast.value = null;
                                    t.onAction?.call();
                                  },
                                  child: Text(t.actionLabel!,
                                      style: TextStyle(fontWeight: FontWeight.w800, color: dark ? const Color(0xFF5B4CF5) : const Color(0xFFB8AEFF))),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    ]);
  }
}

/// Bottom sheet that closes by drag-down, backdrop tap or system back (FR-094),
/// grows with its content and moves above the keyboard.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      // Above the bottom bar even when opened from inside a tab's navigator.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .92),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: builder(ctx),
          ),
        ),
      ),
    );

/// Sheet title.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(text, style: context.text.headlineSmall));
}

/// Formats an amount field with thousands separators while typing.
class MoneyInputFormatter extends TextInputFormatter {
  MoneyInputFormatter(this.fmt, {this.allowNegative = false});
  final Fmt fmt;
  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final neg = allowNegative && newValue.text.trim().startsWith('-');
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final body = digits.isEmpty ? '' : fmt.digits(int.parse(digits.length > 15 ? digits.substring(0, 15) : digits));
    final text = '${neg ? '-' : ''}$body';
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Cancel / Save (and Delete with a second tap to confirm) row at the bottom of a form.
class FormActions extends StatefulWidget {
  const FormActions({super.key, required this.onSave, this.onDelete, this.saveLabel});
  final VoidCallback onSave;
  final VoidCallback? onDelete;
  final String? saveLabel;

  @override
  State<FormActions> createState() => _FormActionsState();
}

class _FormActionsState extends State<FormActions> {
  bool _armed = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(children: [
        if (widget.onDelete != null) ...[
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: context.fin.expense),
            onPressed: () {
              if (_armed) return widget.onDelete!();
              setState(() => _armed = true);
              Future.delayed(const Duration(seconds: 3), () {
                if (mounted) setState(() => _armed = false);
              });
            },
            child: Text(_armed ? l.tapAgain : l.delete),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(l.cancel))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton(onPressed: widget.onSave, child: Text(widget.saveLabel ?? l.save))),
      ]),
    );
  }
}
