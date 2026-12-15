import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/app_lock_service.dart';
import 'package:spotter/core/services/app_preferences_service.dart';
import 'package:spotter/core/services/data_portability_service.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_notes_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/journal_note.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/domain/models/trading_day.dart';
import 'package:spotter/domain/services/patterns_calculator.dart';
import 'package:spotter/main.dart';

final class _MutableClock implements Clock {
  _MutableClock(this._now);
  DateTime _now;

  void setNow(DateTime value) => _now = value;

  @override
  DateTime now() => _now;
}

final class _FakeAppLockService implements AppLockService {
  int authCalls = 0;

  @override
  Future<bool> isDeviceSupported() async => true;

  @override
  Future<bool> authenticate({required String reason}) async {
    authCalls++;
    return true;
  }
}

void main() {
  group('Phase 4 v1.1 Features', () {
    test(
      'PatternsCalculator.buildPreSessionBriefing formats focus rule count and top recent sign',
      () {
        final DateTime now = DateTime(2026, 11, 29, 9, 0);
        final TradingRule focusRule = TradingRule(
          id: 'r1',
          text: 'Stop after two losses.',
          status: RuleStatus.active,
          sortOrder: 0,
          createdAt: now,
          updatedAt: now,
        );

        DaySummary closedDay(String id, String dateKey, DayRuleOutcome outcome,
            {bool withSign = false}) {
          return DaySummary(
            day: TradingDay(
              id: id,
              dateKey: dateKey,
              status: TradingDayStatus.closed,
              closedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
            results: <DayRuleResult>[
              DayRuleResult(
                id: 'res_$id',
                dayId: id,
                ruleId: focusRule.id,
                ruleTextSnapshot: focusRule.text,
                outcome: outcome,
                createdAt: now,
                updatedAt: now,
              ),
            ],
            notes: withSign
                ? <JournalNote>[
                    JournalNote(
                      id: 'n_$id',
                      dayId: id,
                      moment: NoteMoment.during,
                      inputKind: NoteInputKind.voice,
                      processingState: NoteProcessingState.done,
                      transcript: 'Doubled my size.',
                      signs: <NoteSignDetection>[
                        NoteSignDetection(
                          id: 's_$id',
                          noteId: 'n_$id',
                          sign: EarlyWarningSign.sizingUp,
                          supportingQuote: 'Doubled my size',
                          confirmationStatus: ConfirmationStatus.confirmed,
                          createdAt: now,
                          updatedAt: now,
                        ),
                      ],
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ]
                : const <JournalNote>[],
          );
        }

        final report = PatternsCalculator.compute(
          allDays: <DaySummary>[
            closedDay('d1', '2026-11-26', DayRuleOutcome.kept),
            closedDay('d2', '2026-11-27', DayRuleOutcome.kept, withSign: true),
            closedDay('d3', '2026-11-28', DayRuleOutcome.broken, withSign: true),
          ],
          allRules: <TradingRule>[focusRule],
          referenceNow: now,
        );

        final String? briefing = PatternsCalculator.buildPreSessionBriefing(
          report: report,
          focusRuleId: focusRule.id,
        );
        expect(
          briefing,
          'Focus rule kept 2 of 3 days \u00B7 Watch for: Sizing up (2\u00D7 in 14d)',
        );
      },
    );

    test(
      'pruneExpiredAudio removes old done audio while keeping recent and queued audio',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);
        final _MutableClock clock = _MutableClock(DateTime(2026, 11, 1, 10, 0));
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        final Directory tempDir =
            await Directory.systemTemp.createTemp('spotter_retention_test_');
        addTearDown(() async {
          if (tempDir.existsSync()) await tempDir.delete(recursive: true);
        });

        final File oldDoneFile = File('${tempDir.path}/old_done.m4a')
          ..writeAsBytesSync(<int>[1, 2, 3]);
        final File oldQueuedFile = File('${tempDir.path}/old_queued.m4a')
          ..writeAsBytesSync(<int>[4, 5, 6]);
        final File recentDoneFile = File('${tempDir.path}/recent_done.m4a')
          ..writeAsBytesSync(<int>[7, 8, 9]);

        final day1 = await dayRepo.ensureToday();
        final oldDone = await notesRepo.startVoiceRecordingNote(
          dayId: day1.id,
          moment: NoteMoment.during,
          audioFilePath: oldDoneFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: oldDone.id,
          durationMs: 3000,
        );
        await notesRepo.saveNoteInterpretation(
          noteId: oldDone.id,
          interpretation: const GeminiNoteInterpretation(
            transcript: 'Old done transcript.',
            summary: 'Old summary.',
            ruleMentions: <ValidatedRuleMentionCandidate>[],
            signs: <ValidatedSignCandidate>[],
          ),
          ruleTextById: const <String, String>{},
        );

        final oldQueued = await notesRepo.startVoiceRecordingNote(
          dayId: day1.id,
          moment: NoteMoment.during,
          audioFilePath: oldQueuedFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: oldQueued.id,
          durationMs: 3000,
        );

        // Move clock forward 20 days -> create a recent done note
        clock.setNow(DateTime(2026, 11, 21, 10, 0));
        final day2 = await dayRepo.ensureToday();
        final recentDone = await notesRepo.startVoiceRecordingNote(
          dayId: day2.id,
          moment: NoteMoment.during,
          audioFilePath: recentDoneFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: recentDone.id,
          durationMs: 3000,
        );
        await notesRepo.saveNoteInterpretation(
          noteId: recentDone.id,
          interpretation: const GeminiNoteInterpretation(
            transcript: 'Recent transcript.',
            summary: 'Recent summary.',
            ruleMentions: <ValidatedRuleMentionCandidate>[],
            signs: <ValidatedSignCandidate>[],
          ),
          ruleTextById: const <String, String>{},
        );

        // Advance 2 more days (old notes are 22d old; recent note is 2d old)
        clock.setNow(DateTime(2026, 11, 23, 10, 0));
        final int pruned = await notesRepo.pruneExpiredAudio(retentionDays: 7);

        expect(pruned, 1);
        expect(oldDoneFile.existsSync(), isFalse);
        expect(oldQueuedFile.existsSync(), isTrue);
        expect(recentDoneFile.existsSync(), isTrue);
        expect((await notesRepo.getNoteById(oldDone.id))?.transcript,
            'Old done transcript.');
      },
    );

    test(
      'DataPortabilityService exports Markdown and round-trips full JSON backup/restore',
      () async {
        final AppDatabase sourceDb = AppDatabase.inMemory();
        final AppDatabase targetDb = AppDatabase.inMemory();
        addTearDown(sourceDb.close);
        addTearDown(targetDb.close);

        final _MutableClock clock = _MutableClock(DateTime(2026, 11, 29, 10, 0));
        final sourceRules = DriftRulesRepository(db: sourceDb, clock: clock);
        final sourceDays = DriftDaySessionRepository(db: sourceDb, clock: clock);
        final sourceNotes = DriftNotesRepository(db: sourceDb, clock: clock);
        final sourcePortability = DataPortabilityService(
          db: sourceDb,
          rulesRepo: sourceRules,
          daySessionRepo: sourceDays,
          notesRepo: sourceNotes,
          clock: clock,
        );

        final rule = await sourceRules.createRule(
          text: 'Never widen a stop.',
          reason: 'Protects downside.',
        );
        final day = await sourceDays.ensureToday();
        await sourceDays.setFocusRule(dayId: day.id, ruleId: rule.id);
        await sourceNotes.createTextNote(
          dayId: day.id,
          moment: NoteMoment.before,
          transcript: 'Calm and ready for the open.',
          processWithAi: false,
        );
        await sourceDays.closeDay(
          dayId: day.id,
          ruleOutcomes: <ProposedDayRuleOutcome>[
            ProposedDayRuleOutcome(
              ruleId: rule.id,
              ruleTextSnapshot: rule.text,
              outcome: DayRuleOutcome.kept,
            ),
          ],
        );

        final String markdown = await sourcePortability.exportMarkdown();
        expect(markdown, contains('# Spotter Trading Journal Export'));
        expect(markdown, contains('Never widen a stop.'));
        expect(markdown, contains('Calm and ready for the open.'));

        final String backupJson = await sourcePortability.exportBackupJson();

        final targetRules = DriftRulesRepository(db: targetDb, clock: clock);
        final targetDays = DriftDaySessionRepository(db: targetDb, clock: clock);
        final targetNotes = DriftNotesRepository(db: targetDb, clock: clock);
        final targetPortability = DataPortabilityService(
          db: targetDb,
          rulesRepo: targetRules,
          daySessionRepo: targetDays,
          notesRepo: targetNotes,
          clock: clock,
        );

        final summary = await targetPortability.importBackupJson(backupJson);
        expect(summary.rulesCount, 1);
        expect(summary.daysCount, 1);
        expect(summary.notesCount, 1);

        final restoredRules = await targetRules.getAllRules();
        expect(restoredRules.single.text, 'Never widen a stop.');
        final restoredNotes = await targetNotes.getAllNotes();
        expect(restoredNotes.single.transcript, 'Calm and ready for the open.');
      },
    );

    testWidgets(
      'App lock overlay engages when enabled and unlocks via AppLockService',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _MutableClock clock = _MutableClock(DateTime(2026, 11, 29, 9, 30));
        final DriftAppPreferencesService prefs =
            DriftAppPreferencesService(db: db, clock: clock);
        final _FakeAppLockService lockService = _FakeAppLockService();

        await tester.runAsync(() => prefs.setAppLockEnabled(true));

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              appLockServiceProvider.overrideWithValue(lockService),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_lock_overlay')), findsOneWidget);

        await tester.tap(find.byKey(const Key('unlock_spotter_button')));
        await tester.pumpAndSettle();

        expect(lockService.authCalls, 1);
        expect(find.byKey(const Key('app_lock_overlay')), findsNothing);

        // Backgrounding and returning re-locks the app automatically
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app_lock_overlay')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
