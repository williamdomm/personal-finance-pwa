import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../utils/format.dart';
import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// App-wide messenger, so toasts survive closing the sheet that triggered them.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Short message at the bottom; optional action such as Undo (FR-005).
void showToast(String message, {bool error = false, String? actionLabel, VoidCallback? onAction}) {
  final m = messengerKey.currentState;
  if (m == null) return;
  if (error) HapticFeedback.mediumImpact();
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: Duration(milliseconds: actionLabel != null ? 5000 : 2600),
      backgroundColor: error ? const Color(0xFFE11D48) : null,
      action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ));
}

/// Bottom sheet that closes by drag-down, backdrop tap or system back (FR-094),
/// grows with its content and moves above the keyboard.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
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
