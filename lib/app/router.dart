import 'package:go_router/go_router.dart';

import '../features/device/presentation/calibration_screen.dart';
import '../features/device/presentation/device_screen.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/presentation/today_screen.dart';
import '../features/profile/presentation/settings_screen.dart';
import '../features/stats/presentation/stats_screen.dart';
import 'shell_scaffold.dart';

GoRoute _tab(String path, GoRouterWidgetBuilder builder, {List<RouteBase> routes = const []}) =>
    GoRoute(path: path, builder: builder, routes: routes);

final appRouter = GoRouter(
  initialLocation: '/today',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => ShellScaffold(navigationShell: shell),
      branches: [
        StatefulShellBranch(routes: [_tab('/today', (c, s) => const TodayScreen())]),
        StatefulShellBranch(routes: [_tab('/stats', (c, s) => const StatsScreen())]),
        StatefulShellBranch(routes: [_tab('/history', (c, s) => const HistoryScreen())]),
        StatefulShellBranch(routes: [
          _tab('/device', (c, s) => const DeviceScreen(), routes: [
            GoRoute(path: 'calibrate', builder: (c, s) => const CalibrationScreen()),
          ]),
        ]),
        StatefulShellBranch(routes: [_tab('/settings', (c, s) => const SettingsScreen())]),
      ],
    ),
  ],
);
