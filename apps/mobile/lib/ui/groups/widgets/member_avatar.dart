import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Round avatar with the member's photo, or their initial on a colour derived from the uid.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.uid, required this.name, this.photoUrl = '', this.size = 36});
  final String uid;
  final String name;
  final String photoUrl;
  final double size;

  static const _palette = [Color(0xFF6D5DFC), Color(0xFF0EA5E9), Color(0xFF14B8A6), Color(0xFFF97316), Color(0xFFEC4899), Color(0xFF65A30D)];

  @override
  Widget build(BuildContext context) {
    final color = _palette[uid.codeUnits.fold(0, (a, b) => a + b) % _palette.length];
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: color.withValues(alpha: .18),
      foregroundImage: photoUrl.startsWith('https://') ? NetworkImage(photoUrl) : null,
      child: Text(initial, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size * .42)),
    );
  }
}

/// Coloured amount: green when positive (owed to you), rose when negative.
class SignedAmount extends StatelessWidget {
  const SignedAmount(this.text, this.value, {super.key, this.style});
  final String text;
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final fin = context.fin;
    final c = value > 0 ? fin.income : (value < 0 ? fin.expense : fin.muted);
    return Text(text, style: (style ?? const TextStyle()).copyWith(color: c, fontWeight: FontWeight.w800));
  }
}
