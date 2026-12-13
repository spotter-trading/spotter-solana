import 'dart:io';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock/clock.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/repositories/notes_repository.dart';
import '../local/app_database.dart';

final class DriftNotesRepository implements NotesRepository {
  DriftNotesRepository({
    required this._db,
    required this._clock,
    this._uuid = const Uuid(),
  });

  static const String _kHasSeenPrivacyNoticeKey =
      'has_seen_recording_privacy_notice';

  final AppDatabase _db;
  final Clock _clock;
  final Uuid _uuid;

  @override
  Stream<List<JournalNote>> watchNotesForDay(String dayId) {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: <ResultSetImplementation<Table, Object?>>{
            _db.notesTable,
            _db.noteRuleMentionsTable,
            _db.noteSignDetectionsTable,
          },
        )
        .watch()
        .asyncMap((_) => getNotesForDay(dayId));
  }

  @override
  Future<List<JournalNote>> getNotesForDay(String dayId) async {
    final query = _db.select(_db.notesTable)
      ..where((t) => t.dayId.equals(dayId) & t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
    final rows = await query.get();
    return _hydrateNotes(rows);
  }

  @override
  Stream<List<JournalNote>> watchAllNotes() {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: <ResultSetImplementation<Table, Object?>>{
            _db.notesTable,
            _db.noteRuleMentionsTable,
            _db.noteSignDetectionsTable,
          },
        )
        .watch()
        .asyncMap((_) => getAllNotes());
  }

  @override
  Future<List<JournalNote>> getAllNotes() async {
    final query = _db.select(_db.notesTable)
      ..where((t) => t.deletedAt.isNull())
      ..orderBy([
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
    final rows = await query.get();
    return _hydrateNotes(rows);
  }

  @override
  Future<JournalNote?> getNoteById(String noteId) async {
    final query = _db.select(_db.notesTable)
      ..where((t) => t.id.equals(noteId) & t.deletedAt.isNull())
      ..limit(1);
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final hydrated = await _hydrateNotes(<NoteRow>[row]);
    return hydrated.firstOrNull;
  }

  @override
  Future<List<JournalNote>> getQueuedNotes() async {
    final query = _db.select(_db.notesTable)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            t.processingState.equals(
              NoteProcessingState.waitingToUpload.dbValue,
            ),
      )
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    final rows = await query.get();
    return _hydrateNotes(rows);
  }

  @override
  Future<void> recoverInterruptedNotes() async {
    final now = _clock.now();
    final interruptedQuery = _db.select(_db.notesTable)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            (t.processingState.equals(NoteProcessingState.recording.dbValue) |
                t.processingState.equals(
                  NoteProcessingState.processing.dbValue,
                )),
      );
    final rows = await interruptedQuery.get();
    for (final row in rows) {
      if (row.processingState == NoteProcessingState.processing.dbValue) {
        await (_db.update(_db.notesTable)..where((t) => t.id.equals(row.id)))
            .write(
              NotesTableCompanion(
                processingState: Value(
                  NoteProcessingState.waitingToUpload.dbValue,
                ),
                updatedAt: Value(now),
              ),
            );
      } else if (row.processingState == NoteProcessingState.recording.dbValue) {
        final audioPath = row.audioFilePath;
        var hasValidFile = false;
        if (audioPath != null && audioPath.isNotEmpty) {
          final file = File(audioPath);
          if (file.existsSync() && file.lengthSync() > 0) {
            hasValidFile = true;
          }
        }
        if (hasValidFile) {
          await (_db.update(_db.notesTable)..where((t) => t.id.equals(row.id)))
              .write(
                NotesTableCompanion(
                  processingState: Value(
                    NoteProcessingState.waitingToUpload.dbValue,
                  ),
                  updatedAt: Value(now),
                ),
              );
        } else {
          await (_db.update(_db.notesTable)..where((t) => t.id.equals(row.id)))
              .write(
                NotesTableCompanion(
                  processingState: Value(NoteProcessingState.failed.dbValue),
                  errorMessage: const Value(
                    'Recording was interrupted before audio could be saved.',
                  ),
                  updatedAt: Value(now),
                ),
              );
        }
      }
    }
  }

  @override
  Future<JournalNote> startVoiceRecordingNote({
    required String dayId,
    String? sessionId,
    required NoteMoment moment,
    required String audioFilePath,
  }) async {
    final now = _clock.now();
    final id = _uuid.v4();
    await _db.into(_db.notesTable).insert(
          NotesTableCompanion.insert(
            id: id,
            dayId: dayId,
            sessionId: Value(sessionId),
            moment: moment.dbValue,
            inputKind: NoteInputKind.voice.dbValue,
            processingState: NoteProcessingState.recording.dbValue,
            audioFilePath: Value(audioFilePath),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await getNoteById(id))!;
  }

  @override
  Future<JournalNote> finalizeVoiceRecordingNote({
    required String noteId,
    required int durationMs,
  }) async {
    final now = _clock.now();
    await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId))).write(
      NotesTableCompanion(
        processingState: Value(NoteProcessingState.waitingToUpload.dbValue),
        durationMs: Value(durationMs),
        errorMessage: const Value(null),
        updatedAt: Value(now),
      ),
    );
    return (await getNoteById(noteId))!;
  }

  @override
  Future<JournalNote> createTextNote({
    required String dayId,
    String? sessionId,
    required NoteMoment moment,
    required String transcript,
    bool processWithAi = true,
  }) async {
    final now = _clock.now();
    final id = _uuid.v4();
    final initialState = processWithAi
        ? NoteProcessingState.waitingToUpload.dbValue
        : NoteProcessingState.done.dbValue;
    await _db.into(_db.notesTable).insert(
          NotesTableCompanion.insert(
            id: id,
            dayId: dayId,
            sessionId: Value(sessionId),
            moment: moment.dbValue,
            inputKind: NoteInputKind.text.dbValue,
            processingState: initialState,
            transcript: Value(transcript.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await getNoteById(id))!;
  }

  @override
  Future<void> markNoteProcessing(String noteId) async {
    final now = _clock.now();
    await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId))).write(
      NotesTableCompanion(
        processingState: Value(NoteProcessingState.processing.dbValue),
        errorMessage: const Value(null),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<JournalNote> saveNoteInterpretation({
    required String noteId,
    required GeminiNoteInterpretation interpretation,
    required Map<String, String> ruleTextById,
  }) async {
    final now = _clock.now();
    await _db.transaction(() async {
      await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId)))
          .write(
            NotesTableCompanion(
              processingState: Value(NoteProcessingState.done.dbValue),
              transcript: Value(interpretation.transcript),
              summary: Value(interpretation.summary),
              detectedState: Value(interpretation.state),
              errorMessage: const Value(null),
              updatedAt: Value(now),
            ),
          );

      // Soft-delete any prior mentions/signs for this note before writing fresh ones.
      await (_db.update(_db.noteRuleMentionsTable)
            ..where((t) => t.noteId.equals(noteId) & t.deletedAt.isNull()))
          .write(
            NoteRuleMentionsTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await (_db.update(_db.noteSignDetectionsTable)
            ..where((t) => t.noteId.equals(noteId) & t.deletedAt.isNull()))
          .write(
            NoteSignDetectionsTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );

      for (final mention in interpretation.ruleMentions) {
        final ruleText = ruleTextById[mention.ruleId];
        if (ruleText == null) continue;
        await _db.into(_db.noteRuleMentionsTable).insert(
              NoteRuleMentionsTableCompanion.insert(
                id: _uuid.v4(),
                noteId: noteId,
                ruleId: mention.ruleId,
                ruleTextSnapshot: ruleText,
                status: mention.status.dbValue,
                supportingQuote: mention.supportingQuote,
                confirmationStatus: ConfirmationStatus.pending.dbValue,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      for (final sign in interpretation.signs) {
        await _db.into(_db.noteSignDetectionsTable).insert(
              NoteSignDetectionsTableCompanion.insert(
                id: _uuid.v4(),
                noteId: noteId,
                sign: sign.sign.dbValue,
                supportingQuote: sign.supportingQuote,
                confirmationStatus: ConfirmationStatus.pending.dbValue,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });
    return (await getNoteById(noteId))!;
  }

  @override
  Future<void> markNoteFailed({
    required String noteId,
    required String errorMessage,
  }) async {
    final now = _clock.now();
    await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId))).write(
      NotesTableCompanion(
        processingState: Value(NoteProcessingState.failed.dbValue),
        errorMessage: Value(errorMessage),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<void> updateTranscript({
    required String noteId,
    required String transcript,
    bool queueForReprocessing = false,
  }) async {
    final now = _clock.now();
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) return;
    await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId))).write(
      NotesTableCompanion(
        transcript: Value(trimmed),
        processingState: queueForReprocessing
            ? Value(NoteProcessingState.waitingToUpload.dbValue)
            : const Value.absent(),
        errorMessage: queueForReprocessing
            ? const Value(null)
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<void> retryNote(String noteId) async {
    final now = _clock.now();
    await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId))).write(
      NotesTableCompanion(
        processingState: Value(NoteProcessingState.waitingToUpload.dbValue),
        errorMessage: const Value(null),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<void> setRuleMentionConfirmation({
    required String mentionId,
    required ConfirmationStatus status,
  }) async {
    final now = _clock.now();
    await (_db.update(_db.noteRuleMentionsTable)
          ..where((t) => t.id.equals(mentionId)))
        .write(
          NoteRuleMentionsTableCompanion(
            confirmationStatus: Value(status.dbValue),
            updatedAt: Value(now),
          ),
        );
  }

  @override
  Future<void> setSignConfirmation({
    required String signDetectionId,
    required ConfirmationStatus status,
  }) async {
    final now = _clock.now();
    await (_db.update(_db.noteSignDetectionsTable)
          ..where((t) => t.id.equals(signDetectionId)))
        .write(
          NoteSignDetectionsTableCompanion(
            confirmationStatus: Value(status.dbValue),
            updatedAt: Value(now),
          ),
        );
  }

  @override
  Future<void> deleteNote(String noteId) async {
    final now = _clock.now();
    final note = await getNoteById(noteId);
    await _db.transaction(() async {
      await (_db.update(_db.notesTable)..where((t) => t.id.equals(noteId)))
          .write(
            NotesTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await (_db.update(_db.noteRuleMentionsTable)
            ..where((t) => t.noteId.equals(noteId) & t.deletedAt.isNull()))
          .write(
            NoteRuleMentionsTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await (_db.update(_db.noteSignDetectionsTable)
            ..where((t) => t.noteId.equals(noteId) & t.deletedAt.isNull()))
          .write(
            NoteSignDetectionsTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    });
    if (note?.audioFilePath != null && note!.audioFilePath!.isNotEmpty) {
      final file = File(note.audioFilePath!);
      if (file.existsSync()) {
        try {
          await file.delete();
        } on Object {
          // Ignore file system error on deletion.
        }
      }
    }
  }

  @override
  Stream<bool> watchHasSeenPrivacyNotice() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kHasSeenPrivacyNoticeKey));
    return query.watchSingleOrNull().map((row) => row?.value == 'true');
  }

  @override
  Future<bool> hasSeenPrivacyNotice() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kHasSeenPrivacyNoticeKey))
          ..limit(1))
        .getSingleOrNull();
    return row?.value == 'true';
  }

  @override
  Future<void> markPrivacyNoticeSeen() async {
    final now = _clock.now();
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kHasSeenPrivacyNoticeKey,
            value: 'true',
            updatedAt: now,
          ),
        );
  }

  @override
  Future<int> deleteAllAudioKeepTranscripts() async {
    final now = _clock.now();
    // Only delete audio for notes that are already transcribed (`done`) or
    // soft-deleted so queued/failed recordings are never lost before upload.
    final rowsWithAudio = await (_db.select(_db.notesTable)
          ..where(
            (t) =>
                t.audioFilePath.isNotNull() &
                (t.processingState.equals(NoteProcessingState.done.dbValue) |
                    t.deletedAt.isNotNull()),
          ))
        .get();

    var clearedCount = 0;
    final clearedIds = <String>[];
    for (final row in rowsWithAudio) {
      clearedIds.add(row.id);
      final path = row.audioFilePath;
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (file.existsSync()) {
          try {
            await file.delete();
          } on Object {
            // Ignore file system error on deletion.
          }
        }
      }
      if (row.deletedAt == null) {
        clearedCount++;
      }
    }

    if (clearedIds.isNotEmpty) {
      await (_db.update(_db.notesTable)..where((t) => t.id.isIn(clearedIds)))
          .write(
            NotesTableCompanion(
              audioFilePath: const Value(null),
              updatedAt: Value(now),
            ),
          );
    }

    return clearedCount;
  }

  @override
  Future<int> pruneExpiredAudio({required int retentionDays}) async {
    if (retentionDays <= 0) return 0;
    final now = _clock.now();
    final cutoff = now.subtract(Duration(days: retentionDays));

    final expiredRows = await (_db.select(_db.notesTable)
          ..where(
            (t) =>
                t.audioFilePath.isNotNull() &
                t.processingState.equals(NoteProcessingState.done.dbValue) &
                t.createdAt.isSmallerThanValue(cutoff),
          ))
        .get();

    if (expiredRows.isEmpty) return 0;

    final clearedIds = <String>[];
    var clearedCount = 0;
    for (final row in expiredRows) {
      clearedIds.add(row.id);
      final path = row.audioFilePath;
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (file.existsSync()) {
          try {
            await file.delete();
          } on Object {
            // Ignore file system error on deletion.
          }
        }
      }
      if (row.deletedAt == null) {
        clearedCount++;
      }
    }

    await (_db.update(_db.notesTable)..where((t) => t.id.isIn(clearedIds)))
        .write(
          NotesTableCompanion(
            audioFilePath: const Value(null),
            updatedAt: Value(now),
          ),
        );

    return clearedCount;
  }

  @override
  Future<void> deleteEverything() async {
    final rowsWithAudio = await (_db.select(_db.notesTable)
          ..where((t) => t.audioFilePath.isNotNull()))
        .get();
    for (final row in rowsWithAudio) {
      final path = row.audioFilePath;
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (file.existsSync()) {
          try {
            await file.delete();
          } on Object {
            // Ignore file system error on deletion.
          }
        }
      }
    }

    await _db.transaction(() async {
      await _db.delete(_db.noteSignDetectionsTable).go();
      await _db.delete(_db.noteRuleMentionsTable).go();
      await _db.delete(_db.notesTable).go();
      await _db.delete(_db.dayRuleResultsTable).go();
      await _db.delete(_db.sessionsTable).go();
      await _db.delete(_db.daysTable).go();
      await _db.delete(_db.rulesTable).go();
      await _db.delete(_db.appSettingsTable).go();
    });
  }

  Future<List<JournalNote>> _hydrateNotes(List<NoteRow> rows) async {
    if (rows.isEmpty) return const <JournalNote>[];
    final noteIds = rows.map((r) => r.id).toList();

    final mentionsQuery = _db.select(_db.noteRuleMentionsTable)
      ..where((t) => t.noteId.isIn(noteIds) & t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    final mentionRows = await mentionsQuery.get();

    final signsQuery = _db.select(_db.noteSignDetectionsTable)
      ..where((t) => t.noteId.isIn(noteIds) & t.deletedAt.isNull())
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    final signRows = await signsQuery.get();

    final mentionsByNoteId = <String, List<NoteRuleMention>>{};
    for (final m in mentionRows) {
      final status = RuleMentionStatus.tryFromDb(m.status);
      if (status == null) continue;
      mentionsByNoteId.putIfAbsent(m.noteId, () => <NoteRuleMention>[]).add(
            NoteRuleMention(
              id: m.id,
              noteId: m.noteId,
              ruleId: m.ruleId,
              ruleTextSnapshot: m.ruleTextSnapshot,
              status: status,
              supportingQuote: m.supportingQuote,
              confirmationStatus:
                  ConfirmationStatus.fromDb(m.confirmationStatus),
              createdAt: m.createdAt,
              updatedAt: m.updatedAt,
            ),
          );
    }

    final signsByNoteId = <String, List<NoteSignDetection>>{};
    for (final s in signRows) {
      final sign = EarlyWarningSign.tryFromDb(s.sign);
      if (sign == null) continue;
      signsByNoteId.putIfAbsent(s.noteId, () => <NoteSignDetection>[]).add(
            NoteSignDetection(
              id: s.id,
              noteId: s.noteId,
              sign: sign,
              supportingQuote: s.supportingQuote,
              confirmationStatus:
                  ConfirmationStatus.fromDb(s.confirmationStatus),
              createdAt: s.createdAt,
              updatedAt: s.updatedAt,
            ),
          );
    }

    return rows
        .map(
          (row) => JournalNote(
            id: row.id,
            dayId: row.dayId,
            sessionId: row.sessionId,
            moment: NoteMoment.fromDb(row.moment),
            inputKind: NoteInputKind.fromDb(row.inputKind),
            processingState: NoteProcessingState.fromDb(row.processingState),
            audioFilePath: row.audioFilePath,
            durationMs: row.durationMs,
            transcript: row.transcript,
            summary: row.summary,
            detectedState: row.detectedState,
            errorMessage: row.errorMessage,
            ruleMentions:
                mentionsByNoteId[row.id] ?? const <NoteRuleMention>[],
            signs: signsByNoteId[row.id] ?? const <NoteSignDetection>[],
            createdAt: row.createdAt,
            updatedAt: row.updatedAt,
            deletedAt: row.deletedAt,
          ),
        )
        .toList();
  }
}
