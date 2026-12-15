/// Offline-resilient note processing queue that watches network connectivity,
/// recovers interrupted notes on startup, and processes queued notes through
/// [GeminiNoteService] (§5.2, §5.3, §5.4).
library;

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';
import '../../domain/repositories/notes_repository.dart';
import '../../domain/repositories/rules_repository.dart';
import 'app_preferences_service.dart';
import 'entitlement_service.dart';
import 'gemini_note_service.dart';

abstract interface class NetworkConnectivityService {
  Future<bool> isOnline();
  Stream<bool> get onConnectivityChanged;
}

final class ConnectivityPlusNetworkService
    implements NetworkConnectivityService {
  ConnectivityPlusNetworkService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  bool _hasConnection(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  @override
  Future<bool> isOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return _hasConnection(results);
    } on Object {
      return true;
    }
  }

  @override
  Stream<bool> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged.map(_hasConnection);
  }
}

final class AlwaysOnlineConnectivityService
    implements NetworkConnectivityService {
  const AlwaysOnlineConnectivityService();

  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

final class NoteQueueProcessor {
  NoteQueueProcessor({
    required NotesRepository notesRepository,
    required RulesRepository rulesRepository,
    required GeminiNoteService geminiService,
    required NetworkConnectivityService connectivityService,
    AppPreferencesService? preferencesService,
    EntitlementService? entitlementService,
    List<Duration> retryDelays = const <Duration>[
      Duration(seconds: 2),
      Duration(seconds: 6),
    ],
  }) : this._(
          notesRepo: notesRepository,
          rulesRepo: rulesRepository,
          geminiService: geminiService,
          connectivity: connectivityService,
          preferences: preferencesService,
          entitlement: entitlementService,
          retryDelays: retryDelays,
        );

  NoteQueueProcessor._({
    required this._notesRepo,
    required this._rulesRepo,
    required this._geminiService,
    required this._connectivity,
    required this._preferences,
    required this._entitlement,
    required this._retryDelays,
  }) {
    _connectivitySub = _connectivity.onConnectivityChanged.listen((online) {
      if (online) {
        unawaited(processQueue());
      }
    });
  }

  final NotesRepository _notesRepo;
  final RulesRepository _rulesRepo;
  final GeminiNoteService _geminiService;
  final NetworkConnectivityService _connectivity;
  final AppPreferencesService? _preferences;
  final EntitlementService? _entitlement;
  final List<Duration> _retryDelays;

  StreamSubscription<bool>? _connectivitySub;
  bool _isProcessing = false;
  bool _recheckRequested = false;

  /// Recovers any notes interrupted by a crash/kill and processes queued notes.
  Future<void> initializeAndRecover() async {
    await _notesRepo.recoverInterruptedNotes();
    await processQueue();
  }

  /// Processes all notes currently in [NoteProcessingState.waitingToUpload]
  /// if network connectivity is available.
  Future<void> processQueue() async {
    if (_isProcessing) {
      _recheckRequested = true;
      return;
    }

    final online = await _connectivity.isOnline();
    if (!online) {
      // Honest state: leave notes in waitingToUpload until connectivity returns.
      return;
    }

    _isProcessing = true;
    try {
      do {
        _recheckRequested = false;
        final queued = await _notesRepo.getQueuedNotes();
        for (final note in queued) {
          final stillOnline = await _connectivity.isOnline();
          if (!stillOnline) break;
          await _processSingleNote(note);
        }
      } while (_recheckRequested);
    } finally {
      _isProcessing = false;
    }
  }

  /// Retries a specific failed note immediately.
  Future<void> retryNote(String noteId) async {
    await _notesRepo.retryNote(noteId);
    await processQueue();
  }

  Future<void> _processSingleNote(JournalNote note) async {
    await _notesRepo.markNoteProcessing(note.id);
    try {
      final allRules = await _rulesRepo.getAllRules();
      final activeRules = allRules
          .where((r) => r.status == RuleStatus.active)
          .toList(growable: false);
      final ruleTextById = <String, String>{
        for (final r in activeRules) r.id: r.text,
      };
      final latestNote = await _notesRepo.getNoteById(note.id) ?? note;
      final vocabulary = await _preferences?.getTradingVocabulary();

      GeminiNoteInterpretation? interpretation;
      Object? lastError;
      for (int attempt = 0; attempt <= _retryDelays.length; attempt++) {
        try {
          interpretation = await _geminiService.interpretNote(
            note: latestNote,
            activeRules: activeRules,
            tradingVocabulary: vocabulary,
          );
          break;
        } on MalformedGeminiResponseException {
          rethrow;
        } on Object catch (e) {
          lastError = e;
          if (attempt < _retryDelays.length && _isTransientError(e)) {
            if (kDebugMode) {
              debugPrint(
                '[NoteQueueProcessor] Transient error on attempt ${attempt + 1}: $e',
              );
            }
            await Future<void>.delayed(_retryDelays[attempt]);
            continue;
          }
          rethrow;
        }
      }

      if (interpretation == null) {
        throw lastError ?? StateError('No interpretation returned.');
      }

      await _notesRepo.saveNoteInterpretation(
        noteId: note.id,
        interpretation: interpretation,
        ruleTextById: ruleTextById,
      );
      await _entitlement?.recordFreeAiNoteUsed();
    } on MalformedGeminiResponseException catch (e) {
      if (kDebugMode) {
        debugPrint('[NoteQueueProcessor] Malformed response: ${e.message}');
      }
      await _notesRepo.markNoteFailed(
        noteId: note.id,
        errorMessage: e.message,
      );
    } on Object catch (e) {
      if (kDebugMode) {
        debugPrint('[NoteQueueProcessor] Processing failed: $e');
      }
      await _notesRepo.markNoteFailed(
        noteId: note.id,
        errorMessage: _humanizeError(e),
      );
    }
  }

  bool _isTransientError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('timeout') ||
        text.contains('unavailable') ||
        text.contains('429') ||
        text.contains('503') ||
        text.contains('500') ||
        text.contains('resource_exhausted') ||
        text.contains('network');
  }

  String _humanizeError(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('network') ||
        text.contains('timeout')) {
      return 'Could not reach Gemini. Tap Retry when back online.';
    }
    if (text.contains('429') ||
        text.contains('resource_exhausted') ||
        text.contains('unavailable') ||
        text.contains('503')) {
      return 'Gemini is temporarily busy. Your recording is saved—tap Retry shortly.';
    }
    if (text.contains('appcheck') ||
        text.contains('app check') ||
        text.contains('permission_denied') ||
        text.contains('unauthenticated')) {
      return 'App verification failed. Update Spotter or tap Retry.';
    }
    return 'Processing failed. Your recording is saved—tap Retry.';
  }

  Future<void> dispose() async {
    await _connectivitySub?.cancel();
  }
}
