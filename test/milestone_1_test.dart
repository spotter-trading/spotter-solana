import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/wakelock_service.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/domain/models/trading_day.dart';
import 'package:spotter/domain/models/trading_session.dart';
import 'package:spotter/main.dart';

class MutableClock implements Clock {
  MutableClock(this._current);

  DateTime _current;

  @override
  DateTime now() => _current;

  void advance(Duration duration) {
    _current = _current.add(duration);
  }

  void setTo(DateTime value) {
    _current = value;
  }
}

class FakeWakelockService implements WakelockService {
  bool isEnabled = false;

  @override
  Future<void> enable() async {
    isEnabled = true;
  }

  @override
  Future<void> disable() async {
    isEnabled = false;
  }
}

void main() {
  group('Milestone 1 Domain & Drift Repository Unit Tests', () {
    late AppDatabase db;
    late MutableClock clock;
    late DriftRulesRepository rulesRepo;
    late DriftDaySessionRepository daySessionRepo;

    setUp(() {
      db = AppDatabase.inMemory();
      clock = MutableClock(DateTime(2026, 11, 10, 9, 0));
      rulesRepo = DriftRulesRepository(db: db, clock: clock);
      daySessionRepo = DriftDaySessionRepository(db: db, clock: clock);
    });

    tearDown(() async {
      await db.close();
    });

    test('Creates, reorders, pauses, resumes, and archives rules', () async {
      final TradingRule r1 = await rulesRepo.createRule(
        text: 'Stop after two losses before 10:30 AM.',
        reason: 'Opening chop.',
      );
      final TradingRule r2 = await rulesRepo.createRule(
        text: 'Maximum 2 MNQ contracts.',
      );
      final TradingRule r3 = await rulesRepo.createRule(
        text: 'Never move an initial stop.',
      );

      List<TradingRule> active = await rulesRepo.getAllRules();
      expect(
        active.map((TradingRule r) => r.id).toList(),
        <String>[r1.id, r2.id, r3.id],
      );

      // Reorder: r3, r1, r2
      await rulesRepo.reorderRules(<String>[r3.id, r1.id, r2.id]);
      active = await rulesRepo.getAllRules();
      expect(
        active.map((TradingRule r) => r.id).toList(),
        <String>[r3.id, r1.id, r2.id],
      );

      // Pause r2
      await rulesRepo.setRuleStatus(id: r2.id, status: RuleStatus.paused);
      final List<TradingRule> activeOnly =
          await rulesRepo.watchRulesByStatus(RuleStatus.active).first;
      final List<TradingRule> pausedOnly =
          await rulesRepo.watchRulesByStatus(RuleStatus.paused).first;
      expect(
        activeOnly.map((TradingRule r) => r.id).toList(),
        <String>[r3.id, r1.id],
      );
      expect(pausedOnly.map((TradingRule r) => r.id).toList(), <String>[r2.id]);

      // Archive r1
      await rulesRepo.setRuleStatus(id: r1.id, status: RuleStatus.archived);
      final List<TradingRule> archivedOnly =
          await rulesRepo.watchRulesByStatus(RuleStatus.archived).first;
      expect(
        archivedOnly.map((TradingRule r) => r.id).toList(),
        <String>[r1.id],
      );
    });

    test(
      'Focus rule carries forward to a new day only if still active, and editing a rule later never rewrites past days',
      () async {
        // Day 1: Nov 10, 2026
        final TradingRule r1 = await rulesRepo.createRule(
          text: 'Max 2 losses before 10:30.',
          reason: 'Original reason.',
        );
        final TradingRule r2 = await rulesRepo.createRule(
          text: 'Never add to a loser.',
        );

        final TradingDay day1 = await daySessionRepo.ensureToday();
        expect(day1.dateKey, '2026-11-10');
        expect(day1.focusRuleId, isNull);

        await daySessionRepo.setFocusRule(dayId: day1.id, ruleId: r1.id);
        TradingDay? updatedDay1 = await daySessionRepo.getDayById(day1.id);
        expect(updatedDay1?.focusRuleId, r1.id);
        expect(updatedDay1?.focusRuleTextSnapshot, 'Max 2 losses before 10:30.');

        // Edit r1 on Day 1 while Day 1 is still open -> updates Day 1 snapshot
        await rulesRepo.updateRule(
          id: r1.id,
          text: 'Stop after two losses before 10:30 AM.',
          reason: 'Updated on Day 1.',
        );
        updatedDay1 = await daySessionRepo.getDayById(day1.id);
        expect(
          updatedDay1?.focusRuleTextSnapshot,
          'Stop after two losses before 10:30 AM.',
        );
        expect(updatedDay1?.focusRuleReasonSnapshot, 'Updated on Day 1.');

        // Roll clock to Day 2: Nov 11, 2026
        clock.setTo(DateTime(2026, 11, 11, 8, 45));
        final TradingDay day2 = await daySessionRepo.ensureToday();
        expect(day2.dateKey, '2026-11-11');
        expect(day2.focusRuleId, r1.id);
        expect(
          day2.focusRuleTextSnapshot,
          'Stop after two losses before 10:30 AM.',
        );

        // Edit r1 on Day 2 -> Day 2 snapshot updates, but Day 1 snapshot is NEVER rewritten
        await rulesRepo.updateRule(
          id: r1.id,
          text: 'Hard stop after 2 morning losses.',
          reason: 'Updated on Day 2.',
        );
        final TradingDay? day1AfterEdit =
            await daySessionRepo.getDayById(day1.id);
        final TradingDay? day2AfterEdit =
            await daySessionRepo.getDayById(day2.id);

        expect(
          day1AfterEdit?.focusRuleTextSnapshot,
          'Stop after two losses before 10:30 AM.',
        );
        expect(day1AfterEdit?.focusRuleReasonSnapshot, 'Updated on Day 1.');
        expect(
          day2AfterEdit?.focusRuleTextSnapshot,
          'Hard stop after 2 morning losses.',
        );

        // Set r2 as focus on Day 2, then pause r2 before Day 3
        await daySessionRepo.setFocusRule(dayId: day2.id, ruleId: r2.id);
        await rulesRepo.setRuleStatus(id: r2.id, status: RuleStatus.paused);

        // Pausing r2 on Day 2 while Day 2 is open clears Day 2's focus
        final TradingDay? day2AfterPause =
            await daySessionRepo.getDayById(day2.id);
        expect(day2AfterPause?.focusRuleId, isNull);

        // Even if a prior day had a focus rule that was later archived, Day 3 starts with no focus
        await daySessionRepo.setFocusRule(dayId: day2.id, ruleId: r1.id);
        clock.setTo(DateTime(2026, 11, 12, 8, 30));
        await rulesRepo.setRuleStatus(id: r1.id, status: RuleStatus.archived);
        final TradingDay day3 = await daySessionRepo.ensureToday();
        expect(day3.dateKey, '2026-11-12');
        expect(day3.focusRuleId, isNull);
      },
    );

    test(
      'Session belongs to the day it started on even past midnight and derives elapsed time from started_at',
      () async {
        clock.setTo(DateTime(2026, 11, 10, 23, 45));
        final TradingDay day1 = await daySessionRepo.ensureToday();
        final TradingSession session = await daySessionRepo.startSession();

        expect(session.dayId, day1.id);
        expect(session.isActive, isTrue);
        expect(session.formatElapsed(clock.now()), '0m');

        // Advance past midnight into Nov 11
        clock.advance(const Duration(minutes: 45)); // 00:30 on Nov 11
        final TradingSession? active = await daySessionRepo.getActiveSession();
        expect(active, isNotNull);
        expect(active!.id, session.id);
        expect(active.dayId, day1.id); // Still belongs to Nov 10
        expect(active.formatElapsed(clock.now()), '45m');

        // Advance another 35 minutes (total 1h 20m) and end session
        clock.advance(const Duration(minutes: 35));
        final TradingSession ended =
            await daySessionRepo.endSession(session.id);
        expect(ended.isActive, isFalse);
        expect(ended.formatElapsed(clock.now()), '1h 20m');
        expect(await daySessionRepo.getActiveSession(), isNull);
      },
    );
  });

  group('Milestone 1 Widget Flows', () {
    testWidgets(
      'First-run inspiration -> add rule -> focus selection -> start session -> end session',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390 * 3.0, 844 * 3.0);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final AppDatabase db = AppDatabase.inMemory();
        final MutableClock clock = MutableClock(DateTime(2026, 11, 10, 9, 15));
        final FakeWakelockService wakelock = FakeWakelockService();

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              wakelockServiceProvider.overrideWithValue(wakelock),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        // 1. First run screen
        expect(find.text('Write your first rules'), findsOneWidget);
        expect(
          find.text('Stop after two losses in the first hour.'),
          findsOneWidget,
        );

        // Tap first inspiration card to open pre-filled RuleEditorSheet
        await tester.tap(find.byKey(const Key('inspiration_card_0')));
        await tester.pumpAndSettle();
        expect(find.text('New rule'), findsOneWidget);

        // Save the rule
        await tester.tap(find.byKey(const Key('save_rule_button')));
        await tester.pumpAndSettle();

        // Now on TodayRulesScreen with 1 active rule
        expect(find.text('Tuesday, Nov 10'), findsOneWidget);
        expect(
          find.text('Stop after two losses in the first hour.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('start_session_button')), findsOneWidget);

        // Set as today's focus rule
        await tester.tap(find.text('Focus today'));
        await tester.pumpAndSettle();
        expect(find.text('TODAY’S FOCUS'), findsOneWidget);

        // Start session
        expect(wakelock.isEnabled, isFalse);
        await tester.tap(find.byKey(const Key('start_session_button')));
        await tester.pumpAndSettle();

        // Verify SessionModeScreen is active, wakelock enabled, and one-tap mic button is present in Milestone 2
        expect(wakelock.isEnabled, isTrue);
        expect(find.text('SESSION · 0m'), findsOneWidget);
        expect(find.text('TODAY’S FOCUS'), findsOneWidget);
        expect(
          find.text('Stop after two losses in the first hour.'),
          findsOneWidget,
        );
        expect(find.text('Tap to speak'), findsOneWidget);

        // End session -> navigates to Daily Close in Milestone 3
        await tester.tap(find.byKey(const Key('end_session_button')));
        await tester.pumpAndSettle();
        expect(wakelock.isEnabled, isFalse);
        expect(
          find.byKey(const Key('confirm_close_day_button')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('daily_close_back_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('start_session_button')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );

    testWidgets(
      'Relaunching app with an unfinished session automatically resumes Session Mode with elapsed time',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390 * 3.0, 844 * 3.0);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final AppDatabase db = AppDatabase.inMemory();
        final MutableClock clock = MutableClock(DateTime(2026, 11, 10, 9, 30));
        final FakeWakelockService wakelock = FakeWakelockService();

        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository daySessionRepo =
            DriftDaySessionRepository(db: db, clock: clock);

        final TradingRule rule = await rulesRepo.createRule(
          text: 'Never move an initial stop.',
        );
        final TradingDay today = await daySessionRepo.ensureToday();
        await daySessionRepo.setFocusRule(dayId: today.id, ruleId: rule.id);
        await daySessionRepo.startSession();

        // Simulate 1h 18m passing while app was killed
        clock.advance(const Duration(hours: 1, minutes: 18));

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              wakelockServiceProvider.overrideWithValue(wakelock),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Automatically lands on SessionModeScreen with derived timer
        expect(find.text('SESSION · 1h 18m'), findsOneWidget);
        expect(find.text('Never move an initial stop.'), findsOneWidget);
        expect(wakelock.isEnabled, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );

    testWidgets(
      'Shows gentle one-time notice when more than 7 active rules are added without blocking',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390 * 3.0, 844 * 3.0);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final AppDatabase db = AppDatabase.inMemory();
        final MutableClock clock = MutableClock(DateTime(2026, 11, 10, 9, 0));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);

        for (int i = 1; i <= 8; i++) {
          await rulesRepo.createRule(text: 'Rule number $i');
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('seven_rules_gentle_notice')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('dismiss_seven_rules_notice_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('seven_rules_gentle_notice')),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
