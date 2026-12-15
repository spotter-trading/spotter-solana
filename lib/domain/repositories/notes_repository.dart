/// Pure-Dart repository interface for journal notes, rule mentions,
/// early-warning signs, and privacy/data controls.
library;

import '../models/journal_note.dart';

abstract interface class NotesRepository {
  /// Watches all non-deleted notes for [dayId], hydrated with their
  /// [NoteRuleMention]s and [NoteSignDetection]s.
  Stream<List<JournalNote>> watchNotesForDay(String dayId);

  /// Fetches all non-deleted notes for [dayId].
  Future<List<JournalNote>> getNotesForDay(String dayId);

  /// Watches all non-deleted notes across all days, ordered newest first.
  Stream<List<JournalNote>> watchAllNotes();

  /// Fetches all non-deleted notes across all days, ordered newest first.
  Future<List<JournalNote>> getAllNotes();

  /// Fetches a single note by [noteId], or `null` if not found / deleted.
  Future<JournalNote?> getNoteById(String noteId);

  /// Returns notes in [NoteProcessingState.waitingToUpload] or
  /// [NoteProcessingState.recording] (interrupted recording recovery) so the
  /// queue processor can process them.
  Future<List<JournalNote>> getQueuedNotes();

  /// Recovers any notes left in [NoteProcessingState.recording] or
  /// [NoteProcessingState.processing] after an unexpected app termination.
  Future<void> recoverInterruptedNotes();

  /// Immediately persists a note in [NoteProcessingState.recording] when the
  /// user taps the mic, ensuring a recording in progress is never lost (§5.2).
  Future<JournalNote> startVoiceRecordingNote({
    required String dayId,
    String? sessionId,
    required NoteMoment moment,
    required String audioFilePath,
  });

  /// Finalizes an active voice recording and transitions it to
  /// [NoteProcessingState.waitingToUpload].
  Future<JournalNote> finalizeVoiceRecordingNote({
    required String noteId,
    required int durationMs,
  });

  /// Creates a typed note. When [processWithAi] is `true`, queues it as
  /// [NoteProcessingState.waitingToUpload]; otherwise saves locally as
  /// [NoteProcessingState.done] (Free Core local journal).
  Future<JournalNote> createTextNote({
    required String dayId,
    String? sessionId,
    required NoteMoment moment,
    required String transcript,
    bool processWithAi = true,
  });

  /// Marks [noteId] as [NoteProcessingState.processing].
  Future<void> markNoteProcessing(String noteId);

  /// Saves validated Gemini interpretation results and marks [noteId] as
  /// [NoteProcessingState.done]. All mentions and signs start as
  /// [ConfirmationStatus.pending] ("unconfirmed", §3.4).
  Future<JournalNote> saveNoteInterpretation({
    required String noteId,
    required GeminiNoteInterpretation interpretation,
    required Map<String, String> ruleTextById,
  });

  /// Marks [noteId] as [NoteProcessingState.failed] while preserving its audio
  /// and transcript for unlimited retries (§5.3).
  Future<void> markNoteFailed({
    required String noteId,
    required String errorMessage,
  });

  /// Updates the transcript of [noteId] when the user fixes a transcription error.
  Future<void> updateTranscript({
    required String noteId,
    required String transcript,
    bool queueForReprocessing = false,
  });

  /// Re-queues a failed (or edited) note as [NoteProcessingState.waitingToUpload].
  Future<void> retryNote(String noteId);

  /// Confirms or dismisses a rule mention (§3.3, §3.4, §5.5).
  Future<void> setRuleMentionConfirmation({
    required String mentionId,
    required ConfirmationStatus status,
  });

  /// Confirms or dismisses an early-warning sign (§3.3, §3.4, §5.5).
  Future<void> setSignConfirmation({
    required String signDetectionId,
    required ConfirmationStatus status,
  });

  /// Deletes a note (soft-deletes rows and removes local audio file if present).
  Future<void> deleteNote(String noteId);

  /// Streams whether the user has seen the one-time first-recording privacy notice (§8).
  Stream<bool> watchHasSeenPrivacyNotice();

  /// Returns whether the user has seen the one-time first-recording privacy notice (§8).
  Future<bool> hasSeenPrivacyNotice();

  /// Marks the one-time first-recording privacy notice as seen (§8).
  Future<void> markPrivacyNoticeSeen();

  /// Deletes all audio files on the device while retaining transcripts,
  /// summaries, rule mentions, signs, and daily results (§8).
  /// Returns the count of notes whose audio was cleared.
  Future<int> deleteAllAudioKeepTranscripts();

  /// Deletes `.m4a` audio files for already-transcribed (`done`) notes older
  /// than [retentionDays], while keeping transcripts and patterns intact.
  /// Returns the count of notes whose audio was pruned.
  Future<int> pruneExpiredAudio({required int retentionDays});

  /// Deletes all local audio files and wipes all database tables (`rules`,
  /// `days`, `sessions`, `day_rule_results`, `notes`, `note_rule_mentions`,
  /// `note_sign_detections`, `app_settings`) (§8).
  Future<void> deleteEverything();
}
