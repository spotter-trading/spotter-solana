import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/models/trading_session.dart';
import '../../features/close/daily_close_screen.dart';
import '../../features/rules/archived_rules_screen.dart';
import '../../features/rules/today_rules_screen.dart';
import '../../features/session/session_mode_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/timeline/day_detail_screen.dart';
import '../providers/app_providers.dart';

/// Bridges Riverpod's [activeSessionProvider] to [GoRouter.refreshListenable]
/// so an unfinished session is automatically resumed on app launch.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AsyncValue<TradingSession?>>(
      activeSessionProvider,
      (AsyncValue<TradingSession?>? previous, AsyncValue<TradingSession?> next) {
        final String? prevId = previous?.valueOrNull?.id;
        final String? nextId = next.valueOrNull?.id;
        if (prevId != nextId) {
          notifyListeners();
        }
      },
    );
  }
}

final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((Ref ref) {
  final _RouterRefreshNotifier refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  bool didAutoResumeInitialSession = false;

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (BuildContext context, GoRouterState state) {
      final AsyncValue<TradingSession?> sessionAsync =
          ref.read(activeSessionProvider);
      if (!sessionAsync.hasValue) {
        return null;
      }
      final TradingSession? activeSession = sessionAsync.value;
      if (!didAutoResumeInitialSession && activeSession != null) {
        didAutoResumeInitialSession = true;
        if (state.matchedLocation == '/') {
          return '/session';
        }
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            const TodayRulesScreen(),
      ),
      GoRoute(
        path: '/session',
        builder: (BuildContext context, GoRouterState state) =>
            const SessionModeScreen(),
      ),
      GoRoute(
        path: '/archived',
        builder: (BuildContext context, GoRouterState state) =>
            const ArchivedRulesScreen(),
      ),
      GoRoute(
        path: '/close/:dayId',
        builder: (BuildContext context, GoRouterState state) {
          final String dayId = state.pathParameters['dayId']!;
          return DailyCloseScreen(dayId: dayId);
        },
      ),
      GoRoute(
        path: '/day/:dayId',
        builder: (BuildContext context, GoRouterState state) {
          final String dayId = state.pathParameters['dayId']!;
          return DayDetailScreen(dayId: dayId);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsScreen(),
      ),
    ],
  );
});
