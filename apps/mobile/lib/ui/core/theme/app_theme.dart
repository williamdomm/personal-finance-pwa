import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

/// Finance-specific colours that Material's ColorScheme has no slot for
/// (meta/design/design-tokens.md).
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.incomeSoft,
    required this.expense,
    required this.expenseSoft,
    required this.transfer,
    required this.warning,
    required this.hero,
    required this.balanceCard,
    required this.card2,
    required this.muted,
    required this.line,
  });

  final Color income, incomeSoft, expense, expenseSoft, transfer, warning, card2, muted, line;
  final Gradient hero;

  /// The Home balance card: a black card in light mode, the brand gradient in dark mode.
  final Gradient balanceCard;

  static const light = FinanceColors(
    income: Color(0xFF059669),
    incomeSoft: Color(0xFFE7F8F1),
    expense: Color(0xFFE11D48),
    expenseSoft: Color(0xFFFDECEF),
    transfer: Color(0xFF3B82F6),
    warning: Color(0xFFF59E0B),
    card2: Color(0xFFF7F7FB),
    muted: Color(0xFF5B6678),
    line: Color(0xFFE6E9F0),
    hero: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF5B4CF5), Color(0xFF8B5CF6), Color(0xFFD946EF)],
      stops: [0, .55, 1.1],
    ),
    balanceCard: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0B0D12), Color(0xFF1D2130), Color(0xFF2B2F42)],
      stops: [0, .6, 1],
    ),
  );

  static const dark = FinanceColors(
    income: Color(0xFF34D399),
    incomeSoft: Color(0xFF0F2C24),
    expense: Color(0xFFFB7185),
    expenseSoft: Color(0xFF34161E),
    transfer: Color(0xFF3B82F6),
    warning: Color(0xFFF59E0B),
    card2: Color(0xFF1B1F2D),
    muted: Color(0xFF94A3B8),
    line: Color(0xFF242A3A),
    hero: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF4636D8), Color(0xFF7C3AED), Color(0xFFC026D3)],
      stops: [0, .55, 1.1],
    ),
    balanceCard: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF4636D8), Color(0xFF7C3AED), Color(0xFFC026D3)],
      stops: [0, .55, 1.1],
    ),
  );

  @override
  FinanceColors copyWith() => this;

  @override
  FinanceColors lerp(FinanceColors? other, double t) => t < .5 || other == null ? this : other;
}

extension FinanceTheme on BuildContext {
  FinanceColors get fin => Theme.of(this).extension<FinanceColors>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Card radius 22, controls 14 (design tokens).
const kRadius = 22.0;
const kControlRadius = 14.0;

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final fin = dark ? FinanceColors.dark : FinanceColors.light;
  final scheme = ColorScheme(
    brightness: b,
    primary: dark ? const Color(0xFF8B7DFF) : const Color(0xFF6D5DFC),
    onPrimary: Colors.white,
    primaryContainer: dark ? const Color(0xFF262150) : const Color(0xFFEFECFF),
    onPrimaryContainer: dark ? const Color(0xFFE0DBFF) : const Color(0xFF2A1F9E),
    secondary: dark ? const Color(0xFFB18CFF) : const Color(0xFF9B5CF6),
    onSecondary: Colors.white,
    error: fin.expense,
    onError: Colors.white,
    surface: dark ? const Color(0xFF0B0D14) : const Color(0xFFF4F5FA),
    onSurface: dark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
    onSurfaceVariant: fin.muted,
    surfaceContainerLowest: dark ? const Color(0xFF151823) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF151823) : Colors.white,
    surfaceContainer: fin.card2,
    surfaceContainerHigh: fin.card2,
    surfaceContainerHighest: fin.card2,
    outline: fin.line,
    outlineVariant: fin.line,
  );
  const font = 'PlusJakartaSans';
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: font, brightness: b);
  final t = base.textTheme;
  return base.copyWith(
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: fin.line),
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.primaryContainer,
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    scaffoldBackgroundColor: scheme.surface,
    extensions: [fin],
    textTheme: t.copyWith(
      displaySmall: t.displaySmall?.copyWith(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.5),
      titleMedium: t.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: fin.muted),
      labelSmall: t.labelSmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .9, color: fin.muted),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      showDragHandle: true,
      dragHandleColor: fin.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fin.card2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(kControlRadius), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(kControlRadius), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(kControlRadius), borderSide: BorderSide(color: scheme.primary, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kControlRadius)),
        textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: fin.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kControlRadius)),
        textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
      contentTextStyle: TextStyle(fontFamily: font, color: dark ? const Color(0xFF0F172A) : Colors.white, fontWeight: FontWeight.w600),
      actionTextColor: scheme.primary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.primary : null),
    ),
    dividerTheme: DividerThemeData(color: fin.line, space: 1, thickness: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
