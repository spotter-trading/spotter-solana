import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/app_preferences_service.dart';
import 'package:spotter/core/services/entitlement_service.dart';
import 'package:spotter/core/services/gemini_note_service.dart';
import 'package:spotter/core/services/note_queue_processor.dart';
import 'package:spotter/core/services/voice_recorder_service.dart';
import 'package:spotter/core/theme/spotter_theme.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_notes_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/journal_note.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/features/notes/voice_recorder_bar.dart';

final class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime(2026, 11, 29, 10, 0);
}

final class _FlakyGeminiService implements GeminiNoteService {
  _FlakyGeminiService({this.failAttempts = 0});

  final int failAttempts;
  int callCount = 0;
  String? lastVocabulary;

  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    callCount++;
    lastVocabulary = tradingVocabulary;
    if (callCount <= failAttempts) {
      throw const SocketException('Transient 503 network hiccup');
    }
    return GeminiNoteInterpretation(
      transcript: note.transcript ?? 'Kept my stop on SPX 0DTE.',
      summary: 'You respected your stop.',
      ruleMentions: const <ValidatedRuleMentionCandidate>[],
      signs: const <ValidatedSignCandidate>[],
    );
  }
}

final class _StubRecorder implements VoiceRecorderService {
  int startCount = 0;
  bool _recording = false;

  @override
  bool get isRecording => _recording;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      const Stream<VoiceRecordingProgress>.empty();

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<String> prepareTargetFilePath() async => '/tmp/p3_test.m4a';

  @override
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  }) async {
    _recording = true;
    startCount++;
  }

  @override
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  }) async {
    _recording = false;
    return const CompletedVoiceRecording(
      filePath: '/tmp/p3_test.m4a',
      durationMs: 1500,
      reachedMaxDuration: false,
    );
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('Phase 3 Polish & Free Core + Spotter Pro Tests', () {
    test('SQLite schema v3 creates secondary indexes on hot query columns',
        () async {
      final AppDatabase db = AppDatabase.inMemory();
      addTearDown(db.close);

      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
          )
          .get();
      final names = rows.map((r) => r.read<String>('name')).toSet();

      expect(
        names,
        containsAll(<String>[
          'idx_days_date_key',
          'idx_notes_day_deleted',
          'idx_notes_state_deleted',
          'idx_mentions_note_deleted',
          'idx_signs_note_deleted',
          'idx_results_day_deleted',
        ]),
      );
    });

    test('Persists ThemeMode and trading vocabulary in SQLite app_settings',
        () async {
      final AppDatabase db = AppDatabase.inMemory();
      addTearDown(db.close);
      final DriftAppPreferencesService prefs = DriftAppPreferencesService(
        db: db,
        clock: _FixedClock(),
      );

      expect(await prefs.getThemeMode(), ThemeMode.system);
      expect(await prefs.getTradingVocabulary(), isEmpty);

      await prefs.setThemeMode(ThemeMode.dark);
      await prefs.setTradingVocabulary('SPX, 0DTE, delta, VWAP');

      expect(await prefs.getThemeMode(), ThemeMode.dark);
      expect(await prefs.getTradingVocabulary(), 'SPX, 0DTE, delta, VWAP');
    });

    test(
      'NoteQueueProcessor retries transient errors, forwards tradingVocabulary, and increments free AI note count',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);
        final _FixedClock clock = _FixedClock();
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);
        final DriftAppPreferencesService prefs =
            DriftAppPreferencesService(db: db, clock: clock);
        final LocalEntitlementService entitlement =
            LocalEntitlementService(db: db, clock: clock);
        final _FlakyGeminiService gemini = _FlakyGeminiService(failAttempts: 2);

        await prefs.setTradingVocabulary('0DTE, SPX, calls');
        final today = await dayRepo.ensureToday();
        final note = await notesRepo.createTextNote(
          dayId: today.id,
          moment: NoteMoment.before,
          transcript: 'Staying patient on SPX 0DTE today.',
        );

        final NoteQueueProcessor queue = NoteQueueProcessor(
          notesRepository: notesRepo,
          rulesRepository: rulesRepo,
          geminiService: gemini,
          connectivityService: const AlwaysOnlineConnectivityService(),
          preferencesService: prefs,
          entitlementService: entitlement,
          retryDelays: const <Duration>[Duration.zero, Duration.zero],
        );
        addTearDown(queue.dispose);

        await queue.processQueue();

        expect(gemini.callCount, 3); // 2 transient failures + 1 success
        expect(gemini.lastVocabulary, '0DTE, SPX, calls');

        final updated = await notesRepo.getNoteById(note.id);
        expect(updated?.processingState, NoteProcessingState.done);

        final state = await entitlement.getEntitlement();
        expect(state.freeAiNotesUsed, 1);
        expect(state.freeAiNotesRemaining, kFreeAiNotesLimit - 1);
      },
    );

    test(
      'Free Core saves typed notes locally without AI once 5 free notes are used',
      () async {
        final AppDatabase db = AppDatabase.inMemory();
        addTearDown(db.close);
        final _FixedClock clock = _FixedClock();
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);
        final LocalEntitlementService entitlement =
            LocalEntitlementService(db: db, clock: clock);
        final _FlakyGeminiService gemini = _FlakyGeminiService();

        for (int i = 0; i < kFreeAiNotesLimit; i++) {
          await entitlement.recordFreeAiNoteUsed();
        }
        expect((await entitlement.getEntitlement()).canUseAi, isFalse);

        final NoteQueueProcessor queue = NoteQueueProcessor(
          notesRepository: notesRepo,
          rulesRepository: rulesRepo,
          geminiService: gemini,
          connectivityService: const AlwaysOnlineConnectivityService(),
          entitlementService: entitlement,
          retryDelays: const <Duration>[],
        );
        addTearDown(queue.dispose);

        final VoiceRecordingController controller = VoiceRecordingController(
          recorder: _StubRecorder(),
          notesRepo: notesRepo,
          daySessionRepo: dayRepo,
          queueProcessor: queue,
          entitlementService: entitlement,
        );
        addTearDown(controller.dispose);

        await controller.submitTextNote('Sticking to my plan today.');

        final notes = await notesRepo.getAllNotes();
        expect(notes, hasLength(1));
        expect(notes.first.processingState, NoteProcessingState.done);
        expect(notes.first.transcript, 'Sticking to my plan today.');
        expect(gemini.callCount, 0);
      },
    );

    testWidgets(
      'Tapping mic after exhausting 5 free AI notes opens SpotterProSheet and upgrading unlocks recording',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _FixedClock clock = _FixedClock();
        final _StubRecorder recorder = _StubRecorder();
        final LocalEntitlementService entitlement =
            LocalEntitlementService(db: db, clock: clock);
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        await tester.runAsync(() async {
          await notesRepo.markPrivacyNoticeSeen();
          for (int i = 0; i < kFreeAiNotesLimit; i++) {
            await entitlement.recordFreeAiNoteUsed();
          }
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              voiceRecorderServiceProvider.overrideWithValue(recorder),
              geminiNoteServiceProvider.overrideWithValue(
                _FlakyGeminiService(),
              ),
              networkConnectivityServiceProvider.overrideWithValue(
                const AlwaysOnlineConnectivityService(),
              ),
            ],
            child: MaterialApp(
              theme: SpotterTheme.light,
              darkTheme: SpotterTheme.dark,
              themeMode: ThemeMode.dark,
              home: const Scaffold(
                body: Center(
                  child: VoiceRecorderBar(inSessionMode: false),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tap mic -> opens SpotterProSheet instead of recording
        await tester.tap(find.byKey(const ValueKey<String>('today_mic_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('spotter_pro_sheet')), findsOneWidget);
        expect(recorder.startCount, 0);

        // 2. Activate Pro -> closes sheet
        await tester.tap(find.byKey(const Key('pro_sheet_continue_button')));
        await tester.pumpAndSettle();
        expect(
          (await tester.runAsync(() => entitlement.getEntitlement()))?.isPro,
          isTrue,
        );

        // 3. Tap mic again -> recording starts immediately
        await tester.tap(find.byKey(const ValueKey<String>('today_mic_button')));
        await tester.pumpAndSettle();
        expect(recorder.startCount, 1);

        await tester.tap(
          find.byKey(const ValueKey<String>('stop_recording_button')),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
