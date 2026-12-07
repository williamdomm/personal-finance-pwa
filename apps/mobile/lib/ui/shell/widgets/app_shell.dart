import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../view_models/shell_view_model.dart';

/// Moves the app to the background instead of closing it (FR-093).
const _appChannel = MethodChannel('io.github.williamdomm.personalfinance/app');

/// Scaffold around the four tabs: docked bottom bar with a square "+" (hold for voice)
/// and the back contract: close sheet → Home → minimise.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _onBack() {
    if (shell.currentIndex != 0) {
      shell.goBranch(0);
    } else {
      _appChannel.invokeMethod<void>('minimize').catchError((_) => SystemNavigator.pop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ShellViewModel>();
    final onCalendar = shell.currentIndex == 1 && vm.activityView == ActivityView.calendar;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: SafeArea(bottom: false, child: shell),
        bottomNavigationBar: _BottomBar(
          index: shell.currentIndex,
          onTap: (i) {
            HapticFeedback.selectionClick();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          onAdd: () => openAddSheet(context, date: vm.addDate(onCalendar)),
          onVoice: () => openAddSheet(context, voice: true, date: vm.addDate(onCalendar)),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap, required this.onAdd, required this.onVoice});
  final int index;
  final ValueChanged<int> onTap;

  /// Tap "+": add sheet. Hold "+": voice input straight away.
  final VoidCallback onAdd;
  final VoidCallback onVoice;

  @override
  Widget build(BuildContext context) {
    final l = context.l, fin = context.fin;
    final items = [
      (HugeIcons.strokeRoundedHome09, l.navHome),
      (HugeIcons.strokeRoundedInvoice03, l.navActivity),
      (HugeIcons.strokeRoundedPieChart, l.navInsights),
      (HugeIcons.strokeRoundedSettings02, l.navSettings),
    ];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = context.colors.onSurface;
    Widget tab(int i) {
      final (icon, label) = items[i];
      final sel = i == index;
      return Expanded(
        child: InkResponse(
          onTap: () => onTap(i),
          radius: 40,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Selected tab: filled icon on a tinted pill that grows in.
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: sel ? 58 : 40,
              height: 32,
              decoration: BoxDecoration(
                color: sel ? context.colors.primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 220),
                scale: sel ? 1.06 : 1,
                // Hugeicons (stroke rounded); the selected tab gets a bolder stroke.
                child: HugeIcon(icon: icon, color: sel ? context.colors.primary : fin.muted, size: 24, strokeWidth: sel ? 2.1 : 1.6),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? text : fin.muted),
            ),
          ]),
        ),
      );
    }

    final bottom = MediaQuery.paddingOf(context).bottom;
    final bar = context.colors.surfaceContainerLowest;
    // Docked bar: full width, solid, hairline on top, fills the gesture area; square "+" in the middle.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bar,
        border: Border(top: BorderSide(color: fin.line)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .30 : .06), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: 70,
          child: Row(children: [
            tab(0),
            tab(1),
            Semantics(
              button: true,
              label: l.qTitle,
              onLongPressHint: l.qVoice,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onAdd();
                },
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  onVoice();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: fin.hero,
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: [BoxShadow(color: const Color(0xFF6D5DFC).withValues(alpha: .40), blurRadius: 14, offset: const Offset(0, 6))],
                    ),
                    child: const Center(child: HugeIcon(icon: HugeIcons.strokeRoundedAdd01, color: Colors.white, size: 28, strokeWidth: 2.4)),
                  ),
                ),
              ),
            ),
            tab(2),
            tab(3),
          ]),
        ),
      ),
    );
  }
}

/// Keeps [ThemePref.auto] in sync with the clock while the app is open.
ThemeMode themeModeOf(ThemePref p) => switch (p) {
      ThemePref.light => ThemeMode.light,
      ThemePref.dark => ThemeMode.dark,
      ThemePref.auto => DateTime.now().hour >= 18 || DateTime.now().hour < 6 ? ThemeMode.dark : ThemeMode.light,
    };
