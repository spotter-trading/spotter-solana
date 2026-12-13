import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/audio_player_service.dart';
import 'package:spotter/core/services/gemini_note_service.dart';
import 'package:spotter/core/services/note_queue_processor.dart';
import 'package:spotter/core/services/voice_recorder_service.dart';
import 'package:spotter/core/services/wakelock_service.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_notes_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/domain/models/journal_note.dart';
import 'package:spotter/domain/models/rule.dart';
import 'package:spotter/main.dart';

class FakeClock implements Clock {
  FakeClock(this._now);
  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration delta) {
    _now = _now.add(delta);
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

class FakeConnectivityService implements NetworkConnectivityService {
  FakeConnectivityService({bool initialOnline = true})
      : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller =
      StreamController<bool>.broadcast();

  void setOnline(bool value) {
    _online = value;
    _controller.add(value);
  }

  @override
  Future<bool> isOnline() async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() async {
    await _controller.close();
  }
}

class FakeVoiceRecorderService implements VoiceRecorderService {
  final StreamController<VoiceRecordingProgress> _progressController =
      StreamController<VoiceRecordingProgress>.broadcast();

  bool _recording = false;
  String? _lastFilePath;
  int _counter = 0;
  void Function()? _maxDurationCallback;

  @override
  Stream<VoiceRecordingProgress> get progressStream =>
      _progressController.stream;

  @override
  bool get isRecording => _recording;

  @override
  Future<bool> hasMicrophonePermission() async => true;

  @override
  Future<String> prepareTargetFilePath() async {
    _counter++;
    return '/tmp/spotter_fake_note_$_counter.m4a';
  }

  @override
  Future<void> startRecording({
    required String filePath,
    required void Function() onMaxDurationReached,
  }) async {
    _recording = true;
    _lastFilePath = filePath;
    _maxDurationCallback = onMaxDurationReached;
  }

  void triggerMaxDurationCap() {
    _maxDurationCallback?.call();
  }

  @override
  Future<CompletedVoiceRecording?> stopRecording({
    bool reachedMaxDuration = false,
  }) async {
    if (!_recording) return null;
    _recording = false;
    return CompletedVoiceRecording(
      filePath: _lastFilePath ?? '/tmp/fake.m4a',
      durationMs: reachedMaxDuration ? 180000 : 14000,
      reachedMaxDuration: reachedMaxDuration,
    );
  }

  @override
  Future<void> dispose() async {
    await _progressController.close();
  }
}

class FakeGeminiNoteService implements GeminiNoteService {
  FakeGeminiNoteService({this.handler});

  Future<GeminiNoteInterpretation> Function(
    JournalNote note,
    List<TradingRule> activeRules,
  )? handler;

  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    if (handler != null) {
      return handler!(note, activeRules);
    }
    final transcript = note.transcript ??
        "That's two losses on NQ off the ORB, I just want to get it back right now.";
    final firstRuleId = activeRules.isNotEmpty ? activeRules.first.id : 'none';
    final rawJson = jsonEncode(<String, Object?>{
      'transcript': transcript,
      'summary':
          'You took two quick losses on NQ off the opening range breakout and feel the urge to win it back immediately.',
      'state': 'frustrated',
      'ruleMentions': <Map<String, Object?>>[
        <String, Object?>{
          'ruleId': firstRuleId,
          'status': 'at_risk',
          'supportingQuote': "that's two losses on NQ off the ORB",
        },
      ],
      'signs': <Map<String, Object?>>[
        <String, Object?>{
          'sign': 'revenge_trading',
          'supportingQuote': 'I just want to get it back right now',
        },
      ],
    });
    return GeminiNoteInterpretation.parseAndValidate(
      rawJson: rawJson,
      validRuleIds: activeRules.map((r) => r.id).toSet(),
    );
  }
}

void main() {
  group('Milestone 2 Pure-Dart Gemini Schema & Verbatim Quote Validation', () {
    test(
      'Keeps verbatim quotes (case/punctuation tolerant) and drops paraphrased or invented quotes',
      () {
        const transcript =
            "Stopped out twice on MNQ below VWAP. I'm tempted to double my size on the next candle.";
        final rawJson = jsonEncode(<String, Object?>{
          'transcript': transcript,
          'summary':
              'You were stopped out twice below VWAP and noticed an urge to double your size.',
          'state': 'rushed',
          'ruleMentions': <Map<String, Object?>>[
            // Valid verbatim quote
            <String, Object?>{
              'ruleId': 'rule-1',
              'status': 'at_risk',
              'supportingQuote': 'tempted to double my size on the next candle',
            },
            // Hallucinated/paraphrased quote -> must be dropped!
            <String, Object?>{
              'ruleId': 'rule-2',
              'status': 'broken',
              'supportingQuote': 'I doubled my contracts after losing',
            },
          ],
          'signs': <Map<String, Object?>>[
            // Valid verbatim quote
            <String, Object?>{
              'sign': 'sizing_up',
              'supportingQuote': 'double my size on the next candle',
            },
            // Paraphrased quote -> must be dropped!
            <String, Object?>{
              'sign': 'revenge_trading',
              'supportingQuote': 'want to get my money back',
            },
          ],
        });

        final parsed = GeminiNoteInterpretation.parseAndValidate(
          rawJson: rawJson,
          validRuleIds: const <String>{'rule-1', 'rule-2'},
        );

        expect(parsed.transcript, transcript);
        expect(parsed.state, 'rushed');
        expect(parsed.ruleMentions, hasLength(1));
        expect(parsed.ruleMentions.first.ruleId, 'rule-1');
        expect(parsed.ruleMentions.first.status, RuleMentionStatus.atRisk);
        expect(parsed.signs, hasLength(1));
        expect(parsed.signs.first.sign, EarlyWarningSign.sizingUp);
      },
    );

    test(
      'Rejects malformed JSON and summaries containing prohibited trading advice',
      () {
        expect(
          () => GeminiNoteInterpretation.parseAndValidate(
            rawJson: '{not valid json',
            validRuleIds: const <String>{'rule-1'},
          ),
          throwsA(isA<MalformedGeminiResponseException>()),
        );

        final adviceJson = jsonEncode(<String, Object?>{
          'transcript': 'Took a loss on NQ.',
          'summary': 'You should buy NQ at VWAP on the next pullback.',
          'state': 'calm',
          'ruleMentions': const <Object>[],
          'signs': const <Object>[],
        });

        expect(
          () => GeminiNoteInterpretation.parseAndValidate(
            rawJson: adviceJson,
            validRuleIds: const <String>{'rule-1'},
          ),
          throwsA(isA<MalformedGeminiResponseException>()),
        );
      },
    );
  });

  group('Milestone 2 DriftNotesRepository & Offline Queue Tests', () {
    test(
      'Queues notes while offline as waitingToUpload, processes when online, and retries failed notes',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);

        final clock = FakeClock(DateTime(2026, 11, 10, 9, 15));
        final rulesRepo = DriftRulesRepository(db: db, clock: clock);
        final daySessionRepo = DriftDaySessionRepository(db: db, clock: clock);
        final notesRepo = DriftNotesRepository(db: db, clock: clock);
        final connectivity = FakeConnectivityService(initialOnline: false);
        addTearDown(connectivity.dispose);

        final rule = await rulesRepo.createRule(
          text: 'Stop after two losses before 10:30 AM.',
        );
        final today = await daySessionRepo.ensureToday();

        var shouldFail = false;
        final fakeGemini = FakeGeminiNoteService(
          handler: (note, activeRules) async {
            if (shouldFail) {
              throw const MalformedGeminiResponseException(
                'Simulated malformed response',
              );
            }
            return GeminiNoteInterpretation.parseAndValidate(
              rawJson: jsonEncode(<String, Object?>{
                'transcript':
                    "That's two losses on NQ, I just want to get it back.",
                'summary':
                    'You took two losses on NQ and want to make it back.',
                'state': 'frustrated',
                'ruleMentions': <Map<String, Object?>>[
                  <String, Object?>{
                    'ruleId': rule.id,
                    'status': 'at_risk',
                    'supportingQuote': "That's two losses on NQ",
                  },
                ],
                'signs': <Map<String, Object?>>[
                  <String, Object?>{
                    'sign': 'revenge_trading',
                    'supportingQuote': 'I just want to get it back',
                  },
                ],
              }),
              validRuleIds: <String>{rule.id},
            );
          },
        );

        final processor = NoteQueueProcessor(
          notesRepository: notesRepo,
          rulesRepository: rulesRepo,
          geminiService: fakeGemini,
          connectivityService: connectivity,
        );
        addTearDown(processor.dispose);

        // 1. Record a note while offline -> stays in waitingToUpload
        final recordingNote = await notesRepo.startVoiceRecordingNote(
          dayId: today.id,
          moment: NoteMoment.before,
          audioFilePath: '/tmp/offline_note.m4a',
        );
        expect(
          recordingNote.processingState,
          NoteProcessingState.recording,
        );

        final queuedNote = await notesRepo.finalizeVoiceRecordingNote(
          noteId: recordingNote.id,
          durationMs: 12000,
        );
        expect(
          queuedNote.processingState,
          NoteProcessingState.waitingToUpload,
        );

        await processor.processQueue();
        final stillWaiting = await notesRepo.getNoteById(recordingNote.id);
        expect(
          stillWaiting?.processingState,
          NoteProcessingState.waitingToUpload,
        );

        // 2. Come online when Gemini fails -> transitions to failed while keeping audio
        shouldFail = true;
        connectivity.setOnline(true);
        await processor.processQueue();

        final failedNote = await notesRepo.getNoteById(recordingNote.id);
        expect(failedNote?.processingState, NoteProcessingState.failed);
        expect(failedNote?.audioFilePath, '/tmp/offline_note.m4a');

        // 3. Retry the failed note -> succeeds and saves unconfirmed mentions & signs
        shouldFail = false;
        await processor.retryNote(recordingNote.id);

        final doneNote = await notesRepo.getNoteById(recordingNote.id);
        expect(doneNote?.processingState, NoteProcessingState.done);
        expect(doneNote?.detectedState, 'frustrated');
        expect(doneNote?.ruleMentions, hasLength(1));
        expect(
          doneNote?.ruleMentions.first.confirmationStatus,
          ConfirmationStatus.pending,
        );
        expect(doneNote?.signs, hasLength(1));
        expect(
          doneNote?.signs.first.confirmationStatus,
          ConfirmationStatus.pending,
        );
      },
    );
  });

  group('Milestone 2 In-Session Voice Note & Observation Card Widget Flows', () {
    testWidgets(
      'One-tap voice note in Session Mode -> quiet observation cards appear -> confirm and dismiss',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390 * 3.0, 844 * 3.0);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = AppDatabase.inMemory();
        final clock = FakeClock(DateTime(2026, 11, 10, 9, 40));
        final wakelock = FakeWakelockService();
        final fakeRecorder = FakeVoiceRecorderService();
        final fakeGemini = FakeGeminiNoteService();
        final connectivity = FakeConnectivityService(initialOnline: true);

        final rulesRepo = DriftRulesRepository(db: db, clock: clock);
        final daySessionRepo = DriftDaySessionRepository(db: db, clock: clock);

        final rule = await rulesRepo.createRule(
          text: 'Stop after two losses before 10:30 AM.',
          reason: 'Because my worst days start with a third trade.',
        );
        final today = await daySessionRepo.ensureToday();
        await daySessionRepo.setFocusRule(dayId: today.id, ruleId: rule.id);
        await daySessionRepo.startSession();

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              wakelockServiceProvider.overrideWithValue(wakelock),
              voiceRecorderServiceProvider.overrideWithValue(fakeRecorder),
              voiceAudioPlayerServiceProvider.overrideWithValue(
                NoopVoiceAudioPlayerService(),
              ),
              geminiNoteServiceProvider.overrideWithValue(fakeGemini),
              networkConnectivityServiceProvider.overrideWithValue(
                connectivity,
              ),
            ],
            child: const SpotterApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Automatically in Session Mode
        expect(find.text('SESSION · 0m'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('session_mic_button')),
          findsOneWidget,
        );

        // 1. One tap to start recording
        await tester.tap(
          find.byKey(const ValueKey<String>('session_mic_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('stop_recording_button')),
          findsOneWidget,
        );

        // 2. One tap to stop recording -> processes via FakeGeminiNoteService
        await tester.tap(
          find.byKey(const ValueKey<String>('stop_recording_button')),
        );
        await tester.pumpAndSettle();

        // 3. Verify quiet observation cards appear beside the rule and for the sign
        expect(find.text('RULE AT RISK'), findsOneWidget);
        expect(
          find.text('\u201Cthat\'s two losses on NQ off the ORB\u201D'),
          findsOneWidget,
        );
        expect(find.text('SIGN · REVENGE TRADING'), findsOneWidget);
        expect(
          find.text('\u201CI just want to get it back right now\u201D'),
          findsOneWidget,
        );

        // 4. Confirm the rule mention ("That's right") and dismiss the sign ("Dismiss")
        await tester.tap(find.text("That's right").first);
        await tester.pumpAndSettle();
        expect(find.text('RULE AT RISK'), findsNothing);

        await tester.tap(find.text('Dismiss').first);
        await tester.pumpAndSettle();
        expect(find.text('SIGN · REVENGE TRADING'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await connectivity.dispose();
        final closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}
