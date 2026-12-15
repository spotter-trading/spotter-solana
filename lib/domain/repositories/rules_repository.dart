import '../models/rule.dart';

/// Pure-Dart repository interface for managing trading rules.
abstract interface class RulesRepository {
  /// Streams all non-deleted rules, ordered by [TradingRule.sortOrder] ascending.
  Stream<List<TradingRule>> watchAllRules();

  /// Streams rules filtered by [status], ordered by [TradingRule.sortOrder] ascending.
  Stream<List<TradingRule>> watchRulesByStatus(RuleStatus status);

  /// Returns all non-deleted rules ordered by [TradingRule.sortOrder] ascending.
  Future<List<TradingRule>> getAllRules();

  /// Returns a single non-deleted rule by [id], or `null` if not found.
  Future<TradingRule?> getRuleById(String id);

  /// Creates a new active rule at the end of the sort order.
  Future<TradingRule> createRule({
    required String text,
    String? reason,
  });

  /// Updates an existing rule's wording and optional reason.
  /// If this rule is currently the focus rule on today's open day, the open
  /// day's focus snapshot is also refreshed while leaving past days untouched.
  Future<TradingRule> updateRule({
    required String id,
    required String text,
    String? reason,
  });

  /// Updates a rule's lifecycle status ([RuleStatus.active], [RuleStatus.paused],
  /// or [RuleStatus.archived]). If the rule was today's focus rule on an open
  /// day and is paused or archived, today's focus rule is cleared.
  Future<void> setRuleStatus({
    required String id,
    required RuleStatus status,
  });

  /// Reorders the given rule IDs according to their index in [orderedRuleIds].
  Future<void> reorderRules(List<String> orderedRuleIds);

  /// Soft-deletes a rule by setting its `deleted_at` timestamp.
  Future<void> softDeleteRule(String id);

  /// Whether the one-time gentle notice about having more than 7 active rules
  /// has been acknowledged/dismissed by the user (§5.1).
  Stream<bool> watchSevenRulesNoticeDismissed();

  /// Marks the one-time `> 7 active rules` gentle notice as dismissed.
  Future<void> dismissSevenRulesNotice();
}
