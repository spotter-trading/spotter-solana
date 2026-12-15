import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/audio_player_service.dart';
import 'package:spotter/core/services/gemini_note_service.dart';
import 'package:spotter/core/services/note_queue_processor.dart';
import 'package:spotter/core/services/reminder_notification_service.dart';
import 'package:spotter/core/services/wakelock_service.dart';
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

final class MutableClock implements Clock {
  MutableClock(this._now);

  DateTime _now;

  void setNow(DateTime value) {
    _now = value;
  }

  void advance(Duration delta) {
    _now = _now.add(delta);
  }

  @override
  DateTime now() => _now;
}

final class FakeWakelockService implements WakelockService {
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

final class FakeConnectivityService implements NetworkConnectivityService {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

final class FakeGeminiNoteService implements GeminiNoteService {
  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    final String firstRuleId =
        activeRules.isNotEmpty ? activeRules.first.id : 'r1';
    return GeminiNoteInterpretation.parseAndValidate(
      rawJson: jsonEncode(<String, Object?>{
        'transcript': note.transcript ??
            'Took two stops on NQ and wanted to get it back.',
        'summary': 'You took two losses on NQ and felt the urge to get it back.',
        'state': 'frustrated',
        'ruleMentions': <Map<String, Object?>>[
          <String, Object?>{
            'ruleId': firstRuleId,
            'status': 'broken',
            'supportingQuote': 'Took two stops on NQ',
          },
        ],
        'signs': <Map<String, Object?>>[
          <String, Object?>{
            'sign': 'revenge_trading',
            'supportingQuote': 'wanted to get it back',
          },
        ],
      }),
      validRuleIds: activeRules.map((TradingRule r) => r.id).toSet(),
    );
  }
}

void main() {
  group('Milestone 3 Pure-Dart PatternsCalculator & Daily Close Proposals', () {
    test(
      'Computes current/longest clean-day run, ignores unclosed days, counts per-rule ratios, and counts ONLY confirmed signs',
      () {
        final DateTime t0 = DateTime(2026, 11, 10, 16, 0);
        final TradingRule r1 = TradingRule(
          id: 'rule-1',
          text: 'Stop after two losses before 10:30 AM.',
          status: RuleStatus.active,
          sortOrder: 0,
          createdAt: t0,
          updatedAt: t0,
        );
        final TradingRule r2 = TradingRule(
          id: 'rule-2',
          text: 'Never add to a losing trade.',
          status: RuleStatus.active,
          sortOrder: 1,
          createdAt: t0,
          updatedAt: t0,
        );

        DaySummary makeDay({
          required String id,
          required String dateKey,
          required TradingDayStatus status,
          required List<(TradingRule, DayRuleOutcome)> outcomes,
          List<NoteSignDetection> signs = const <NoteSignDetection>[],
        }) {
          final TradingDay day = TradingDay(
            id: id,
            dateKey: dateKey,
            status: status,
            closedAt: status == TradingDayStatus.closed ? t0 : null,
            createdAt: t0,
            updatedAt: t0,
          );
          final List<DayRuleResult> results = outcomes
              .map(
                ((TradingRule, DayRuleOutcome) pair) => DayRuleResult(
                  id: '${id}_${pair.$1.id}',
                  dayId: id,
                  ruleId: pair.$1.id,
                  ruleTextSnapshot: pair.$1.text,
                  outcome: pair.$2,
                  createdAt: t0,
                  updatedAt: t0,
                ),
              )
              .toList(growable: false);
          final List<JournalNote> notes = signs.isEmpty
              ? const <JournalNote>[]
              : <JournalNote>[
                  JournalNote(
                    id: 'note_$id',
                    dayId: id,
                    moment: NoteMoment.during,
                    inputKind: NoteInputKind.voice,
                    processingState: NoteProcessingState.done,
                    transcript: 'Sample transcript',
                    signs: signs,
                    createdAt: t0,
                    updatedAt: t0,
                  ),
                ];
          return DaySummary(day: day, results: results, notes: notes);
        }

        // Chronological history:
        // Day 1 (Nov 4): Clean (r1 kept, r2 didNotComeUp)
        // Day 2 (Nov 5): Clean (r1 kept, r2 kept)
        // Day 3 (Nov 6): Clean (r1 didNotComeUp, r2 kept) -> longest run = 3
        // Day 4 (Nov 7): Broken (r1 broken, r2 kept) -> resets run
        // Day 5 (Nov 8): Clean (r1 kept, r2 kept)
        // Day 6 (Nov 9): Clean (r1 kept, r2 didNotComeUp) -> current run = 2
        // Day 7 (Nov 10): Open (unclosed today) -> ignored for closed-day run!
        final List<DaySummary> days = <DaySummary>[
          makeDay(
            id: 'd1',
            dateKey: '2026-11-04',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.kept),
              (r2, DayRuleOutcome.didNotComeUp),
            ],
          ),
          makeDay(
            id: 'd2',
            dateKey: '2026-11-05',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.kept),
              (r2, DayRuleOutcome.kept),
            ],
          ),
          makeDay(
            id: 'd3',
            dateKey: '2026-11-06',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.didNotComeUp),
              (r2, DayRuleOutcome.kept),
            ],
          ),
          makeDay(
            id: 'd4',
            dateKey: '2026-11-07',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.broken),
              (r2, DayRuleOutcome.kept),
            ],
            signs: <NoteSignDetection>[
              NoteSignDetection(
                id: 's1',
                noteId: 'note_d4',
                sign: EarlyWarningSign.revengeTrading,
                supportingQuote: 'wanted it back',
                confirmationStatus: ConfirmationStatus.confirmed,
                createdAt: t0,
                updatedAt: t0,
              ),
              NoteSignDetection(
                id: 's2',
                noteId: 'note_d4',
                sign: EarlyWarningSign.overtrading,
                supportingQuote: 'too many trades',
                confirmationStatus: ConfirmationStatus.pending, // unconfirmed!
                createdAt: t0,
                updatedAt: t0,
              ),
              NoteSignDetection(
                id: 's3',
                noteId: 'note_d4',
                sign: EarlyWarningSign.fearOfMissingOut,
                supportingQuote: 'chased it',
                confirmationStatus: ConfirmationStatus.dismissed, // dismissed!
                createdAt: t0,
                updatedAt: t0,
              ),
            ],
          ),
          makeDay(
            id: 'd5',
            dateKey: '2026-11-08',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.kept),
              (r2, DayRuleOutcome.kept),
            ],
          ),
          makeDay(
            id: 'd6',
            dateKey: '2026-11-09',
            status: TradingDayStatus.closed,
            outcomes: <(TradingRule, DayRuleOutcome)>[
              (r1, DayRuleOutcome.kept),
              (r2, DayRuleOutcome.didNotComeUp),
            ],
          ),
          makeDay(
            id: 'd7',
            dateKey: '2026-11-10',
            status: TradingDayStatus.open,
            outcomes: const <(TradingRule, DayRuleOutcome)>[],
          ),
        ];

        final PatternsReport report = PatternsCalculator.compute(
          allDays: days,
          allRules: <TradingRule>[r1, r2],
          referenceNow: t0,
        );

        // Clean run assertions
        expect(report.cleanRun.currentRun, 2);
        expect(report.cleanRun.longestRun, 3);
        expect(report.cleanRun.totalClosedDays, 6);
        expect(report.cleanRun.totalCleanDays, 5);
        expect(
          report.cleanRun.cleanDaysRatioLabel,
          'Clean 5 of 6 closed days',
        );

        // Rule stats: r1 was broken once (kept 4, broken 1 -> came up 5 days), sorted first
        expect(report.ruleStats, hasLength(2));
        final RulePatternStats statR1 = report.ruleStats.first;
        expect(statR1.ruleId, 'rule-1');
        expect(statR1.daysKept, 4);
        expect(statR1.daysBroken, 1);
        expect(statR1.daysCameUp, 5);
        expect(statR1.keptVsCameUpLabel, 'Kept 4 of 5 days');
        expect(statR1.brokenCountLabel, 'Broken 1 day');

        final RulePatternStats statR2 = report.ruleStats[1];
        expect(statR2.ruleId, 'rule-2');
        expect(statR2.daysKept, 4);
        expect(statR2.daysBroken, 0);
        expect(statR2.daysCameUp, 4);
        expect(statR2.keptVsCameUpLabel, 'Kept 4 of 4 days');
        expect(statR2.brokenCountLabel, isNull);

        // Sign stats: ONLY confirmed revengeTrading is included; pending & dismissed are excluded
        expect(report.signStats, hasLength(1));
        expect(report.signStats.first.sign, EarlyWarningSign.revengeTrading);
        expect(report.signStats.first.recentConfirmedCount, 1);
        expect(report.signStats.first.totalConfirmedCount, 1);
      },
    );
  });

  group('Milestone 3 Drift Repository Snapshots, Tomorrow Focus & Privacy Controls', () {
    test(
      'Closing a day snapshots rule wording so future rule edits do not rewrite past days, and carries tomorrow focus rule forward',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);

        final MutableClock clock = MutableClock(DateTime(2026, 11, 9, 15, 30));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);

        final TradingRule r1 = await rulesRepo.createRule(
          text: 'Max 2 losses before 10:30 AM.',
          reason: 'Original reason on Nov 9.',
        );
        final TradingRule r2 = await rulesRepo.createRule(
          text: 'Flat by 11:30 AM.',
        );

        final TradingDay nov9 = await dayRepo.ensureToday();
        await dayRepo.setFocusRule(dayId: nov9.id, ruleId: r1.id);

        // Close Nov 9 with r1 kept, r2 broken, and pick r2 as tomorrow's focus rule
        await dayRepo.closeDay(
          dayId: nov9.id,
          ruleOutcomes: <ProposedDayRuleOutcome>[
            ProposedDayRuleOutcome(
              ruleId: r1.id,
              ruleTextSnapshot: r1.text,
              ruleReasonSnapshot: r1.reason,
              outcome: DayRuleOutcome.kept,
              supportingQuote: 'Stopped after first loss',
            ),
            ProposedDayRuleOutcome(
              ruleId: r2.id,
              ruleTextSnapshot: r2.text,
              outcome: DayRuleOutcome.broken,
              supportingQuote: 'Took a trade at 11:45',
            ),
          ],
          tomorrowFocusRuleId: r2.id,
        );

        // Advance clock to Nov 10 and ensureToday -> picks r2 as focus from Daily Close
        clock.setNow(DateTime(2026, 11, 10, 9, 0));
        final TradingDay nov10 = await dayRepo.ensureToday();
        expect(nov10.focusRuleId, r2.id);
        expect(nov10.focusRuleTextSnapshot, 'Flat by 11:30 AM.');

        // Edit r1's wording on Nov 10 -> Nov 9's closed snapshots remain untouched!
        await rulesRepo.updateRule(
          id: r1.id,
          text: 'Max 1 loss before 10:00 AM (updated wording).',
          reason: 'Updated reason on Nov 10.',
        );

        final TradingDay? nov9Reloaded = await dayRepo.getDayById(nov9.id);
        expect(
          nov9Reloaded?.focusRuleTextSnapshot,
          'Max 2 losses before 10:30 AM.',
        );
        final List<DayRuleResult> nov9Results =
            await dayRepo.getRuleResultsForDay(nov9.id);
        final DayRuleResult r1Nov9 =
            nov9Results.firstWhere((DayRuleResult r) => r.ruleId == r1.id);
        expect(r1Nov9.ruleTextSnapshot, 'Max 2 losses before 10:30 AM.');
        expect(r1Nov9.ruleReasonSnapshot, 'Original reason on Nov 9.');
      },
    );

    test(
      'deleteAllAudioKeepTranscripts removes audio files while keeping transcripts, and deleteEverything wipes all data',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);

        final MutableClock clock = MutableClock(DateTime(2026, 11, 10, 10, 0));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        final TradingRule rule = await rulesRepo.createRule(
          text: 'No trading in the first 5 minutes.',
        );
        final TradingDay today = await dayRepo.ensureToday();

        final Directory tempDir = await Directory.systemTemp.createTemp(
          'spotter_m3_audio_test_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });
        final File audioFile = File('${tempDir.path}/sample_note.m4a');
        await audioFile.writeAsBytes(<int>[1, 2, 3, 4, 5]);
        expect(audioFile.existsSync(), isTrue);

        final JournalNote recNote = await notesRepo.startVoiceRecordingNote(
          dayId: today.id,
          moment: NoteMoment.during,
          audioFilePath: audioFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: recNote.id,
          durationMs: 8000,
        );
        await notesRepo.saveNoteInterpretation(
          noteId: recNote.id,
          interpretation: GeminiNoteInterpretation.parseAndValidate(
            rawJson: jsonEncode(<String, Object?>{
              'transcript': 'Waited 5 minutes after the open before entering.',
              'summary': 'You waited 5 minutes after the open.',
              'state': 'calm',
              'ruleMentions': <Map<String, Object?>>[
                <String, Object?>{
                  'ruleId': rule.id,
                  'status': 'kept',
                  'supportingQuote': 'Waited 5 minutes after the open',
                },
              ],
              'signs': const <Map<String, Object?>>[],
            }),
            validRuleIds: <String>{rule.id},
          ),
          ruleTextById: <String, String>{rule.id: rule.text},
        );

        // 1. Delete all audio while keeping transcripts
        final int cleared = await notesRepo.deleteAllAudioKeepTranscripts();
        expect(cleared, 1);
        expect(audioFile.existsSync(), isFalse);

        final JournalNote? afterAudioDelete =
            await notesRepo.getNoteById(recNote.id);
        expect(afterAudioDelete, isNotNull);
        expect(afterAudioDelete!.audioFilePath, isNull);
        expect(
          afterAudioDelete.transcript,
          'Waited 5 minutes after the open before entering.',
        );
        expect(afterAudioDelete.ruleMentions, hasLength(1));

        // 2. Delete everything
        await notesRepo.deleteEverything();
        expect(await rulesRepo.getAllRules(), isEmpty);
        expect(await dayRepo.getAllDays(), isEmpty);
        expect(await notesRepo.getAllNotes(), isEmpty);
      },
    );
  });

  group('Milestone 3 Close-the-Day, Timeline, Patterns & Settings Widget Flows', () {
    testWidgets(
      'End session -> Daily Close proposes outcomes with quotes -> flip outcome & close -> inspect Timeline and Patterns',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412 * 3.0, 915 * 3.0);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final AppDatabase db = AppDatabase.inMemory();
        final MutableClock clock = MutableClock(DateTime(2026, 11, 10, 10, 15));
        final FakeWakelockService wakelock = FakeWakelockService();
        final NoopReminderNotificationService reminderService =
            NoopReminderNotificationService();

        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        final TradingRule r1 = await rulesRepo.createRule(
          text: 'Stop after two losses before 10:30 AM.',
        );
        final TradingRule r2 = await rulesRepo.createRule(
          text: 'Never move an initial stop.',
        );

        final TradingDay today = await dayRepo.ensureToday();
        await dayRepo.setFocusRule(dayId: today.id, ruleId: r1.id);
        final session = await dayRepo.startSession();

        // Add a processed note during the session that mentions r1 as broken and revenge_trading (confirmed)
        final JournalNote note = await notesRepo.createTextNote(
          dayId: today.id,
          sessionId: session.id,
          moment: NoteMoment.during,
          transcript:
              'Took two losses on NQ and took a third trade trying to get it back.',
        );
        final JournalNote interpreted =
            await notesRepo.saveNoteInterpretation(
          noteId: note.id,
          interpretation: GeminiNoteInterpretation.parseAndValidate(
            rawJson: jsonEncode(<String, Object?>{
              'transcript':
                  'Took two losses on NQ and took a third trade trying to get it back.',
              'summary':
                  'You took a third trade after two losses to make it back.',
              'state': 'frustrated',
              'ruleMentions': <Map<String, Object?>>[
                <String, Object?>{
                  'ruleId': r1.id,
                  'status': 'broken',
                  'supportingQuote':
                      'Took two losses on NQ and took a third trade',
                },
              ],
              'signs': <Map<String, Object?>>[
                <String, Object?>{
                  'sign': 'revenge_trading',
                  'supportingQuote': 'trying to get it back',
                },
              ],
            }),
            validRuleIds: <String>{r1.id, r2.id},
          ),
          ruleTextById: <String, String>{
            r1.id: r1.text,
            r2.id: r2.text,
          },
        );
        await notesRepo.setSignConfirmation(
          signDetectionId: interpreted.signs.first.id,
          status: ConfirmationStatus.confirmed,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              wakelockServiceProvider.overrideWithValue(wakelock),
              voiceAudioPlayerServiceProvider.overrideWithValue(
                NoopVoiceAudioPlayerService(),
              ),
              geminiNoteServiceProvider.overrideWithValue(
                FakeGeminiNoteService(),
              ),
              networkConnectivityServiceProvider.overrideWithValue(
                FakeConnectivityService(),
              ),
              reminderNotificationServiceProvider.overrideWithValue(
                reminderService,
              ),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Starts in Session Mode because session is active
        expect(find.byKey(const Key('end_session_button')), findsOneWidget);

        // End session -> lands on DailyCloseScreen
        await tester.tap(find.byKey(const Key('end_session_button')));
        await tester.pumpAndSettle();

        expect(find.text('Daily close'), findsOneWidget);
        // Verify r1 shows the supporting quote from the note and "1 rule marked broken today"
        expect(
          find.text('"Took two losses on NQ and took a third trade"'),
          findsOneWidget,
        );
        expect(find.text('1 rule marked broken today'), findsOneWidget);

        // User flips r1 from Broken to Kept and r2 to Kept with one tap -> preview becomes Clean day!
        await tester.tap(find.byKey(Key('close_rule_kept_${r1.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('close_rule_kept_${r2.id}')));
        await tester.pumpAndSettle();

        expect(
          find.text('Clean day — no rules marked broken'),
          findsOneWidget,
        );

        // Confirm daily close
        await tester.tap(find.byKey(const Key('confirm_close_day_button')));
        await tester.pumpAndSettle();

        // Verify reminder service synced with isTodayClosed: true
        expect(reminderService.lastSyncedIsTodayClosed, isTrue);

        // Back on Today screen, button now says "Closed"
        expect(find.text('Closed'), findsOneWidget);

        // Switch to Timeline tab
        await tester.tap(find.byKey(const Key('nav_timeline_tab')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('timeline_day_card_2026-11-10')),
          findsOneWidget,
        );
        expect(find.text('Clean day'), findsOneWidget);

        // Switch to Patterns tab
        await tester.tap(find.byKey(const Key('nav_patterns_tab')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('patterns_clean_run_card')),
          findsOneWidget,
        );
        expect(find.text('Clean 1 of 1 closed day'), findsOneWidget);
        expect(find.text('Kept 1 of 1 day'), findsNWidgets(2));
        expect(find.text('Revenge trading'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
