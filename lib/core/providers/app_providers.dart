import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/drift_day_session_repository.dart';
import '../../data/repositories/drift_notes_repository.dart';
import '../../data/repositories/drift_rules_repository.dart';
import '../../domain/clock/clock.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/reminder_settings.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/models/trading_session.dart';
import '../../domain/repositories/day_session_repository.dart';
import '../../domain/repositories/notes_repository.dart';
import '../../domain/repositories/rules_repository.dart';
import '../../domain/services/patterns_calculator.dart';
import '../services/app_lock_service.dart';
import '../services/app_preferences_service.dart';
import '../services/audio_player_service.dart';
import '../services/coingecko_solana_service.dart';
import '../services/data_portability_service.dart';
import '../services/entitlement_service.dart';
import '../services/gemini_note_service.dart';
import '../services/note_queue_processor.dart';
import '../services/reminder_notification_service.dart';
import '../services/voice_recorder_service.dart';
import '../services/wakelock_service.dart';

/// Injectable clock provider (defaults to [SystemClock], overridable in tests).
final Provider<Clock> clockProvider = Provider<Clock>((Ref ref) {
  return const SystemClock();
});

/// Injectable SQLite database provider (overridable with `AppDatabase.inMemory()` in tests).
final Provider<AppDatabase> appDatabaseProvider =
    Provider<AppDatabase>((Ref ref) {
  final AppDatabase db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Injectable WakelockService provider.
final Provider<WakelockService> wakelockServiceProvider =
    Provider<WakelockService>((Ref ref) {
  return const DeviceWakelockService();
});

/// Injectable ReminderNotificationService provider (§5.7).
final Provider<ReminderNotificationService> reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((Ref ref) {
  return FlutterLocalReminderNotificationService();
});

/// RulesRepository provider.
final Provider<RulesRepository> rulesRepositoryProvider =
    Provider<RulesRepository>((Ref ref) {
  return DriftRulesRepository(
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// DaySessionRepository provider.
final Provider<DaySessionRepository> daySessionRepositoryProvider =
    Provider<DaySessionRepository>((Ref ref) {
  return DriftDaySessionRepository(
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// NotesRepository provider.
final Provider<NotesRepository> notesRepositoryProvider =
    Provider<NotesRepository>((Ref ref) {
  return DriftNotesRepository(
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Injectable VoiceRecorderService provider.
final Provider<VoiceRecorderService> voiceRecorderServiceProvider =
    Provider<VoiceRecorderService>((Ref ref) {
  final service = RecordVoiceRecorderService();
  ref.onDispose(service.dispose);
  return service;
});

/// Injectable VoiceAudioPlayerService provider.
final Provider<VoiceAudioPlayerService> voiceAudioPlayerServiceProvider =
    Provider<VoiceAudioPlayerService>((Ref ref) {
  final player = JustAudioPlayerService();
  ref.onDispose(player.dispose);
  return player;
});

/// Streams current audio playback state.
final StreamProvider<VoicePlaybackState> voicePlaybackStateProvider =
    StreamProvider<VoicePlaybackState>((Ref ref) {
  final player = ref.watch(voiceAudioPlayerServiceProvider);
  return player.stateStream;
});

/// Injectable NetworkConnectivityService provider.
final Provider<NetworkConnectivityService> networkConnectivityServiceProvider =
    Provider<NetworkConnectivityService>((Ref ref) {
  return ConnectivityPlusNetworkService();
});

/// Injectable GeminiNoteService provider.
final Provider<GeminiNoteService> geminiNoteServiceProvider =
    Provider<GeminiNoteService>((Ref ref) {
  return FirebaseGeminiNoteService();
});

/// Injectable AppPreferencesService provider (persists theme mode & vocabulary).
final Provider<AppPreferencesService> appPreferencesServiceProvider =
    Provider<AppPreferencesService>((Ref ref) {
  return DriftAppPreferencesService(
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Streams the persisted [ThemeMode] from SQLite `app_settings`.
final StreamProvider<ThemeMode> themeModeStreamProvider =
    StreamProvider<ThemeMode>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchThemeMode();
});

/// Streams the persisted optional trading vocabulary string.
final StreamProvider<String> tradingVocabularyProvider =
    StreamProvider<String>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchTradingVocabulary();
});

/// Streams the persisted automatic audio retention window in days (`0` = forever).
final StreamProvider<int> audioRetentionDaysProvider =
    StreamProvider<int>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchAudioRetentionDays();
});

/// Streams whether optional biometric/device app lock is enabled.
final StreamProvider<bool> appLockEnabledProvider =
    StreamProvider<bool>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchAppLockEnabled();
});

/// Injectable CoinGecko Solana Onchain service for Volatility & Tilt Guard.
final Provider<CoinGeckoSolanaService> coinGeckoSolanaServiceProvider =
    Provider<CoinGeckoSolanaService>((Ref ref) {
  return const HttpCoinGeckoSolanaService();
});

/// Streams up to 3 watched Solana token mint addresses.
final StreamProvider<List<String>> solanaWatchlistProvider =
    StreamProvider<List<String>>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchSolanaWatchlist();
});

/// Streams the optional CoinGecko Pro / Analyst API key.
final StreamProvider<String> coinGeckoApiKeyProvider =
    StreamProvider<String>((Ref ref) {
  return ref.watch(appPreferencesServiceProvider).watchCoinGeckoApiKey();
});

/// Fetches live CoinGecko Solana market snapshots for the watched tokens.
/// Returns an empty list with zero network traffic when no tokens are watched.
final AutoDisposeFutureProvider<List<SolanaTokenSnapshot>>
    solanaMarketSnapshotsProvider =
    FutureProvider.autoDispose<List<SolanaTokenSnapshot>>((Ref ref) async {
  final List<String> mints =
      ref.watch(solanaWatchlistProvider).valueOrNull ?? const <String>[];
  if (mints.isEmpty) return const <SolanaTokenSnapshot>[];
  final String apiKey = ref.watch(coinGeckoApiKeyProvider).valueOrNull ?? '';
  return ref.watch(coinGeckoSolanaServiceProvider).fetchTokenSnapshots(
        mintAddresses: mints,
        apiKey: apiKey,
      );
});

/// Injectable AppLockService provider.
final Provider<AppLockService> appLockServiceProvider =
    Provider<AppLockService>((Ref ref) {
  return LocalAuthAppLockService();
});

/// Local-first JSON backup/restore & Markdown journal export service.
final Provider<DataPortabilityService> dataPortabilityServiceProvider =
    Provider<DataPortabilityService>((Ref ref) {
  return DataPortabilityService(
    db: ref.watch(appDatabaseProvider),
    rulesRepo: ref.watch(rulesRepositoryProvider),
    daySessionRepo: ref.watch(daySessionRepositoryProvider),
    notesRepo: ref.watch(notesRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Injectable EntitlementService provider (Free Core + Spotter Pro).
final Provider<EntitlementService> entitlementServiceProvider =
    Provider<EntitlementService>((Ref ref) {
  return LocalEntitlementService(
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Streams the current [EntitlementState] (Free Core vs Spotter Pro).
final StreamProvider<EntitlementState> entitlementProvider =
    StreamProvider<EntitlementState>((Ref ref) {
  return ref.watch(entitlementServiceProvider).watchEntitlement();
});

/// NoteQueueProcessor provider for offline queueing and Gemini processing.
final Provider<NoteQueueProcessor> noteQueueProcessorProvider =
    Provider<NoteQueueProcessor>((Ref ref) {
  final processor = NoteQueueProcessor(
    notesRepository: ref.watch(notesRepositoryProvider),
    rulesRepository: ref.watch(rulesRepositoryProvider),
    geminiService: ref.watch(geminiNoteServiceProvider),
    connectivityService: ref.watch(networkConnectivityServiceProvider),
    preferencesService: ref.watch(appPreferencesServiceProvider),
    entitlementService: ref.watch(entitlementServiceProvider),
  );
  ref.onDispose(processor.dispose);
  return processor;
});

/// Streams all active rules ordered by `sortOrder`.
final StreamProvider<List<TradingRule>> activeRulesProvider =
    StreamProvider<List<TradingRule>>((Ref ref) {
  return ref
      .watch(rulesRepositoryProvider)
      .watchRulesByStatus(RuleStatus.active);
});

/// Streams all paused rules ordered by `sortOrder`.
final StreamProvider<List<TradingRule>> pausedRulesProvider =
    StreamProvider<List<TradingRule>>((Ref ref) {
  return ref
      .watch(rulesRepositoryProvider)
      .watchRulesByStatus(RuleStatus.paused);
});

/// Streams all archived rules ordered by `sortOrder`.
final StreamProvider<List<TradingRule>> archivedRulesProvider =
    StreamProvider<List<TradingRule>>((Ref ref) {
  return ref
      .watch(rulesRepositoryProvider)
      .watchRulesByStatus(RuleStatus.archived);
});

/// Streams all non-deleted rules (active + paused + archived) to detect first-run state.
final StreamProvider<List<TradingRule>> allRulesProvider =
    StreamProvider<List<TradingRule>>((Ref ref) {
  return ref.watch(rulesRepositoryProvider).watchAllRules();
});

/// Streams whether the one-time `> 7 active rules` gentle notice has been dismissed.
final StreamProvider<bool> sevenRulesNoticeDismissedProvider =
    StreamProvider<bool>((Ref ref) {
  return ref.watch(rulesRepositoryProvider).watchSevenRulesNoticeDismissed();
});

/// Streams whether the user has seen the one-time first-recording privacy notice (§8).
final StreamProvider<bool> hasSeenPrivacyNoticeProvider =
    StreamProvider<bool>((Ref ref) {
  return ref.watch(notesRepositoryProvider).watchHasSeenPrivacyNotice();
});

/// Streams the user's optional session reminder settings (§5.7).
final StreamProvider<ReminderSettings> reminderSettingsProvider =
    StreamProvider<ReminderSettings>((Ref ref) {
  return ref.watch(daySessionRepositoryProvider).watchReminderSettings();
});

/// Ensures today's [TradingDay] exists and streams live updates to it.
final StreamProvider<TradingDay> todayProvider =
    StreamProvider<TradingDay>((Ref ref) async* {
  final DaySessionRepository repo = ref.watch(daySessionRepositoryProvider);
  final TradingDay ensured = await repo.ensureToday();
  yield* repo
      .watchDayByDateKey(ensured.dateKey)
      .where((TradingDay? day) => day != null)
      .cast<TradingDay>();
});

/// Streams all non-deleted [TradingDay]s in reverse chronological order.
final StreamProvider<List<TradingDay>> allDaysProvider =
    StreamProvider<List<TradingDay>>((Ref ref) {
  return ref.watch(daySessionRepositoryProvider).watchAllDays();
});

/// Streams all non-deleted [DayRuleResult] rows across all days.
final StreamProvider<List<DayRuleResult>> allRuleResultsProvider =
    StreamProvider<List<DayRuleResult>>((Ref ref) {
  return ref.watch(daySessionRepositoryProvider).watchAllRuleResults();
});

/// Streams all non-deleted [JournalNote]s across all days.
final StreamProvider<List<JournalNote>> allNotesProvider =
    StreamProvider<List<JournalNote>>((Ref ref) {
  return ref.watch(notesRepositoryProvider).watchAllNotes();
});

/// Streams the saved [DayRuleResult] snapshots for a specific [dayId].
final StreamProviderFamily<List<DayRuleResult>, String>
    ruleResultsForDayProvider =
    StreamProvider.family<List<DayRuleResult>, String>((Ref ref, String dayId) {
  return ref.watch(daySessionRepositoryProvider).watchRuleResultsForDay(dayId);
});

/// Combines all days, daily rule results, and notes into reverse-chronological
/// [DaySummary] items for Timeline and Patterns (§5.6).
final Provider<AsyncValue<List<DaySummary>>> daySummariesProvider =
    Provider<AsyncValue<List<DaySummary>>>((Ref ref) {
  final AsyncValue<List<TradingDay>> daysAsync = ref.watch(allDaysProvider);
  final AsyncValue<List<DayRuleResult>> resultsAsync =
      ref.watch(allRuleResultsProvider);
  final AsyncValue<List<JournalNote>> notesAsync = ref.watch(allNotesProvider);

  if (daysAsync.isLoading || resultsAsync.isLoading || notesAsync.isLoading) {
    if (!daysAsync.hasValue &&
        !resultsAsync.hasValue &&
        !notesAsync.hasValue) {
      return const AsyncValue<List<DaySummary>>.loading();
    }
  }

  final List<TradingDay> days = daysAsync.valueOrNull ?? const <TradingDay>[];
  final List<DayRuleResult> allResults =
      resultsAsync.valueOrNull ?? const <DayRuleResult>[];
  final List<JournalNote> allNotes =
      notesAsync.valueOrNull ?? const <JournalNote>[];

  final Map<String, List<DayRuleResult>> resultsByDayId =
      <String, List<DayRuleResult>>{};
  for (final DayRuleResult res in allResults) {
    resultsByDayId.putIfAbsent(res.dayId, () => <DayRuleResult>[]).add(res);
  }

  final Map<String, List<JournalNote>> notesByDayId =
      <String, List<JournalNote>>{};
  for (final JournalNote note in allNotes) {
    notesByDayId.putIfAbsent(note.dayId, () => <JournalNote>[]).add(note);
  }

  final List<DaySummary> summaries = days
      .map(
        (TradingDay day) => DaySummary(
          day: day,
          results: resultsByDayId[day.id] ?? const <DayRuleResult>[],
          notes: notesByDayId[day.id] ?? const <JournalNote>[],
        ),
      )
      .toList(growable: false);

  return AsyncValue<List<DaySummary>>.data(summaries);
});

/// Computed Patterns report (§5.6) from confirmed data only.
final Provider<AsyncValue<PatternsReport>> patternsReportProvider =
    Provider<AsyncValue<PatternsReport>>((Ref ref) {
  final AsyncValue<List<DaySummary>> summariesAsync =
      ref.watch(daySummariesProvider);
  final AsyncValue<List<TradingRule>> rulesAsync = ref.watch(allRulesProvider);
  final DateTime now = ref.watch(clockProvider).now();

  if (summariesAsync.isLoading && !summariesAsync.hasValue) {
    return const AsyncValue<PatternsReport>.loading();
  }

  final List<DaySummary> summaries =
      summariesAsync.valueOrNull ?? const <DaySummary>[];
  final List<TradingRule> rules =
      rulesAsync.valueOrNull ?? const <TradingRule>[];

  final PatternsReport report = PatternsCalculator.compute(
    allDays: summaries,
    allRules: rules,
    referenceNow: now,
  );
  return AsyncValue<PatternsReport>.data(report);
});

/// Streams the currently unfinished [TradingSession] (if any).
final StreamProvider<TradingSession?> activeSessionProvider =
    StreamProvider<TradingSession?>((Ref ref) {
  return ref.watch(daySessionRepositoryProvider).watchActiveSession();
});

/// Streams the [TradingDay] associated with a specific [dayId] (used in Session Mode
/// so a session that runs past midnight continues to display the focus rule of the
/// day on which the session started).
final StreamProviderFamily<TradingDay?, String> dayByIdProvider =
    StreamProvider.family<TradingDay?, String>((Ref ref, String dayId) {
  return ref.watch(daySessionRepositoryProvider).watchDayById(dayId);
});

/// Streams all non-deleted notes for a given [dayId].
final StreamProviderFamily<List<JournalNote>, String> notesForDayProvider =
    StreamProvider.family<List<JournalNote>, String>((Ref ref, String dayId) {
  return ref.watch(notesRepositoryProvider).watchNotesForDay(dayId);
});

/// Streams whether [dayId] has at least one finished session.
final StreamProviderFamily<bool, String> hasCompletedSessionForDayProvider =
    StreamProvider.family<bool, String>((Ref ref, String dayId) {
  return ref
      .watch(daySessionRepositoryProvider)
      .watchHasCompletedSessionForDay(dayId);
});

/// Live UI state for the one-tap voice recorder.
final class VoiceRecordingUiState {
  const VoiceRecordingUiState({
    this.isRecording = false,
    this.activeNoteId,
    this.elapsed = Duration.zero,
    this.normalizedLevel = 0.15,
    this.recentLevels = const <double>[
      0.18,
      0.24,
      0.16,
      0.32,
      0.22,
      0.18,
      0.28,
      0.20,
      0.15,
      0.25,
      0.18,
      0.22,
    ],
    this.bannerMessage,
  });

  final bool isRecording;
  final String? activeNoteId;
  final Duration elapsed;
  final double normalizedLevel;
  final List<double> recentLevels;
  final String? bannerMessage;

  String get formattedElapsed {
    final totalSeconds = elapsed.inSeconds;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  VoiceRecordingUiState copyWith({
    bool? isRecording,
    String? activeNoteId,
    bool clearActiveNoteId = false,
    Duration? elapsed,
    double? normalizedLevel,
    List<double>? recentLevels,
    String? bannerMessage,
    bool clearBannerMessage = false,
  }) {
    return VoiceRecordingUiState(
      isRecording: isRecording ?? this.isRecording,
      activeNoteId:
          clearActiveNoteId ? null : (activeNoteId ?? this.activeNoteId),
      elapsed: elapsed ?? this.elapsed,
      normalizedLevel: normalizedLevel ?? this.normalizedLevel,
      recentLevels: recentLevels ?? this.recentLevels,
      bannerMessage:
          clearBannerMessage ? null : (bannerMessage ?? this.bannerMessage),
    );
  }
}

/// Controller for one-tap voice recording and typed note submission (§3.2, §5.3).
final class VoiceRecordingController
    extends StateNotifier<VoiceRecordingUiState> {
  VoiceRecordingController({
    required VoiceRecorderService recorder,
    required NotesRepository notesRepo,
    required DaySessionRepository daySessionRepo,
    required NoteQueueProcessor queueProcessor,
    EntitlementService? entitlementService,
  }) : this._(
          recorder: recorder,
          notesRepo: notesRepo,
          daySessionRepo: daySessionRepo,
          queueProcessor: queueProcessor,
          entitlementService: entitlementService,
        );

  VoiceRecordingController._({
    required this._recorder,
    required this._notesRepo,
    required this._daySessionRepo,
    required this._queueProcessor,
    required this._entitlementService,
  }) : super(const VoiceRecordingUiState()) {
    _progressSub = _recorder.progressStream.listen((progress) {
      if (!mounted || !state.isRecording) return;
      final nextLevels = <double>[
        ...state.recentLevels.skip(1),
        progress.normalizedLevel,
      ];
      state = state.copyWith(
        elapsed: progress.elapsed,
        normalizedLevel: progress.normalizedLevel,
        recentLevels: nextLevels,
      );
    });
    try {
      _lifecycleListener = AppLifecycleListener(
        onPause: () {
          if (mounted && state.isRecording) {
            unawaited(stopRecording());
          }
        },
      );
    } on Object {
      // Safe fallback when constructed outside a WidgetsBinding (pure-Dart tests).
    }
  }

  final VoiceRecorderService _recorder;
  final NotesRepository _notesRepo;
  final DaySessionRepository _daySessionRepo;
  final NoteQueueProcessor _queueProcessor;
  final EntitlementService? _entitlementService;
  StreamSubscription<VoiceRecordingProgress>? _progressSub;
  AppLifecycleListener? _lifecycleListener;

  /// Resolves the target `dayId`, `sessionId`, and inferred `NoteMoment` from
  /// current session/day context without asking the user (§5.3).
  Future<({String dayId, String? sessionId, NoteMoment moment})>
      _resolveContext({
    bool forceInSession = false,
    String? overrideDayId,
    NoteMoment? overrideMoment,
  }) async {
    if (overrideDayId != null) {
      return (
        dayId: overrideDayId,
        sessionId: null,
        moment: overrideMoment ?? NoteMoment.close,
      );
    }
    final activeSession = await _daySessionRepo.getActiveSession();
    if (activeSession != null) {
      return (
        dayId: activeSession.dayId,
        sessionId: activeSession.id,
        moment: NoteMoment.during,
      );
    }
    final today = await _daySessionRepo.ensureToday();
    if (forceInSession) {
      return (
        dayId: today.id,
        sessionId: null,
        moment: NoteMoment.during,
      );
    }
    if (overrideMoment != null) {
      return (
        dayId: today.id,
        sessionId: null,
        moment: overrideMoment,
      );
    }
    final hasCompleted =
        await _daySessionRepo.hasCompletedSessionForDay(today.id);
    final moment = (today.isClosed || hasCompleted)
        ? NoteMoment.close
        : NoteMoment.before;
    return (
      dayId: today.id,
      sessionId: null,
      moment: moment,
    );
  }

  /// One-tap toggle: starts recording if idle, stops and queues if recording.
  Future<void> toggleRecording({
    bool inSessionMode = false,
    String? overrideDayId,
    NoteMoment? overrideMoment,
  }) async {
    if (state.isRecording) {
      await stopRecording();
    } else {
      await startRecording(
        inSessionMode: inSessionMode,
        overrideDayId: overrideDayId,
        overrideMoment: overrideMoment,
      );
    }
  }

  Future<void> startRecording({
    bool inSessionMode = false,
    String? overrideDayId,
    NoteMoment? overrideMoment,
  }) async {
    if (state.isRecording) return;

    final hasPermission = await _recorder.hasMicrophonePermission();
    if (!hasPermission) {
      state = state.copyWith(
        bannerMessage:
            'Microphone access is needed to record voice notes. You can also type a note.',
      );
      return;
    }

    // Mark the first-recording privacy notice seen if not already marked.
    await _notesRepo.markPrivacyNoticeSeen();

    final ctx = await _resolveContext(
      forceInSession: inSessionMode,
      overrideDayId: overrideDayId,
      overrideMoment: overrideMoment,
    );
    final targetPath = await _recorder.prepareTargetFilePath();

    // Persist row immediately so a recording in progress is never lost (§5.2).
    final note = await _notesRepo.startVoiceRecordingNote(
      dayId: ctx.dayId,
      sessionId: ctx.sessionId,
      moment: ctx.moment,
      audioFilePath: targetPath,
    );

    state = state.copyWith(
      isRecording: true,
      activeNoteId: note.id,
      elapsed: Duration.zero,
      normalizedLevel: 0.2,
      clearBannerMessage: true,
    );

    try {
      await _recorder.startRecording(
        filePath: targetPath,
        onMaxDurationReached: () {
          unawaited(stopRecording(reachedMaxDuration: true));
        },
      );
    } on Object {
      if (mounted) {
        state = state.copyWith(
          isRecording: false,
          clearActiveNoteId: true,
          elapsed: Duration.zero,
          bannerMessage:
              'Could not start microphone recording. Try again or type a note.',
        );
      }
      await _notesRepo.deleteNote(note.id);
    }
  }

  Future<void> stopRecording({bool reachedMaxDuration = false}) async {
    if (!state.isRecording) return;
    final noteId = state.activeNoteId;
    final completed = await _recorder.stopRecording(
      reachedMaxDuration: reachedMaxDuration,
    );

    state = state.copyWith(
      isRecording: false,
      clearActiveNoteId: true,
      elapsed: Duration.zero,
      bannerMessage: reachedMaxDuration
          ? 'Reached 3-minute note limit. Processing your note.'
          : null,
      clearBannerMessage: !reachedMaxDuration,
    );

    if (noteId != null) {
      await _notesRepo.finalizeVoiceRecordingNote(
        noteId: noteId,
        durationMs: completed?.durationMs ?? 1000,
      );
      unawaited(_queueProcessor.processQueue());
    }
  }

  /// Submits a typed note (voice is default, not the only way, §5.3).
  /// When Free Core has exhausted its 5 AI taste notes, saves locally without
  /// calling Gemini.
  Future<void> submitTextNote(
    String text, {
    bool inSessionMode = false,
    String? overrideDayId,
    NoteMoment? overrideMoment,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final entitlement = await _entitlementService?.getEntitlement();
    final bool useAi = entitlement?.canUseAi ?? true;
    if (useAi) {
      await _notesRepo.markPrivacyNoticeSeen();
    }
    final ctx = await _resolveContext(
      forceInSession: inSessionMode,
      overrideDayId: overrideDayId,
      overrideMoment: overrideMoment,
    );
    await _notesRepo.createTextNote(
      dayId: ctx.dayId,
      sessionId: ctx.sessionId,
      moment: ctx.moment,
      transcript: trimmed,
      processWithAi: useAi,
    );
    if (useAi) {
      unawaited(_queueProcessor.processQueue());
    }
  }

  void clearBanner() {
    state = state.copyWith(clearBannerMessage: true);
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    _progressSub?.cancel();
    super.dispose();
  }
}

final StateNotifierProvider<VoiceRecordingController, VoiceRecordingUiState>
    voiceRecordingControllerProvider =
    StateNotifierProvider<VoiceRecordingController, VoiceRecordingUiState>(
        (Ref ref) {
  return VoiceRecordingController(
    recorder: ref.watch(voiceRecorderServiceProvider),
    notesRepo: ref.watch(notesRepositoryProvider),
    daySessionRepo: ref.watch(daySessionRepositoryProvider),
    queueProcessor: ref.watch(noteQueueProcessorProvider),
    entitlementService: ref.watch(entitlementServiceProvider),
  );
});

/// Effective [ThemeMode], persisted in SQLite `app_settings` (defaults to
/// [ThemeMode.system] until changed in Settings).
final Provider<ThemeMode> themeModeProvider = Provider<ThemeMode>((Ref ref) {
  return ref.watch(themeModeStreamProvider).valueOrNull ?? ThemeMode.system;
});
