import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/gemini_note_service.dart';
import 'package:spotter/core/services/note_queue_processor.dart';
import 'package:spotter/core/services/voice_recorder_service.dart';
import 'package:spotter/core/theme/spotter_theme.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_notes_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/journal_note.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/features/notes/voice_recorder_bar.dart';

final class _TestClock implements Clock {
  @override
  DateTime now() => DateTime(2026, 11, 29, 9, 30);
}

final class _FakeRecorder implements VoiceRecorderService {
  bool _recording = false;
  int startCount = 0;

  @override
  bool get isRecording => _recording;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      const Stream<VoiceRecordingProgress>.empty();

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<String> prepareTargetFilePath() async => '/tmp/disclosure_test.m4a';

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
      filePath: '/tmp/disclosure_test.m4a',
      durationMs: 2000,
      reachedMaxDuration: false,
    );
  }

  @override
  Future<void> dispose() async {}
}

final class _FakeGemini implements GeminiNoteService {
  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    return const GeminiNoteInterpretation(
      transcript: 'Ready for the open.',
      summary: 'You feel ready for the open.',
      ruleMentions: <ValidatedRuleMentionCandidate>[],
      signs: <ValidatedSignCandidate>[],
    );
  }
}

void main() {
  group('Phase 2 Store Hardening — First-Recording AI Disclosure', () {
    testWidgets(
      'Shows one-time AI disclosure sheet before first recording outside Session Mode; cancel blocks recording, continue proceeds and remembers',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _TestClock clock = _TestClock();
        final _FakeRecorder recorder = _FakeRecorder();
        final DriftNotesRepository notesRepo =
            DriftNotesRepository(db: db, clock: clock);

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              voiceRecorderServiceProvider.overrideWithValue(recorder),
              geminiNoteServiceProvider.overrideWithValue(_FakeGemini()),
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

        // 1. Tap mic -> shows explicit AI disclosure sheet first
        await tester.tap(find.byKey(const ValueKey<String>('today_mic_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai_disclosure_sheet')), findsOneWidget);
        expect(recorder.startCount, 0);

        // 2. Cancel -> does NOT start recording and does NOT mark notice seen
        await tester.tap(find.byKey(const Key('ai_disclosure_cancel_button')));
        await tester.pumpAndSettle();
        expect(recorder.startCount, 0);
        expect(
          await tester.runAsync(() => notesRepo.hasSeenPrivacyNotice()),
          isFalse,
        );

        // 3. Tap mic again -> Continue -> marks seen and starts recording
        await tester.tap(find.byKey(const ValueKey<String>('today_mic_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('ai_disclosure_accept_button')));
        await tester.pumpAndSettle();

        expect(recorder.startCount, 1);
        expect(
          await tester.runAsync(() => notesRepo.hasSeenPrivacyNotice()),
          isTrue,
        );

        // Stop recording cleanly before closing DB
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
