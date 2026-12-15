import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

@DataClassName('RuleRow')
class RulesTable extends Table {
  @override
  String get tableName => 'rules';

  TextColumn get id => text()();
  TextColumn get ruleText => text().named('text')();
  TextColumn get reason => text().nullable()();
  TextColumn get status => text()();
  IntColumn get sortOrder => integer().named('sort_order')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('DayRow')
class DaysTable extends Table {
  @override
  String get tableName => 'days';

  TextColumn get id => text()();
  TextColumn get dateKey => text().named('date_key')();
  TextColumn get focusRuleId => text().named('focus_rule_id').nullable()();
  TextColumn get focusRuleTextSnapshot =>
      text().named('focus_rule_text_snapshot').nullable()();
  TextColumn get focusRuleReasonSnapshot =>
      text().named('focus_rule_reason_snapshot').nullable()();
  TextColumn get status => text()();
  DateTimeColumn get closedAt => dateTime().named('closed_at').nullable()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('SessionRow')
class SessionsTable extends Table {
  @override
  String get tableName => 'sessions';

  TextColumn get id => text()();
  TextColumn get dayId => text().named('day_id')();
  DateTimeColumn get startedAt => dateTime().named('started_at')();
  DateTimeColumn get endedAt => dateTime().named('ended_at').nullable()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('DayRuleResultRow')
class DayRuleResultsTable extends Table {
  @override
  String get tableName => 'day_rule_results';

  TextColumn get id => text()();
  TextColumn get dayId => text().named('day_id')();
  TextColumn get ruleId => text().named('rule_id')();
  TextColumn get ruleTextSnapshot => text().named('rule_text_snapshot')();
  TextColumn get ruleReasonSnapshot =>
      text().named('rule_reason_snapshot').nullable()();
  TextColumn get status => text()();
  TextColumn get quote => text().nullable()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('NoteRow')
class NotesTable extends Table {
  @override
  String get tableName => 'notes';

  TextColumn get id => text()();
  TextColumn get dayId => text().named('day_id')();
  TextColumn get sessionId => text().named('session_id').nullable()();
  TextColumn get moment => text()();
  TextColumn get inputKind => text().named('input_kind')();
  TextColumn get processingState => text().named('processing_state')();
  TextColumn get audioFilePath => text().named('audio_file_path').nullable()();
  IntColumn get durationMs => integer().named('duration_ms').nullable()();
  TextColumn get transcript => text().nullable()();
  TextColumn get summary => text().nullable()();
  TextColumn get detectedState => text().named('detected_state').nullable()();
  TextColumn get errorMessage => text().named('error_message').nullable()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('NoteRuleMentionRow')
class NoteRuleMentionsTable extends Table {
  @override
  String get tableName => 'note_rule_mentions';

  TextColumn get id => text()();
  TextColumn get noteId => text().named('note_id')();
  TextColumn get ruleId => text().named('rule_id')();
  TextColumn get ruleTextSnapshot => text().named('rule_text_snapshot')();
  TextColumn get status => text()();
  TextColumn get supportingQuote => text().named('supporting_quote')();
  TextColumn get confirmationStatus => text().named('confirmation_status')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('NoteSignDetectionRow')
class NoteSignDetectionsTable extends Table {
  @override
  String get tableName => 'note_sign_detections';

  TextColumn get id => text()();
  TextColumn get noteId => text().named('note_id')();
  TextColumn get sign => text()();
  TextColumn get supportingQuote => text().named('supporting_quote')();
  TextColumn get confirmationStatus => text().named('confirmation_status')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  DateTimeColumn get deletedAt => dateTime().named('deleted_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

@DataClassName('AppSettingRow')
class AppSettingsTable extends Table {
  @override
  String get tableName => 'app_settings';

  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}

@DriftDatabase(
  tables: <Type>[
    RulesTable,
    DaysTable,
    SessionsTable,
    DayRuleResultsTable,
    NotesTable,
    NoteRuleMentionsTable,
    NoteSignDetectionsTable,
    AppSettingsTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  factory AppDatabase.inMemory() {
    return AppDatabase(NativeDatabase.memory());
  }

  @override
  int get schemaVersion => 3;

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_days_date_key ON days (date_key)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_notes_day_deleted ON notes (day_id, deleted_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_notes_state_deleted ON notes (processing_state, deleted_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_mentions_note_deleted ON note_rule_mentions (note_id, deleted_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_signs_note_deleted ON note_sign_detections (note_id, deleted_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_results_day_deleted ON day_rule_results (day_id, deleted_at)',
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            await m.createTable(notesTable);
            await m.createTable(noteRuleMentionsTable);
            await m.createTable(noteSignDetectionsTable);
          }
          if (from < 3) {
            await _createIndexes();
          }
        },
      );

  static LazyDatabase _openConnection() {
    return LazyDatabase(() async {
      final Directory dbFolder = await getApplicationDocumentsDirectory();
      final File file = File(p.join(dbFolder.path, 'spotter.sqlite'));
      return NativeDatabase.createInBackground(file);
    });
  }
}
