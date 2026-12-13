import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/clock/clock.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/repositories/rules_repository.dart';
import '../local/app_database.dart';

class DriftRulesRepository implements RulesRepository {
  DriftRulesRepository({
    required this._db,
    required this._clock,
    this._uuid = const Uuid(),
  });

  static const String _kSevenRulesNoticeKey = 'seven_rules_notice_dismissed';

  final AppDatabase _db;
  final Clock _clock;
  final Uuid _uuid;

  TradingRule _mapRow(RuleRow row) {
    return TradingRule(
      id: row.id,
      text: row.ruleText,
      reason: row.reason,
      status: RuleStatus.fromStorage(row.status),
      sortOrder: row.sortOrder,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
    );
  }

  @override
  Stream<List<TradingRule>> watchAllRules() {
    final SimpleSelectStatement<$RulesTableTable, RuleRow> query =
        _db.select(_db.rulesTable)
          ..where(($RulesTableTable tbl) => tbl.deletedAt.isNull())
          ..orderBy(<OrderingTerm Function($RulesTableTable)>[
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.sortOrder),
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    return query.watch().map(
          (List<RuleRow> rows) => rows.map(_mapRow).toList(growable: false),
        );
  }

  @override
  Stream<List<TradingRule>> watchRulesByStatus(RuleStatus status) {
    final SimpleSelectStatement<$RulesTableTable, RuleRow> query =
        _db.select(_db.rulesTable)
          ..where(
            ($RulesTableTable tbl) =>
                tbl.deletedAt.isNull() & tbl.status.equals(status.name),
          )
          ..orderBy(<OrderingTerm Function($RulesTableTable)>[
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.sortOrder),
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    return query.watch().map(
          (List<RuleRow> rows) => rows.map(_mapRow).toList(growable: false),
        );
  }

  @override
  Future<List<TradingRule>> getAllRules() async {
    final SimpleSelectStatement<$RulesTableTable, RuleRow> query =
        _db.select(_db.rulesTable)
          ..where(($RulesTableTable tbl) => tbl.deletedAt.isNull())
          ..orderBy(<OrderingTerm Function($RulesTableTable)>[
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.sortOrder),
            ($RulesTableTable tbl) => OrderingTerm.asc(tbl.createdAt),
          ]);
    final List<RuleRow> rows = await query.get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Future<TradingRule?> getRuleById(String id) async {
    final SimpleSelectStatement<$RulesTableTable, RuleRow> query =
        _db.select(_db.rulesTable)
          ..where(
            ($RulesTableTable tbl) =>
                tbl.id.equals(id) & tbl.deletedAt.isNull(),
          );
    final RuleRow? row = await query.getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<TradingRule> createRule({
    required String text,
    String? reason,
  }) async {
    final String normalizedText = text.trim();
    final String? normalizedReason =
        (reason == null || reason.trim().isEmpty) ? null : reason.trim();
    final DateTime now = _clock.now();
    final String id = _uuid.v4();

    return _db.transaction(() async {
      final List<RuleRow> existing = await (_db.select(_db.rulesTable)
            ..where(($RulesTableTable tbl) => tbl.deletedAt.isNull()))
          .get();
      int nextSortOrder = 0;
      for (final RuleRow r in existing) {
        if (r.sortOrder >= nextSortOrder) {
          nextSortOrder = r.sortOrder + 1;
        }
      }

      final RulesTableCompanion companion = RulesTableCompanion.insert(
        id: id,
        ruleText: normalizedText,
        reason: Value<String?>(normalizedReason),
        status: RuleStatus.active.name,
        sortOrder: nextSortOrder,
        createdAt: now,
        updatedAt: now,
      );
      await _db.into(_db.rulesTable).insert(companion);

      return TradingRule(
        id: id,
        text: normalizedText,
        reason: normalizedReason,
        status: RuleStatus.active,
        sortOrder: nextSortOrder,
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  @override
  Future<TradingRule> updateRule({
    required String id,
    required String text,
    String? reason,
  }) async {
    final String normalizedText = text.trim();
    final String? normalizedReason =
        (reason == null || reason.trim().isEmpty) ? null : reason.trim();
    final DateTime now = _clock.now();
    final String todayKey = _clock.todayDateKey();

    return _db.transaction(() async {
      await (_db.update(_db.rulesTable)
            ..where(($RulesTableTable tbl) => tbl.id.equals(id)))
          .write(
        RulesTableCompanion(
          ruleText: Value<String>(normalizedText),
          reason: Value<String?>(normalizedReason),
          updatedAt: Value<DateTime>(now),
        ),
      );

      // Update focus snapshot ONLY on today's open day if this rule is today's focus.
      // Past days and closed days keep their original snapshot intact.
      await (_db.update(_db.daysTable)
            ..where(
              ($DaysTableTable tbl) =>
                  tbl.dateKey.equals(todayKey) &
                  tbl.status.equals(TradingDayStatus.open.name) &
                  tbl.focusRuleId.equals(id) &
                  tbl.deletedAt.isNull(),
            ))
          .write(
        DaysTableCompanion(
          focusRuleTextSnapshot: Value<String?>(normalizedText),
          focusRuleReasonSnapshot: Value<String?>(normalizedReason),
          updatedAt: Value<DateTime>(now),
        ),
      );

      final TradingRule? updated = await getRuleById(id);
      if (updated == null) {
        throw StateError('Rule $id not found after update');
      }
      return updated;
    });
  }

  @override
  Future<void> setRuleStatus({
    required String id,
    required RuleStatus status,
  }) async {
    final DateTime now = _clock.now();
    final String todayKey = _clock.todayDateKey();

    await _db.transaction(() async {
      await (_db.update(_db.rulesTable)
            ..where(($RulesTableTable tbl) => tbl.id.equals(id)))
          .write(
        RulesTableCompanion(
          status: Value<String>(status.name),
          updatedAt: Value<DateTime>(now),
        ),
      );

      // If a rule is paused or archived while it is today's focus on an open day,
      // clear today's focus so only active rules can be the active focus.
      if (status != RuleStatus.active) {
        await (_db.update(_db.daysTable)
              ..where(
                ($DaysTableTable tbl) =>
                    tbl.dateKey.equals(todayKey) &
                    tbl.status.equals(TradingDayStatus.open.name) &
                    tbl.focusRuleId.equals(id) &
                    tbl.deletedAt.isNull(),
              ))
            .write(
          DaysTableCompanion(
            focusRuleId: const Value<String?>(null),
            focusRuleTextSnapshot: const Value<String?>(null),
            focusRuleReasonSnapshot: const Value<String?>(null),
            updatedAt: Value<DateTime>(now),
          ),
        );
      }
    });
  }

  @override
  Future<void> reorderRules(List<String> orderedRuleIds) async {
    final DateTime now = _clock.now();
    await _db.transaction(() async {
      for (int i = 0; i < orderedRuleIds.length; i++) {
        final String ruleId = orderedRuleIds[i];
        await (_db.update(_db.rulesTable)
              ..where(($RulesTableTable tbl) => tbl.id.equals(ruleId)))
            .write(
          RulesTableCompanion(
            sortOrder: Value<int>(i),
            updatedAt: Value<DateTime>(now),
          ),
        );
      }
    });
  }

  @override
  Future<void> softDeleteRule(String id) async {
    final DateTime now = _clock.now();
    final String todayKey = _clock.todayDateKey();

    await _db.transaction(() async {
      await (_db.update(_db.rulesTable)
            ..where(($RulesTableTable tbl) => tbl.id.equals(id)))
          .write(
        RulesTableCompanion(
          deletedAt: Value<DateTime?>(now),
          updatedAt: Value<DateTime>(now),
        ),
      );

      await (_db.update(_db.daysTable)
            ..where(
              ($DaysTableTable tbl) =>
                  tbl.dateKey.equals(todayKey) &
                  tbl.status.equals(TradingDayStatus.open.name) &
                  tbl.focusRuleId.equals(id) &
                  tbl.deletedAt.isNull(),
            ))
          .write(
        DaysTableCompanion(
          focusRuleId: const Value<String?>(null),
          focusRuleTextSnapshot: const Value<String?>(null),
          focusRuleReasonSnapshot: const Value<String?>(null),
          updatedAt: Value<DateTime>(now),
        ),
      );
    });
  }

  @override
  Stream<bool> watchSevenRulesNoticeDismissed() {
    final SimpleSelectStatement<$AppSettingsTableTable, AppSettingRow> query =
        _db.select(_db.appSettingsTable)
          ..where(
            ($AppSettingsTableTable tbl) =>
                tbl.key.equals(_kSevenRulesNoticeKey),
          );
    return query.watchSingleOrNull().map(
          (AppSettingRow? row) => row?.value == 'true',
        );
  }

  @override
  Future<void> dismissSevenRulesNotice() async {
    final DateTime now = _clock.now();
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kSevenRulesNoticeKey,
            value: 'true',
            updatedAt: now,
          ),
        );
  }
}
