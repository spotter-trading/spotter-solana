import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock/clock.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/reminder_settings.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/models/trading_session.dart';
import '../../domain/repositories/day_session_repository.dart';
import '../local/app_database.dart';

class DriftDaySessionRepository implements DaySessionRepository {
  DriftDaySessionRepository({
    required this._db,
    required this._clock,
    this._uuid = const Uuid(),
  });

  static const String _kNextDayFocusRuleIdKey = 'next_day_focus_rule_id';
  static const String _kBeforeSessionEnabledKey =
      'reminder_before_session_enabled';
  static const String _kSessionStartMinutesKey =
      'reminder_session_start_minutes';
  static const String _kAfterSessionEnabledKey =
      'reminder_after_session_enabled';
  static const String _kSessionEndMinutesKey = 'reminder_session_end_minutes';

  final AppDatabase _db;
  final Clock _clock;
  final Uuid _uuid;

  TradingDay _mapDayRow(DayRow row) {
    return TradingDay(
      id: row.id,
      dateKey: row.dateKey,
      focusRuleId: row.focusRuleId,
      focusRuleTextSnapshot: row.focusRuleTextSnapshot,
      focusRuleReasonSnapshot: row.focusRuleReasonSnapshot,
      status: TradingDayStatus.fromStorage(row.status),
      closedAt: row.closedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  TradingSession _mapSessionRow(SessionRow row) {
    return TradingSession(
      id: row.id,
      dayId: row.dayId,
      startedAt: row.startedAt,
      endedAt: row.endedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  DayRuleResult _mapRuleResultRow(DayRuleResultRow row) {
    return DayRuleResult(
      id: row.id,
      dayId: row.dayId,
      ruleId: row.ruleId,
      ruleTextSnapshot: row.ruleTextSnapshot,
      ruleReasonSnapshot: row.ruleReasonSnapshot,
      outcome: DayRuleOutcome.fromStorage(row.status),
      quote: row.quote,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  @override
  Future<TradingDay> ensureToday() async {
    final DateTime now = _clock.now();
    final String todayKey = formatLocalDateKey(now);

    return _db.transaction(() async {
      final DayRow? existing = await (_db.select(_db.daysTable)
            ..where(
              ($DaysTableTable tbl) =>
                  tbl.dateKey.equals(todayKey) & tbl.deletedAt.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();

      if (existing != null) {
        return _mapDayRow(existing);
      }

      // Check if an explicit tomorrow's focus rule was chosen at Daily Close.
      final AppSettingRow? nextFocusSetting = await (_db
              .select(_db.appSettingsTable)
            ..where(
              ($AppSettingsTableTable tbl) =>
                  tbl.key.equals(_kNextDayFocusRuleIdKey),
            )
            ..limit(1))
          .getSingleOrNull();

      String? candidateRuleId =
          (nextFocusSetting != null && nextFocusSetting.value.isNotEmpty)
              ? nextFocusSetting.value
              : null;

      if (candidateRuleId != null) {
        // Consume the one-time next-day setting so future days carry forward normally.
        await (_db.delete(_db.appSettingsTable)
              ..where(
                ($AppSettingsTableTable tbl) =>
                    tbl.key.equals(_kNextDayFocusRuleIdKey),
              ))
            .go();
      } else {
        // Otherwise look up the most recent prior day to carry forward its focus rule.
        final DayRow? priorDay = await (_db.select(_db.daysTable)
              ..where(
                ($DaysTableTable tbl) =>
                    tbl.dateKey.isSmallerThanValue(todayKey) &
                    tbl.deletedAt.isNull(),
              )
              ..orderBy(<OrderingTerm Function($DaysTableTable)>[
                ($DaysTableTable tbl) => OrderingTerm.desc(tbl.dateKey),
                ($DaysTableTable tbl) => OrderingTerm.desc(tbl.createdAt),
              ])
              ..limit(1))
            .getSingleOrNull();
        candidateRuleId = priorDay?.focusRuleId;
      }

      String? carriedFocusId;
      String? carriedTextSnapshot;
      String? carriedReasonSnapshot;

      if (candidateRuleId != null) {
        final RuleRow? activeFocusRule = await (_db.select(_db.rulesTable)
              ..where(
                ($RulesTableTable tbl) =>
                    tbl.id.equals(candidateRuleId!) &
                    tbl.status.equals(RuleStatus.active.name) &
                    tbl.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();

        if (activeFocusRule != null) {
          carriedFocusId = activeFocusRule.id;
          carriedTextSnapshot = activeFocusRule.ruleText;
          carriedReasonSnapshot = activeFocusRule.reason;
        }
      }

      final String newId = _uuid.v4();
      await _db.into(_db.daysTable).insert(
            DaysTableCompanion.insert(
              id: newId,
              dateKey: todayKey,
              focusRuleId: Value<String?>(carriedFocusId),
              focusRuleTextSnapshot: Value<String?>(carriedTextSnapshot),
              focusRuleReasonSnapshot: Value<String?>(carriedReasonSnapshot),
              status: TradingDayStatus.open.name,
              createdAt: now,
              updatedAt: now,
            ),
          );

      return TradingDay(
        id: newId,
        dateKey: todayKey,
        focusRuleId: carriedFocusId,
        focusRuleTextSnapshot: carriedTextSnapshot,
        focusRuleReasonSnapshot: carriedReasonSnapshot,
        status: TradingDayStatus.open,
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  @override
  Stream<TradingDay?> watchDayByDateKey(String dateKey) {
    final SimpleSelectStatement<$DaysTableTable, DayRow> query =
        _db.select(_db.daysTable)
          ..where(
            ($DaysTableTable tbl) =>
                tbl.dateKey.equals(dateKey) & tbl.deletedAt.isNull(),
          )
          ..limit(1);
    return query.watchSingleOrNull().map(
          (DayRow? row) => row == null ? null : _mapDayRow(row),
        );
  }

  @override
  Stream<TradingDay?> watchDayById(String dayId) {
    final SimpleSelectStatement<$DaysTableTable, DayRow> query =
        _db.select(_db.daysTable)
          ..where(
            ($DaysTableTable tbl) =>
                tbl.id.equals(dayId) & tbl.deletedAt.isNull(),
          )
          ..limit(1);
    return query.watchSingleOrNull().map(
          (DayRow? row) => row == null ? null : _mapDayRow(row),
        );
  }

  @override
  Future<TradingDay?> getDayById(String dayId) async {
    final DayRow? row = await (_db.select(_db.daysTable)
          ..where(
            ($DaysTableTable tbl) =>
                tbl.id.equals(dayId) & tbl.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _mapDayRow(row);
  }

  @override
  Stream<List<TradingDay>> watchAllDays() {
    final SimpleSelectStatement<$DaysTableTable, DayRow> query =
        _db.select(_db.daysTable)
          ..where(($DaysTableTable tbl) => tbl.deletedAt.isNull())
          ..orderBy(<OrderingTerm Function($DaysTableTable)>[
            ($DaysTableTable tbl) => OrderingTerm.desc(tbl.dateKey),
            ($DaysTableTable tbl) => OrderingTerm.desc(tbl.createdAt),
          ]);
    return query.watch().map(
          (List<DayRow> rows) => rows.map(_mapDayRow).toList(growable: false),
        );
  }

  @override
  Future<List<TradingDay>> getAllDays() async {
    final SimpleSelectStatement<$DaysTableTable, DayRow> query =
        _db.select(_db.daysTable)
          ..where(($DaysTableTable tbl) => tbl.deletedAt.isNull())
          ..orderBy(<OrderingTerm Function($DaysTableTable)>[
            ($DaysTableTable tbl) => OrderingTerm.desc(tbl.dateKey),
            ($DaysTableTable tbl) => OrderingTerm.desc(tbl.createdAt),
          ]);
    final List<DayRow> rows = await query.get();
    return rows.map(_mapDayRow).toList(growable: false);
  }

  @override
  Future<TradingDay> setFocusRule({
    required String dayId,
    required String? ruleId,
  }) async {
    final DateTime now = _clock.now();

    return _db.transaction(() async {
      String? targetRuleId;
      String? textSnapshot;
      String? reasonSnapshot;

      if (ruleId != null) {
        final RuleRow? rule = await (_db.select(_db.rulesTable)
              ..where(
                ($RulesTableTable tbl) =>
                    tbl.id.equals(ruleId) &
                    tbl.status.equals(RuleStatus.active.name) &
                    tbl.deletedAt.isNull(),
              )
              ..limit(1))
            .getSingleOrNull();
        if (rule != null) {
          targetRuleId = rule.id;
          textSnapshot = rule.ruleText;
          reasonSnapshot = rule.reason;
        }
      }

      await (_db.update(_db.daysTable)
            ..where(($DaysTableTable tbl) => tbl.id.equals(dayId)))
          .write(
        DaysTableCompanion(
          focusRuleId: Value<String?>(targetRuleId),
          focusRuleTextSnapshot: Value<String?>(textSnapshot),
          focusRuleReasonSnapshot: Value<String?>(reasonSnapshot),
          updatedAt: Value<DateTime>(now),
        ),
      );

      final TradingDay? updated = await getDayById(dayId);
      if (updated == null) {
        throw StateError('TradingDay $dayId not found after setFocusRule');
      }
      return updated;
    });
  }

  @override
  Future<TradingSession?> getActiveSession() async {
    final SessionRow? row = await (_db.select(_db.sessionsTable)
          ..where(
            ($SessionsTableTable tbl) =>
                tbl.endedAt.isNull() & tbl.deletedAt.isNull(),
          )
          ..orderBy(<OrderingTerm Function($SessionsTableTable)>[
            ($SessionsTableTable tbl) => OrderingTerm.desc(tbl.startedAt),
          ])
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _mapSessionRow(row);
  }

  @override
  Stream<TradingSession?> watchActiveSession() {
    final SimpleSelectStatement<$SessionsTableTable, SessionRow> query =
        _db.select(_db.sessionsTable)
          ..where(
            ($SessionsTableTable tbl) =>
                tbl.endedAt.isNull() & tbl.deletedAt.isNull(),
          )
          ..orderBy(<OrderingTerm Function($SessionsTableTable)>[
            ($SessionsTableTable tbl) => OrderingTerm.desc(tbl.startedAt),
          ])
          ..limit(1);
    return query.watchSingleOrNull().map(
          (SessionRow? row) => row == null ? null : _mapSessionRow(row),
        );
  }

  @override
  Future<TradingSession> startSession() async {
    final DateTime now = _clock.now();

    return _db.transaction(() async {
      final TradingSession? active = await getActiveSession();
      if (active != null) {
        return active;
      }

      final TradingDay today = await ensureToday();
      final String sessionId = _uuid.v4();

      await _db.into(_db.sessionsTable).insert(
            SessionsTableCompanion.insert(
              id: sessionId,
              dayId: today.id,
              startedAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      return TradingSession(
        id: sessionId,
        dayId: today.id,
        startedAt: now,
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  @override
  Future<TradingSession> endSession(String sessionId) async {
    final DateTime now = _clock.now();

    return _db.transaction(() async {
      await (_db.update(_db.sessionsTable)
            ..where(($SessionsTableTable tbl) => tbl.id.equals(sessionId)))
          .write(
        SessionsTableCompanion(
          endedAt: Value<DateTime?>(now),
          updatedAt: Value<DateTime>(now),
        ),
      );

      final SessionRow? row = await (_db.select(_db.sessionsTable)
            ..where(($SessionsTableTable tbl) => tbl.id.equals(sessionId))
            ..limit(1))
          .getSingleOrNull();
      if (row == null) {
        throw StateError('TradingSession $sessionId not found after endSession');
      }
      return _mapSessionRow(row);
    });
  }

  @override
  Future<bool> hasCompletedSessionForDay(String dayId) async {
    final SessionRow? row = await (_db.select(_db.sessionsTable)
          ..where(
            ($SessionsTableTable tbl) =>
                tbl.dayId.equals(dayId) &
                tbl.endedAt.isNotNull() &
                tbl.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  @override
  Stream<bool> watchHasCompletedSessionForDay(String dayId) {
    final SimpleSelectStatement<$SessionsTableTable, SessionRow> query =
        _db.select(_db.sessionsTable)
          ..where(
            ($SessionsTableTable tbl) =>
                tbl.dayId.equals(dayId) &
                tbl.endedAt.isNotNull() &
                tbl.deletedAt.isNull(),
          );
    return query.watch().map((List<SessionRow> rows) => rows.isNotEmpty);
  }

  @override
  Stream<List<DayRuleResult>> watchRuleResultsForDay(String dayId) {
    final SimpleSelectStatement<$DayRuleResultsTableTable, DayRuleResultRow>
        query = _db.select(_db.dayRuleResultsTable)
          ..where(
            ($DayRuleResultsTableTable tbl) =>
                tbl.dayId.equals(dayId) & tbl.deletedAt.isNull(),
          )
          ..orderBy(<OrderingTerm Function($DayRuleResultsTableTable)>[
            ($DayRuleResultsTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    return query.watch().map(
          (List<DayRuleResultRow> rows) =>
              rows.map(_mapRuleResultRow).toList(growable: false),
        );
  }

  @override
  Future<List<DayRuleResult>> getRuleResultsForDay(String dayId) async {
    final SimpleSelectStatement<$DayRuleResultsTableTable, DayRuleResultRow>
        query = _db.select(_db.dayRuleResultsTable)
          ..where(
            ($DayRuleResultsTableTable tbl) =>
                tbl.dayId.equals(dayId) & tbl.deletedAt.isNull(),
          )
          ..orderBy(<OrderingTerm Function($DayRuleResultsTableTable)>[
            ($DayRuleResultsTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    final List<DayRuleResultRow> rows = await query.get();
    return rows.map(_mapRuleResultRow).toList(growable: false);
  }

  @override
  Stream<List<DayRuleResult>> watchAllRuleResults() {
    final SimpleSelectStatement<$DayRuleResultsTableTable, DayRuleResultRow>
        query = _db.select(_db.dayRuleResultsTable)
          ..where(($DayRuleResultsTableTable tbl) => tbl.deletedAt.isNull())
          ..orderBy(<OrderingTerm Function($DayRuleResultsTableTable)>[
            ($DayRuleResultsTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    return query.watch().map(
          (List<DayRuleResultRow> rows) =>
              rows.map(_mapRuleResultRow).toList(growable: false),
        );
  }

  @override
  Future<TradingDay> closeDay({
    required String dayId,
    required List<ProposedDayRuleOutcome> ruleOutcomes,
    String? tomorrowFocusRuleId,
  }) async {
    final DateTime now = _clock.now();

    return _db.transaction(() async {
      // Soft-delete any previous day_rule_results for this day so amending is idempotent.
      await (_db.update(_db.dayRuleResultsTable)
            ..where(
              ($DayRuleResultsTableTable tbl) =>
                  tbl.dayId.equals(dayId) & tbl.deletedAt.isNull(),
            ))
          .write(
        DayRuleResultsTableCompanion(
          deletedAt: Value<DateTime?>(now),
          updatedAt: Value<DateTime>(now),
        ),
      );

      for (final ProposedDayRuleOutcome item in ruleOutcomes) {
        await _db.into(_db.dayRuleResultsTable).insert(
              DayRuleResultsTableCompanion.insert(
                id: _uuid.v4(),
                dayId: dayId,
                ruleId: item.ruleId,
                ruleTextSnapshot: item.ruleTextSnapshot,
                ruleReasonSnapshot: Value<String?>(item.ruleReasonSnapshot),
                status: item.outcome.name,
                quote: Value<String?>(item.supportingQuote),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      // Confirm any pending note rule mentions on this day that match the user's daily close decision.
      final List<NoteRow> dayNotes = await (_db.select(_db.notesTable)
            ..where(
              ($NotesTableTable tbl) =>
                  tbl.dayId.equals(dayId) & tbl.deletedAt.isNull(),
            ))
          .get();
      if (dayNotes.isNotEmpty) {
        final List<String> noteIds =
            dayNotes.map((NoteRow n) => n.id).toList(growable: false);
        for (final ProposedDayRuleOutcome item in ruleOutcomes) {
          if (item.outcome == DayRuleOutcome.broken) {
            await (_db.update(_db.noteRuleMentionsTable)
                  ..where(
                    ($NoteRuleMentionsTableTable tbl) =>
                        tbl.noteId.isIn(noteIds) &
                        tbl.ruleId.equals(item.ruleId) &
                        tbl.status.equals(RuleMentionStatus.broken.dbValue) &
                        tbl.confirmationStatus.equals(
                          ConfirmationStatus.pending.dbValue,
                        ) &
                        tbl.deletedAt.isNull(),
                  ))
                .write(
              NoteRuleMentionsTableCompanion(
                confirmationStatus:
                    Value<String>(ConfirmationStatus.confirmed.dbValue),
                updatedAt: Value<DateTime>(now),
              ),
            );
          } else if (item.outcome == DayRuleOutcome.kept) {
            await (_db.update(_db.noteRuleMentionsTable)
                  ..where(
                    ($NoteRuleMentionsTableTable tbl) =>
                        tbl.noteId.isIn(noteIds) &
                        tbl.ruleId.equals(item.ruleId) &
                        tbl.status.equals(RuleMentionStatus.kept.dbValue) &
                        tbl.confirmationStatus.equals(
                          ConfirmationStatus.pending.dbValue,
                        ) &
                        tbl.deletedAt.isNull(),
                  ))
                .write(
              NoteRuleMentionsTableCompanion(
                confirmationStatus:
                    Value<String>(ConfirmationStatus.confirmed.dbValue),
                updatedAt: Value<DateTime>(now),
              ),
            );
          }
        }
      }

      // Mark the day closed.
      await (_db.update(_db.daysTable)
            ..where(($DaysTableTable tbl) => tbl.id.equals(dayId)))
          .write(
        DaysTableCompanion(
          status: Value<String>(TradingDayStatus.closed.name),
          closedAt: Value<DateTime?>(now),
          updatedAt: Value<DateTime>(now),
        ),
      );

      // Persist tomorrow's focus rule choice.
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            AppSettingsTableCompanion.insert(
              key: _kNextDayFocusRuleIdKey,
              value: tomorrowFocusRuleId ?? '',
              updatedAt: now,
            ),
          );

      final TradingDay? closedDay = await getDayById(dayId);
      if (closedDay == null) {
        throw StateError('TradingDay $dayId not found after closeDay');
      }
      return closedDay;
    });
  }

  @override
  Future<TradingDay> reopenDay(String dayId) async {
    final DateTime now = _clock.now();
    await (_db.update(_db.daysTable)
          ..where(($DaysTableTable tbl) => tbl.id.equals(dayId)))
        .write(
      DaysTableCompanion(
        status: Value<String>(TradingDayStatus.open.name),
        closedAt: const Value<DateTime?>(null),
        updatedAt: Value<DateTime>(now),
      ),
    );
    final TradingDay? reopened = await getDayById(dayId);
    if (reopened == null) {
      throw StateError('TradingDay $dayId not found after reopenDay');
    }
    return reopened;
  }

  @override
  Future<String?> getNextDayFocusRuleId() async {
    final AppSettingRow? row = await (_db.select(_db.appSettingsTable)
          ..where(
            ($AppSettingsTableTable tbl) =>
                tbl.key.equals(_kNextDayFocusRuleIdKey),
          )
          ..limit(1))
        .getSingleOrNull();
    if (row == null || row.value.isEmpty) return null;
    return row.value;
  }

  ReminderSettings _parseReminderSettings(List<AppSettingRow> rows) {
    final Map<String, String> map = <String, String>{
      for (final AppSettingRow r in rows) r.key: r.value,
    };
    final bool beforeEnabled = map[_kBeforeSessionEnabledKey] == 'true';
    final int? startMinutes =
        int.tryParse(map[_kSessionStartMinutesKey] ?? '');
    final bool afterEnabled = map[_kAfterSessionEnabledKey] == 'true';
    final int? endMinutes = int.tryParse(map[_kSessionEndMinutesKey] ?? '');

    return ReminderSettings(
      beforeSessionEnabled: beforeEnabled && startMinutes != null,
      sessionStartMinutes: startMinutes,
      afterSessionEnabled: afterEnabled && endMinutes != null,
      sessionEndMinutes: endMinutes,
    );
  }

  @override
  Stream<ReminderSettings> watchReminderSettings() {
    final SimpleSelectStatement<$AppSettingsTableTable, AppSettingRow> query =
        _db.select(_db.appSettingsTable)
          ..where(
            ($AppSettingsTableTable tbl) => tbl.key.isIn(<String>[
              _kBeforeSessionEnabledKey,
              _kSessionStartMinutesKey,
              _kAfterSessionEnabledKey,
              _kSessionEndMinutesKey,
            ]),
          );
    return query.watch().map(_parseReminderSettings);
  }

  @override
  Future<ReminderSettings> getReminderSettings() async {
    final List<AppSettingRow> rows = await (_db.select(_db.appSettingsTable)
          ..where(
            ($AppSettingsTableTable tbl) => tbl.key.isIn(<String>[
              _kBeforeSessionEnabledKey,
              _kSessionStartMinutesKey,
              _kAfterSessionEnabledKey,
              _kSessionEndMinutesKey,
            ]),
          ))
        .get();
    return _parseReminderSettings(rows);
  }

  @override
  Future<void> saveReminderSettings(ReminderSettings settings) async {
    final DateTime now = _clock.now();
    await _db.transaction(() async {
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            AppSettingsTableCompanion.insert(
              key: _kBeforeSessionEnabledKey,
              value: settings.beforeSessionEnabled ? 'true' : 'false',
              updatedAt: now,
            ),
          );
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            AppSettingsTableCompanion.insert(
              key: _kSessionStartMinutesKey,
              value: settings.sessionStartMinutes?.toString() ?? '',
              updatedAt: now,
            ),
          );
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            AppSettingsTableCompanion.insert(
              key: _kAfterSessionEnabledKey,
              value: settings.afterSessionEnabled ? 'true' : 'false',
              updatedAt: now,
            ),
          );
      await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
            AppSettingsTableCompanion.insert(
              key: _kSessionEndMinutesKey,
              value: settings.sessionEndMinutes?.toString() ?? '',
              updatedAt: now,
            ),
          );
    });
  }
}
