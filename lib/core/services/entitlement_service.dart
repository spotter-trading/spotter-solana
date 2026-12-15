/// Free Core + Spotter Pro entitlement abstraction, product IDs, and local
/// persistence for the 5-note AI taste counter.
library;

import '../../data/local/app_database.dart';
import '../../domain/clock/clock.dart';

/// Number of free AI-analyzed notes included with Free Core (no credit card).
const int kFreeAiNotesLimit = 5;

/// Store / RevenueCat entitlement & product identifiers.
const String kSpotterProEntitlementId = 'pro';
const String kSpotterProMonthlyProductId = 'spotter_pro_monthly';
const String kSpotterProAnnualProductId = 'spotter_pro_annual';
const String kSpotterProFoundingProductId = 'spotter_pro_founding';

enum SpotterPlan {
  free('free', 'Free Core'),
  proMonthly('pro_monthly', 'Spotter Pro (Monthly)'),
  proAnnual('pro_annual', 'Spotter Pro (Annual)'),
  founding('founding', 'Founding Trader');

  const SpotterPlan(this.dbValue, this.label);
  final String dbValue;
  final String label;

  bool get isPro => this != SpotterPlan.free;

  static SpotterPlan fromDb(String? value) {
    for (final plan in SpotterPlan.values) {
      if (plan.dbValue == value) return plan;
    }
    return SpotterPlan.free;
  }
}

final class EntitlementState {
  const EntitlementState({
    this.plan = SpotterPlan.free,
    this.freeAiNotesUsed = 0,
  });

  final SpotterPlan plan;
  final int freeAiNotesUsed;

  bool get isPro => plan.isPro;

  int get freeAiNotesRemaining =>
      (kFreeAiNotesLimit - freeAiNotesUsed).clamp(0, kFreeAiNotesLimit);

  /// Whether the user can run Gemini voice/text interpretation right now.
  bool get canUseAi => isPro || freeAiNotesRemaining > 0;
}

abstract interface class EntitlementService {
  Stream<EntitlementState> watchEntitlement();
  Future<EntitlementState> getEntitlement();
  Future<void> recordFreeAiNoteUsed();

  /// Triggers a purchase flow for [plan]. Returns `true` if Pro is now active.
  Future<bool> purchasePlan(SpotterPlan plan);

  /// Restores prior purchases (required by Apple App Review).
  Future<bool> restorePurchases();
}

/// Local SQLite-backed implementation used until RevenueCat store billing
/// keys are connected, and as the local cache for `free_ai_notes_used`.
final class LocalEntitlementService implements EntitlementService {
  LocalEntitlementService({
    required AppDatabase db,
    required Clock clock,
  }) : this._(db: db, clock: clock);

  LocalEntitlementService._({
    required this._db,
    required this._clock,
  });

  static const String _kPlanKey = 'entitlement_plan';
  static const String _kFreeAiNotesUsedKey = 'free_ai_notes_used';

  final AppDatabase _db;
  final Clock _clock;

  @override
  Stream<EntitlementState> watchEntitlement() {
    final query = _db.select(_db.appSettingsTable)
      ..where(
        (t) => t.key.isIn(const <String>[_kPlanKey, _kFreeAiNotesUsedKey]),
      );
    return query.watch().map(_mapRows);
  }

  @override
  Future<EntitlementState> getEntitlement() async {
    final rows = await (_db.select(_db.appSettingsTable)
          ..where(
            (t) => t.key.isIn(const <String>[_kPlanKey, _kFreeAiNotesUsedKey]),
          ))
        .get();
    return _mapRows(rows);
  }

  EntitlementState _mapRows(List<AppSettingRow> rows) {
    SpotterPlan plan = SpotterPlan.free;
    int used = 0;
    for (final row in rows) {
      if (row.key == _kPlanKey) {
        plan = SpotterPlan.fromDb(row.value);
      } else if (row.key == _kFreeAiNotesUsedKey) {
        used = int.tryParse(row.value) ?? 0;
      }
    }
    return EntitlementState(plan: plan, freeAiNotesUsed: used);
  }

  @override
  Future<void> recordFreeAiNoteUsed() async {
    final current = await getEntitlement();
    if (current.isPro) return;
    final nextUsed = (current.freeAiNotesUsed + 1).clamp(0, kFreeAiNotesLimit);
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kFreeAiNotesUsedKey,
            value: '$nextUsed',
            updatedAt: _clock.now(),
          ),
        );
  }

  @override
  Future<bool> purchasePlan(SpotterPlan plan) async {
    if (!plan.isPro) return false;
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kPlanKey,
            value: plan.dbValue,
            updatedAt: _clock.now(),
          ),
        );
    return true;
  }

  @override
  Future<bool> restorePurchases() async {
    final current = await getEntitlement();
    return current.isPro;
  }
}
