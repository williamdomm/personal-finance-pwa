import 'package:go_router/go_router.dart';

import '../ui/activity/widgets/activity_screen.dart';
import '../ui/groups/widgets/group_detail_screen.dart';
import '../ui/groups/widgets/groups_screen.dart';
import '../ui/home/widgets/home_screen.dart';
import '../ui/insights/widgets/insights_screen.dart';
import '../ui/settings/widgets/settings_screen.dart';
import '../ui/shell/widgets/app_shell.dart';
import '../ui/plans/widgets/plans_screens.dart';
import 'routes.dart';

/// Four tabs in a stateful shell (each keeps its scroll position). Sheets are modal
/// routes on top, so system back closes them first.
GoRouter buildRouter() => GoRouter(
      initialLocation: Routes.home,
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(shell: shell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen())]),
            StatefulShellBranch(routes: [GoRoute(path: Routes.activity, builder: (_, _) => const ActivityScreen())]),
            StatefulShellBranch(routes: [GoRoute(path: Routes.insights, builder: (_, _) => const InsightsScreen())]),
            StatefulShellBranch(routes: [GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen())]),
          ],
        ),
        // Full-screen pages pushed above the tabs (system back pops them first).
        GoRoute(path: Routes.recurring, builder: (_, _) => const RecurringScreen()),
        GoRoute(path: Routes.debts, builder: (_, _) => const DebtsScreen()),
        GoRoute(path: Routes.goals, builder: (_, _) => const GoalsScreen()),
        GoRoute(
          path: Routes.groups,
          builder: (_, _) => const GroupsScreen(),
          routes: [GoRoute(path: ':id', builder: (_, state) => GroupDetailScreen(groupId: state.pathParameters['id']!))],
        ),
      ],
    );
