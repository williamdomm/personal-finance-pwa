import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../add_transaction/widgets/add_sheets.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../view_models/shell_view_model.dart';

/// Moves the app to the background instead of closing it (FR-093).
const _appChannel = MethodChannel('io.github.williamdomm.personalfinance/app');

/// Scaffold around the four tabs: floating bottom bar with a raised "+", the draggable
/// bubble, and the back contract: close sheet → Home → minimise.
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
        extendBody: true,
        body: Stack(children: [
          SafeArea(bottom: false, child: shell),
          if (vm.bubbleEnabled) _AddBubble(date: vm.addDate(onCalendar)),
        ]),
        bottomNavigationBar: _BottomBar(
          index: shell.currentIndex,
          onTap: (i) {
            HapticFeedback.selectionClick();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          onAdd: () => openAddSheet(context, date: vm.addDate(onCalendar)),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap, required this.onAdd});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l = context.l, fin = context.fin;
    final items = [
      (Icons.home_rounded, Icons.home_outlined, l.navHome),
      (Icons.receipt_long_rounded, Icons.receipt_long_outlined, l.navActivity),
      (Icons.pie_chart_rounded, Icons.pie_chart_outline_rounded, l.navInsights),
      (Icons.tune_rounded, Icons.tune_rounded, l.navSettings),
    ];
    Widget tab(int i) {
      final (on, off, label) = items[i];
      final sel = i == index;
      final c = sel ? context.colors.primary : fin.muted;
      return Expanded(
        child: InkResponse(
          onTap: () => onTap(i),
          radius: 36,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(sel ? on : off, color: c, size: 24),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c)),
          ]),
        ),
      );
    }

    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 10 + bottom),
      child: SizedBox(
        height: 68,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          Container(
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerLowest.withValues(alpha: .96),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .10), blurRadius: 30, offset: const Offset(0, 10))],
            ),
            child: Row(children: [tab(0), tab(1), const SizedBox(width: 72), tab(2), tab(3)]),
          ),
          Positioned(
            top: -14,
            child: Semantics(
              button: true,
              label: l.qTitle,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onAdd();
                },
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: fin.hero,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: const Color(0xFF6D5DFC).withValues(alpha: .45), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Floating "+" bubble (FR-092): drag anywhere, snaps to the nearest side 14 px from the
/// edge (outside Android's back-swipe zone), dimmed to 40 % unless touched; tap = add,
/// hold = voice. Position is remembered.
class _AddBubble extends StatefulWidget {
  const _AddBubble({this.date});
  final String? date;

  @override
  State<_AddBubble> createState() => _AddBubbleState();
}

class _AddBubbleState extends State<_AddBubble> {
  static const size = 56.0, edge = 14.0;
  Offset? _drag;
  bool _active = false;
  Timer? _hold;
  bool _held = false;

  ({double top, double bottom}) _bounds(Size s, EdgeInsets pad) => (top: pad.top + 90, bottom: s.height - pad.bottom - size - 110);

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.read<ShellViewModel>();
    final media = MediaQuery.of(context);
    final s = media.size;
    final b = _bounds(s, media.padding);
    final pos = vm.bubblePos;
    final rest = Offset(pos.right ? s.width - size - edge : edge, (pos.y * s.height).clamp(b.top, b.bottom));
    final o = _drag ?? rest;

    return AnimatedPositioned(
      duration: _drag == null ? const Duration(milliseconds: 260) : Duration.zero,
      curve: Curves.easeOutBack,
      left: o.dx,
      top: o.dy,
      child: GestureDetector(
        onTapDown: (_) {
          setState(() => _active = true);
          _held = false;
          _hold = Timer(const Duration(milliseconds: 450), () {
            _held = true;
            HapticFeedback.mediumImpact();
            setState(() => _active = false);
            openAddSheet(context, voice: true, date: widget.date);
          });
        },
        onTapUp: (_) {
          _hold?.cancel();
          setState(() => _active = false);
          if (!_held) openAddSheet(context, date: widget.date);
        },
        onTapCancel: () {
          _hold?.cancel();
          setState(() => _active = false);
        },
        onPanStart: (_) {
          _hold?.cancel();
          setState(() {
            _active = true;
            _drag = o;
          });
        },
        onPanUpdate: (d) => setState(() => _drag = _drag! + d.delta),
        onPanEnd: (_) {
          final c = _drag!;
          final right = c.dx + size / 2 > s.width / 2;
          final y = c.dy.clamp(b.top, b.bottom) / s.height;
          HapticFeedback.selectionClick();
          vm.moveBubble(BubblePos(right, y));
          setState(() {
            _drag = null;
            _active = false;
          });
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: _active ? 1 : .4,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 150),
            scale: _active ? 1.08 : 1,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [context.colors.primary, context.colors.secondary]),
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: context.colors.primary.withValues(alpha: .45), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 30),
            ),
          ),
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
