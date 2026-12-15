import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/gemini_note_service.dart';
import 'package:spotter/core/services/note_queue_processor.dart';
import 'package:spotter/core/services/reminder_notification_service.dart';
import 'package:spotter/core/services/voice_recorder_service.dart';
import 'package:spotter/core/theme/spotter_theme.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_notes_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/journal_note.dart';
import 'package:spotter/domain/models/reminder_settings.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/domain/models/trading_day.dart';
import 'package:spotter/features/close/daily_close_screen.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

final class _FixedClock implements Clock {
  _FixedClock(this._now);
  DateTime _now;

  void setNow(DateTime value) => _now = value;

  @override
  DateTime now() => _now;
}

final class _ThrowingVoiceRecorder implements VoiceRecorderService {
  @override
  bool get isRecording => false;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      const Stream<VoiceRecordingProgress>.empty();

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<String> prepareTargetFilePath() async => '/tmp/spotter_err_test.m4a';

  @override
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  }) async {
    throw StateError('Audio session unavailable');
  }

  @override
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  }) async =>
      null;

  @override
  Future<void> dispose() async {}
}

final class _StubVoiceRecorder implements VoiceRecorderService {
  bool _recording = false;
  int stopCount = 0;

  @override
  bool get isRecording => _recording;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      const Stream<VoiceRecordingProgress>.empty();

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<String> prepareTargetFilePath() async => '/tmp/spotter_pause_test.m4a';

  @override
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  }) async {
    _recording = true;
  }

  @override
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  }) async {
    if (!_recording) return null;
    _recording = false;
    stopCount++;
    return const CompletedVoiceRecording(
      filePath: '/tmp/spotter_pause_test.m4a',
      durationMs: 4200,
      reachedMaxDuration: false,
    );
  }

  @override
  Future<void> dispose() async {}
}

final class _NoopGeminiService implements GeminiNoteService {
  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    return GeminiNoteInterpretation.parseAndValidate(
      rawJson: jsonEncode(<String, Object?>{
        'transcript': note.transcript ?? 'Test transcript',
        'summary': 'You recorded a note.',
        'state': 'calm',
        'ruleMentions': const <Object>[],
        'signs': const <Object>[],
      }),
      validRuleIds: activeRules.map((TradingRule r) => r.id).toSet(),
    );
  }
}

void main() {
  group('Phase 1 P0 Regression Tests', () {
    test('Gemini model constant uses stable gemini-3.5-flash-lite', () {
      expect(kSpotterGeminiModelName, 'gemini-3.5-flash-lite');
    });

    test(
      'computeNextOccurrence schedules in local tz.Location instead of UTC',
      () {
        tz_data.initializeTimeZones();
        final tz.Location ny = tz.getLocation('America/New_York');

        // 08:00 local -> 09:25 same day in America/New_York
        final tz.TZDateTime morning =
            FlutterLocalReminderNotificationService.computeNextOccurrence(
          now: DateTime(2026, 3, 8, 8, 0),
          minutesFromMidnight: 9 * 60 + 25,
          skipToday: false,
          location: ny,
        );
        expect(morning.location.name, 'America/New_York');
        expect(morning.year, 2026);
        expect(morning.month, 3);
        expect(morning.day, 8);
        expect(morning.hour, 9);
        expect(morning.minute, 25);

        // skipToday advances to next day at the exact same local wall-clock time
        final tz.TZDateTime tomorrow =
            FlutterLocalReminderNotificationService.computeNextOccurrence(
          now: DateTime(2026, 3, 8, 8, 0),
          minutesFromMidnight: 16 * 60 + 5,
          skipToday: true,
          location: ny,
        );
        expect(tomorrow.location.name, 'America/New_York');
        expect(tomorrow.day, 9);
        expect(tomorrow.hour, 16);
        expect(tomorrow.minute, 5);
      },
    );

    test(
      'deleteAllAudioKeepTranscripts deletes done audio but preserves queued and failed audio',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);
        final _FixedClock clock = _FixedClock(DateTime(2026, 11, 29, 10, 0));
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        final today = await dayRepo.ensureToday();
        final Directory tempDir =
            await Directory.systemTemp.createTemp('spotter_audio_test_');
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final File doneFile = File('${tempDir.path}/done.m4a')
          ..writeAsBytesSync(<int>[1, 2, 3]);
        final File queuedFile = File('${tempDir.path}/queued.m4a')
          ..writeAsBytesSync(<int>[4, 5, 6]);
        final File failedFile = File('${tempDir.path}/failed.m4a')
          ..writeAsBytesSync(<int>[7, 8, 9]);

        // 1. Done note (transcribed)
        final doneNote = await notesRepo.startVoiceRecordingNote(
          dayId: today.id,
          moment: NoteMoment.during,
          audioFilePath: doneFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: doneNote.id,
          durationMs: 5000,
        );
        await notesRepo.saveNoteInterpretation(
          noteId: doneNote.id,
          interpretation: const GeminiNoteInterpretation(
            transcript: 'Kept my stop.',
            summary: 'You respected your stop.',
            ruleMentions: <ValidatedRuleMentionCandidate>[],
            signs: <ValidatedSignCandidate>[],
          ),
          ruleTextById: const <String, String>{},
        );

        // 2. Queued note (waitingToUpload)
        final queuedNote = await notesRepo.startVoiceRecordingNote(
          dayId: today.id,
          moment: NoteMoment.during,
          audioFilePath: queuedFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: queuedNote.id,
          durationMs: 4000,
        );

        // 3. Failed note
        final failedNote = await notesRepo.startVoiceRecordingNote(
          dayId: today.id,
          moment: NoteMoment.during,
          audioFilePath: failedFile.path,
        );
        await notesRepo.finalizeVoiceRecordingNote(
          noteId: failedNote.id,
          durationMs: 3000,
        );
        await notesRepo.markNoteFailed(
          noteId: failedNote.id,
          errorMessage: 'Offline',
        );

        final int cleared = await notesRepo.deleteAllAudioKeepTranscripts();
        expect(cleared, 1);

        expect(doneFile.existsSync(), isFalse);
        expect(queuedFile.existsSync(), isTrue);
        expect(failedFile.existsSync(), isTrue);

        final reloadedDone = await notesRepo.getNoteById(doneNote.id);
        final reloadedQueued = await notesRepo.getNoteById(queuedNote.id);
        final reloadedFailed = await notesRepo.getNoteById(failedNote.id);

        expect(reloadedDone?.audioFilePath, isNull);
        expect(reloadedDone?.transcript, 'Kept my stop.');
        expect(reloadedQueued?.audioFilePath, queuedFile.path);
        expect(reloadedFailed?.audioFilePath, failedFile.path);
      },
    );

    test(
      'VoiceRecordingController resets state and cleans up stub note when recorder start throws',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);
        final _FixedClock clock = _FixedClock(DateTime(2026, 11, 29, 10, 0));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);
        final NoteQueueProcessor queue = NoteQueueProcessor(
          notesRepository: notesRepo,
          rulesRepository: rulesRepo,
          geminiService: _NoopGeminiService(),
          connectivityService: const AlwaysOnlineConnectivityService(),
        );
        addTearDown(queue.dispose);

        final VoiceRecordingController controller = VoiceRecordingController(
          recorder: _ThrowingVoiceRecorder(),
          notesRepo: notesRepo,
          daySessionRepo: dayRepo,
          queueProcessor: queue,
        );
        addTearDown(controller.dispose);

        await controller.startRecording();

        expect(controller.state.isRecording, isFalse);
        expect(controller.state.activeNoteId, isNull);
        expect(controller.state.bannerMessage, isNotNull);
        expect(await notesRepo.getAllNotes(), isEmpty);
      },
    );

    testWidgets(
      'VoiceRecordingController auto-stops and queues recording on app pause',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _FixedClock clock = _FixedClock(DateTime(2026, 11, 29, 10, 0));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);
        final _StubVoiceRecorder recorder = _StubVoiceRecorder();
        final NoteQueueProcessor queue = NoteQueueProcessor(
          notesRepository: notesRepo,
          rulesRepository: rulesRepo,
          geminiService: _NoopGeminiService(),
          connectivityService: const AlwaysOnlineConnectivityService(),
        );

        final VoiceRecordingController controller = VoiceRecordingController(
          recorder: recorder,
          notesRepo: notesRepo,
          daySessionRepo: dayRepo,
          queueProcessor: queue,
        );

        await tester.runAsync(() async {
          await controller.startRecording();
        });
        expect(controller.state.isRecording, isTrue);

        // Simulate OS backgrounding / screen lock
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );

        expect(recorder.stopCount, 1);
        expect(controller.state.isRecording, isFalse);

        controller.dispose();
        await tester.runAsync(() async {
          await queue.dispose();
          await db.close();
        });
      },
    );

    testWidgets(
      'Amending a past closed day keeps isTodayClosed false when today is open',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _FixedClock clock = _FixedClock(DateTime(2026, 11, 28, 16, 0));
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final NoopReminderNotificationService reminderService =
            NoopReminderNotificationService();

        late final String yesterdayId;
        await tester.runAsync(() async {
          final rule = await rulesRepo.createRule(
            text: 'Stop after two losses.',
          );
          await dayRepo.saveReminderSettings(
            const ReminderSettings(
              afterSessionEnabled: true,
              sessionEndMinutes: 16 * 60 + 5,
            ),
          );

          // Close yesterday (Nov 28)
          final yesterday = await dayRepo.ensureToday();
          yesterdayId = yesterday.id;
          await dayRepo.closeDay(
            dayId: yesterday.id,
            ruleOutcomes: <ProposedDayRuleOutcome>[
              ProposedDayRuleOutcome(
                ruleId: rule.id,
                ruleTextSnapshot: rule.text,
                outcome: DayRuleOutcome.kept,
              ),
            ],
          );

          // Advance to today (Nov 29) — today is OPEN (not closed)
          clock.setNow(DateTime(2026, 11, 29, 10, 0));
          await dayRepo.ensureToday();
        });

        final GoRouter router = GoRouter(
          initialLocation: '/close/$yesterdayId',
          routes: <RouteBase>[
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('Home')),
            ),
            GoRoute(
              path: '/close/:dayId',
              builder: (_, GoRouterState state) =>
                  DailyCloseScreen(dayId: state.pathParameters['dayId']!),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              reminderNotificationServiceProvider.overrideWithValue(
                reminderService,
              ),
            ],
            child: MaterialApp.router(
              theme: SpotterTheme.light,
              darkTheme: SpotterTheme.dark,
              themeMode: ThemeMode.dark,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Save amended yesterday
        await tester.tap(find.byKey(const Key('confirm_close_day_button')));
        await tester.pumpAndSettle();

        expect(reminderService.syncCallCount, greaterThanOrEqualTo(1));
        expect(reminderService.lastSyncedIsTodayClosed, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
