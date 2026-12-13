/// Local-first data portability: human-readable Markdown journal export and
/// versioned JSON backup & restore inside a single SQLite transaction.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../data/local/app_database.dart';
import '../../domain/clock/clock.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/repositories/day_session_repository.dart';
import '../../domain/repositories/notes_repository.dart';
import '../../domain/repositories/rules_repository.dart';

final class BackupFormatException implements Exception {
  const BackupFormatException(this.message);
  final String message;

  @override
  String toString() => 'BackupFormatException: $message';
}

final class SpotterBackupSummary {
  const SpotterBackupSummary({
    required this.rulesCount,
    required this.daysCount,
    required this.notesCount,
  });

  final int rulesCount;
  final int daysCount;
  final int notesCount;
}

final class DataPortabilityService {
  DataPortabilityService({
    required AppDatabase db,
    required RulesRepository rulesRepo,
    required DaySessionRepository daySessionRepo,
    required NotesRepository notesRepo,
    required Clock clock,
  }) : this._(
          db: db,
          rulesRepo: rulesRepo,
          daySessionRepo: daySessionRepo,
          notesRepo: notesRepo,
          clock: clock,
        );

  DataPortabilityService._({
    required this._db,
    required this._rulesRepo,
    required this._daySessionRepo,
    required this._notesRepo,
    required this._clock,
  });

  static const int kBackupSchemaVersion = 1;

  final AppDatabase _db;
  final RulesRepository _rulesRepo;
  final DaySessionRepository _daySessionRepo;
  final NotesRepository _notesRepo;
  final Clock _clock;

  /// Generates a clean, readable Markdown export of active rules and
  /// reverse-chronological trading days, results, notes, and confirmed signs.
  Future<String> exportMarkdown() async {
    final List<TradingRule> allRules = await _rulesRepo.getAllRules();
    final List<TradingDay> allDays = await _daySessionRepo.getAllDays();
    final List<DayRuleResult> allResults =
        await _daySessionRepo.watchAllRuleResults().first;
    final List<JournalNote> allNotes = await _notesRepo.getAllNotes();

    final Map<String, List<DayRuleResult>> resultsByDay =
        <String, List<DayRuleResult>>{};
    for (final r in allResults) {
      resultsByDay.putIfAbsent(r.dayId, () => <DayRuleResult>[]).add(r);
    }

    final Map<String, List<JournalNote>> notesByDay =
        <String, List<JournalNote>>{};
    for (final n in allNotes) {
      notesByDay.putIfAbsent(n.dayId, () => <JournalNote>[]).add(n);
    }

    final StringBuffer md = StringBuffer()
      ..writeln('# Spotter Trading Journal Export')
      ..writeln()
      ..writeln('Exported: ${_clock.now().toIso8601String()}')
      ..writeln()
      ..writeln('## Active Rules')
      ..writeln();

    final activeRules = allRules
        .where((r) => r.status == RuleStatus.active)
        .toList(growable: false);
    if (activeRules.isEmpty) {
      md.writeln('_No active rules._');
    } else {
      for (final rule in activeRules) {
        final reason = (rule.reason != null && rule.reason!.isNotEmpty)
            ? ' — _${rule.reason}_'
            : '';
        md.writeln('- **${rule.text}**$reason');
      }
    }

    md
      ..writeln()
      ..writeln('## Trading Days')
      ..writeln();

    if (allDays.isEmpty) {
      md.writeln('_No trading days recorded yet._');
    } else {
      for (final day in allDays) {
        final results = resultsByDay[day.id] ?? const <DayRuleResult>[];
        final notes = notesByDay[day.id] ?? const <JournalNote>[];
        final brokenCount =
            results.where((r) => r.outcome == DayRuleOutcome.broken).length;
        final statusBadge = !day.isClosed
            ? 'Open'
            : (brokenCount == 0 ? 'Clean day' : '$brokenCount broken');

        md.writeln('### ${day.dateKey} ($statusBadge)');
        if (day.focusRuleTextSnapshot != null &&
            day.focusRuleTextSnapshot!.isNotEmpty) {
          md.writeln('- **Focus:** ${day.focusRuleTextSnapshot}');
        }
        if (results.isNotEmpty) {
          md.writeln();
          for (final res in results) {
            final quotePart =
                (res.quote != null && res.quote!.isNotEmpty)
                    ? ' — "${res.quote}"'
                    : '';
            md.writeln(
              '- [${res.outcome.label}] ${res.ruleTextSnapshot}$quotePart',
            );
          }
        }
        if (notes.isNotEmpty) {
          md.writeln();
          for (final note in notes) {
            final statePart =
                (note.detectedState != null && note.detectedState!.isNotEmpty)
                    ? ' (${note.detectedState})'
                    : '';
            md.writeln('**${note.moment.label}$statePart**');
            if (note.summary != null && note.summary!.isNotEmpty) {
              md.writeln('> ${note.summary}');
            }
            if (note.transcript != null && note.transcript!.isNotEmpty) {
              md.writeln(note.transcript);
            }
            final confirmedSigns = note.signs
                .where((s) => s.confirmationStatus == ConfirmationStatus.confirmed)
                .toList(growable: false);
            for (final sign in confirmedSigns) {
              md.writeln(
                '- Confirmed sign: **${sign.sign.label}** — "${sign.supportingQuote}"',
              );
            }
            md.writeln();
          }
        }
        md.writeln();
      }
    }

    return md.toString().trimRight();
  }

  /// Serializes all SQLite tables into a portable, versioned JSON backup.
  Future<String> exportBackupJson() async {
    final rules = await _db.select(_db.rulesTable).get();
    final days = await _db.select(_db.daysTable).get();
    final sessions = await _db.select(_db.sessionsTable).get();
    final results = await _db.select(_db.dayRuleResultsTable).get();
    final notes = await _db.select(_db.notesTable).get();
    final mentions = await _db.select(_db.noteRuleMentionsTable).get();
    final signs = await _db.select(_db.noteSignDetectionsTable).get();
    final settings = await _db.select(_db.appSettingsTable).get();

    final Map<String, Object?> payload = <String, Object?>{
      'schemaVersion': kBackupSchemaVersion,
      'exportedAt': _clock.now().toIso8601String(),
      'rules': rules
          .map(
            (r) => <String, Object?>{
              'id': r.id,
              'text': r.ruleText,
              'reason': r.reason,
              'status': r.status,
              'sortOrder': r.sortOrder,
              'createdAt': r.createdAt.millisecondsSinceEpoch,
              'updatedAt': r.updatedAt.millisecondsSinceEpoch,
              'deletedAt': r.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'days': days
          .map(
            (d) => <String, Object?>{
              'id': d.id,
              'dateKey': d.dateKey,
              'focusRuleId': d.focusRuleId,
              'focusRuleTextSnapshot': d.focusRuleTextSnapshot,
              'focusRuleReasonSnapshot': d.focusRuleReasonSnapshot,
              'status': d.status,
              'closedAt': d.closedAt?.millisecondsSinceEpoch,
              'createdAt': d.createdAt.millisecondsSinceEpoch,
              'updatedAt': d.updatedAt.millisecondsSinceEpoch,
              'deletedAt': d.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'sessions': sessions
          .map(
            (s) => <String, Object?>{
              'id': s.id,
              'dayId': s.dayId,
              'startedAt': s.startedAt.millisecondsSinceEpoch,
              'endedAt': s.endedAt?.millisecondsSinceEpoch,
              'createdAt': s.createdAt.millisecondsSinceEpoch,
              'updatedAt': s.updatedAt.millisecondsSinceEpoch,
              'deletedAt': s.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'dayRuleResults': results
          .map(
            (r) => <String, Object?>{
              'id': r.id,
              'dayId': r.dayId,
              'ruleId': r.ruleId,
              'ruleTextSnapshot': r.ruleTextSnapshot,
              'ruleReasonSnapshot': r.ruleReasonSnapshot,
              'status': r.status,
              'quote': r.quote,
              'createdAt': r.createdAt.millisecondsSinceEpoch,
              'updatedAt': r.updatedAt.millisecondsSinceEpoch,
              'deletedAt': r.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'notes': notes
          .map(
            (n) => <String, Object?>{
              'id': n.id,
              'dayId': n.dayId,
              'sessionId': n.sessionId,
              'moment': n.moment,
              'inputKind': n.inputKind,
              'processingState': n.processingState,
              'durationMs': n.durationMs,
              'transcript': n.transcript,
              'summary': n.summary,
              'detectedState': n.detectedState,
              'errorMessage': n.errorMessage,
              'createdAt': n.createdAt.millisecondsSinceEpoch,
              'updatedAt': n.updatedAt.millisecondsSinceEpoch,
              'deletedAt': n.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'noteRuleMentions': mentions
          .map(
            (m) => <String, Object?>{
              'id': m.id,
              'noteId': m.noteId,
              'ruleId': m.ruleId,
              'ruleTextSnapshot': m.ruleTextSnapshot,
              'status': m.status,
              'supportingQuote': m.supportingQuote,
              'confirmationStatus': m.confirmationStatus,
              'createdAt': m.createdAt.millisecondsSinceEpoch,
              'updatedAt': m.updatedAt.millisecondsSinceEpoch,
              'deletedAt': m.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'noteSignDetections': signs
          .map(
            (s) => <String, Object?>{
              'id': s.id,
              'noteId': s.noteId,
              'sign': s.sign,
              'supportingQuote': s.supportingQuote,
              'confirmationStatus': s.confirmationStatus,
              'createdAt': s.createdAt.millisecondsSinceEpoch,
              'updatedAt': s.updatedAt.millisecondsSinceEpoch,
              'deletedAt': s.deletedAt?.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'appSettings': settings
          .map(
            (st) => <String, Object?>{
              'key': st.key,
              'value': st.value,
              'updatedAt': st.updatedAt.millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates and restores a JSON backup created by [exportBackupJson]
  /// atomically inside a single SQLite transaction.
  Future<SpotterBackupSummary> importBackupJson(String rawJson) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (e) {
      throw BackupFormatException('Invalid JSON backup: ${e.message}');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BackupFormatException('Expected a JSON object.');
    }
    final Map<String, Object?> payloadMap = decoded;
    final version = payloadMap['schemaVersion'];
    if (version is! int || version > kBackupSchemaVersion) {
      throw const BackupFormatException('Unsupported backup schema version.');
    }

    List<Map<String, Object?>> readList(String key) {
      final raw = payloadMap[key];
      if (raw == null) return const <Map<String, Object?>>[];
      if (raw is! List<Object?>) {
        throw BackupFormatException('Expected "$key" to be a list.');
      }
      return raw.whereType<Map<String, Object?>>().toList(growable: false);
    }

    DateTime reqDate(Object? ms) {
      if (ms is int) return DateTime.fromMillisecondsSinceEpoch(ms);
      throw const BackupFormatException('Missing or invalid timestamp.');
    }

    DateTime? optDate(Object? ms) =>
        ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

    final rules = readList('rules');
    final days = readList('days');
    final sessions = readList('sessions');
    final results = readList('dayRuleResults');
    final notes = readList('notes');
    final mentions = readList('noteRuleMentions');
    final signs = readList('noteSignDetections');
    final settings = readList('appSettings');

    await _db.transaction(() async {
      await _db.delete(_db.noteSignDetectionsTable).go();
      await _db.delete(_db.noteRuleMentionsTable).go();
      await _db.delete(_db.notesTable).go();
      await _db.delete(_db.dayRuleResultsTable).go();
      await _db.delete(_db.sessionsTable).go();
      await _db.delete(_db.daysTable).go();
      await _db.delete(_db.rulesTable).go();
      await _db.delete(_db.appSettingsTable).go();

      for (final r in rules) {
        await _db.into(_db.rulesTable).insert(
              RulesTableCompanion.insert(
                id: r['id']! as String,
                ruleText: r['text']! as String,
                reason: Value(r['reason'] as String?),
                status: r['status']! as String,
                sortOrder: r['sortOrder']! as int,
                createdAt: reqDate(r['createdAt']),
                updatedAt: reqDate(r['updatedAt']),
                deletedAt: Value(optDate(r['deletedAt'])),
              ),
            );
      }

      for (final d in days) {
        await _db.into(_db.daysTable).insert(
              DaysTableCompanion.insert(
                id: d['id']! as String,
                dateKey: d['dateKey']! as String,
                focusRuleId: Value(d['focusRuleId'] as String?),
                focusRuleTextSnapshot:
                    Value(d['focusRuleTextSnapshot'] as String?),
                focusRuleReasonSnapshot:
                    Value(d['focusRuleReasonSnapshot'] as String?),
                status: d['status']! as String,
                closedAt: Value(optDate(d['closedAt'])),
                createdAt: reqDate(d['createdAt']),
                updatedAt: reqDate(d['updatedAt']),
                deletedAt: Value(optDate(d['deletedAt'])),
              ),
            );
      }

      for (final s in sessions) {
        await _db.into(_db.sessionsTable).insert(
              SessionsTableCompanion.insert(
                id: s['id']! as String,
                dayId: s['dayId']! as String,
                startedAt: reqDate(s['startedAt']),
                endedAt: Value(optDate(s['endedAt'])),
                createdAt: reqDate(s['createdAt']),
                updatedAt: reqDate(s['updatedAt']),
                deletedAt: Value(optDate(s['deletedAt'])),
              ),
            );
      }

      for (final res in results) {
        await _db.into(_db.dayRuleResultsTable).insert(
              DayRuleResultsTableCompanion.insert(
                id: res['id']! as String,
                dayId: res['dayId']! as String,
                ruleId: res['ruleId']! as String,
                ruleTextSnapshot: res['ruleTextSnapshot']! as String,
                ruleReasonSnapshot: Value(res['ruleReasonSnapshot'] as String?),
                status: res['status']! as String,
                quote: Value(res['quote'] as String?),
                createdAt: reqDate(res['createdAt']),
                updatedAt: reqDate(res['updatedAt']),
                deletedAt: Value(optDate(res['deletedAt'])),
              ),
            );
      }

      for (final n in notes) {
        await _db.into(_db.notesTable).insert(
              NotesTableCompanion.insert(
                id: n['id']! as String,
                dayId: n['dayId']! as String,
                sessionId: Value(n['sessionId'] as String?),
                moment: n['moment']! as String,
                inputKind: n['inputKind']! as String,
                processingState: n['processingState']! as String,
                audioFilePath: const Value(null),
                durationMs: Value(n['durationMs'] as int?),
                transcript: Value(n['transcript'] as String?),
                summary: Value(n['summary'] as String?),
                detectedState: Value(n['detectedState'] as String?),
                errorMessage: Value(n['errorMessage'] as String?),
                createdAt: reqDate(n['createdAt']),
                updatedAt: reqDate(n['updatedAt']),
                deletedAt: Value(optDate(n['deletedAt'])),
              ),
            );
      }

      for (final m in mentions) {
        await _db.into(_db.noteRuleMentionsTable).insert(
              NoteRuleMentionsTableCompanion.insert(
                id: m['id']! as String,
                noteId: m['noteId']! as String,
                ruleId: m['ruleId']! as String,
                ruleTextSnapshot: m['ruleTextSnapshot']! as String,
                status: m['status']! as String,
                supportingQuote: m['supportingQuote']! as String,
                confirmationStatus: m['confirmationStatus']! as String,
                createdAt: reqDate(m['createdAt']),
                updatedAt: reqDate(m['updatedAt']),
                deletedAt: Value(optDate(m['deletedAt'])),
              ),
            );
      }

      for (final sg in signs) {
        await _db.into(_db.noteSignDetectionsTable).insert(
              NoteSignDetectionsTableCompanion.insert(
                id: sg['id']! as String,
                noteId: sg['noteId']! as String,
                sign: sg['sign']! as String,
                supportingQuote: sg['supportingQuote']! as String,
                confirmationStatus: sg['confirmationStatus']! as String,
                createdAt: reqDate(sg['createdAt']),
                updatedAt: reqDate(sg['updatedAt']),
                deletedAt: Value(optDate(sg['deletedAt'])),
              ),
            );
      }

      for (final st in settings) {
        await _db.into(_db.appSettingsTable).insert(
              AppSettingsTableCompanion.insert(
                key: st['key']! as String,
                value: st['value']! as String,
                updatedAt: reqDate(st['updatedAt']),
              ),
            );
      }
    });

    return SpotterBackupSummary(
      rulesCount: rules.where((r) => r['deletedAt'] == null).length,
      daysCount: days.where((d) => d['deletedAt'] == null).length,
      notesCount: notes.where((n) => n['deletedAt'] == null).length,
    );
  }
}
