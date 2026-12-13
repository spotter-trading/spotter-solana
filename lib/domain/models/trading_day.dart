import 'journal_note.dart';
import 'rule.dart';

/// Lifecycle status of a trading day.
enum TradingDayStatus {
  open,
  closed;

  static TradingDayStatus fromStorage(String value) {
    return TradingDayStatus.values.firstWhere(
      (TradingDayStatus status) => status.name == value,
      orElse: () => TradingDayStatus.open,
    );
  }
}

/// Confirmed daily outcome for a single rule when a day is closed.
enum DayRuleOutcome {
  kept('Kept'),
  broken('Broken'),
  didNotComeUp("Didn't come up");

  const DayRuleOutcome(this.label);

  final String label;

  static DayRuleOutcome fromStorage(String value) {
    return DayRuleOutcome.values.firstWhere(
      (DayRuleOutcome outcome) => outcome.name == value,
      orElse: () => DayRuleOutcome.didNotComeUp,
    );
  }
}

/// Represents a local calendar trading day (`YYYY-MM-DD`).
/// Stores a snapshot of the focus rule's wording so editing a rule on a
/// future day never rewrites historical days.
class TradingDay {
  const TradingDay({
    required this.id,
    required this.dateKey,
    this.focusRuleId,
    this.focusRuleTextSnapshot,
    this.focusRuleReasonSnapshot,
    required this.status,
    this.closedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String dateKey;
  final String? focusRuleId;
  final String? focusRuleTextSnapshot;
  final String? focusRuleReasonSnapshot;
  final TradingDayStatus status;
  final DateTime? closedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isOpen => status == TradingDayStatus.open && deletedAt == null;
  bool get isClosed => status == TradingDayStatus.closed && deletedAt == null;

  TradingDay copyWith({
    String? id,
    String? dateKey,
    String? focusRuleId,
    bool clearFocusRule = false,
    String? focusRuleTextSnapshot,
    String? focusRuleReasonSnapshot,
    bool clearFocusRuleReasonSnapshot = false,
    TradingDayStatus? status,
    DateTime? closedAt,
    bool clearClosedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return TradingDay(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      focusRuleId: clearFocusRule ? null : (focusRuleId ?? this.focusRuleId),
      focusRuleTextSnapshot: clearFocusRule
          ? null
          : (focusRuleTextSnapshot ?? this.focusRuleTextSnapshot),
      focusRuleReasonSnapshot: (clearFocusRule || clearFocusRuleReasonSnapshot)
          ? null
          : (focusRuleReasonSnapshot ?? this.focusRuleReasonSnapshot),
      status: status ?? this.status,
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }
}

/// Snapshot of a single rule's status for a closed day (§5.5).
/// Captures [ruleTextSnapshot] and [ruleReasonSnapshot] so editing a rule's
/// wording later does not rewrite past days' records.
class DayRuleResult {
  const DayRuleResult({
    required this.id,
    required this.dayId,
    required this.ruleId,
    required this.ruleTextSnapshot,
    this.ruleReasonSnapshot,
    required this.outcome,
    this.quote,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String dayId;
  final String ruleId;
  final String ruleTextSnapshot;
  final String? ruleReasonSnapshot;
  final DayRuleOutcome outcome;
  final String? quote;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

/// Draft / proposed rule status shown on the Daily Close screen (§5.5).
class ProposedDayRuleOutcome {
  const ProposedDayRuleOutcome({
    required this.ruleId,
    required this.ruleTextSnapshot,
    this.ruleReasonSnapshot,
    required this.outcome,
    this.supportingQuote,
    this.isFromSavedResult = false,
  });

  final String ruleId;
  final String ruleTextSnapshot;
  final String? ruleReasonSnapshot;
  final DayRuleOutcome outcome;
  final String? supportingQuote;
  final bool isFromSavedResult;

  ProposedDayRuleOutcome copyWith({
    DayRuleOutcome? outcome,
    String? supportingQuote,
    bool clearQuote = false,
  }) {
    return ProposedDayRuleOutcome(
      ruleId: ruleId,
      ruleTextSnapshot: ruleTextSnapshot,
      ruleReasonSnapshot: ruleReasonSnapshot,
      outcome: outcome ?? this.outcome,
      supportingQuote:
          clearQuote ? null : (supportingQuote ?? this.supportingQuote),
      isFromSavedResult: isFromSavedResult,
    );
  }
}

/// Pure-Dart logic to propose each rule's status for Daily Close (§4, §5.5).
///
/// - When reopening/amending a day that already has saved [existingResults],
///   preserves the saved snapshots and outcomes so past days are not rewritten
///   when a rule's wording is edited later.
/// - Otherwise derives a proposed status (`kept`, `broken`, or `didNotComeUp`)
///   and supporting quote from the day's non-dismissed note mentions.
List<ProposedDayRuleOutcome> buildProposedDayRuleOutcomes({
  required List<TradingRule> activeRules,
  required List<DayRuleResult> existingResults,
  required List<JournalNote> dayNotes,
}) {
  if (existingResults.isNotEmpty) {
    return existingResults
        .map(
          (DayRuleResult r) => ProposedDayRuleOutcome(
            ruleId: r.ruleId,
            ruleTextSnapshot: r.ruleTextSnapshot,
            ruleReasonSnapshot: r.ruleReasonSnapshot,
            outcome: r.outcome,
            supportingQuote: r.quote,
            isFromSavedResult: true,
          ),
        )
        .toList(growable: false);
  }

  // Collect all non-dismissed mentions across today's notes, newest first.
  final List<NoteRuleMention> activeMentions = <NoteRuleMention>[];
  for (final JournalNote note in dayNotes) {
    if (note.deletedAt != null) continue;
    for (final NoteRuleMention mention in note.ruleMentions) {
      if (mention.confirmationStatus != ConfirmationStatus.dismissed) {
        activeMentions.add(mention);
      }
    }
  }

  return activeRules.map((TradingRule rule) {
    final List<NoteRuleMention> ruleMentions = activeMentions
        .where((NoteRuleMention m) => m.ruleId == rule.id)
        .toList(growable: false);

    if (ruleMentions.isEmpty) {
      return ProposedDayRuleOutcome(
        ruleId: rule.id,
        ruleTextSnapshot: rule.text,
        ruleReasonSnapshot: rule.reason,
        outcome: DayRuleOutcome.didNotComeUp,
      );
    }

    // Priority: confirmed broken > pending broken > confirmed kept > pending kept > atRisk
    final NoteRuleMention? confirmedBroken = ruleMentions
        .where(
          (NoteRuleMention m) =>
              m.status == RuleMentionStatus.broken &&
              m.confirmationStatus == ConfirmationStatus.confirmed,
        )
        .firstOrNull;
    if (confirmedBroken != null) {
      return ProposedDayRuleOutcome(
        ruleId: rule.id,
        ruleTextSnapshot: rule.text,
        ruleReasonSnapshot: rule.reason,
        outcome: DayRuleOutcome.broken,
        supportingQuote: confirmedBroken.supportingQuote,
      );
    }

    final NoteRuleMention? pendingBroken = ruleMentions
        .where((NoteRuleMention m) => m.status == RuleMentionStatus.broken)
        .firstOrNull;
    if (pendingBroken != null) {
      return ProposedDayRuleOutcome(
        ruleId: rule.id,
        ruleTextSnapshot: rule.text,
        ruleReasonSnapshot: rule.reason,
        outcome: DayRuleOutcome.broken,
        supportingQuote: pendingBroken.supportingQuote,
      );
    }

    final NoteRuleMention? keptMention = ruleMentions
        .where((NoteRuleMention m) => m.status == RuleMentionStatus.kept)
        .firstOrNull;
    if (keptMention != null) {
      return ProposedDayRuleOutcome(
        ruleId: rule.id,
        ruleTextSnapshot: rule.text,
        ruleReasonSnapshot: rule.reason,
        outcome: DayRuleOutcome.kept,
        supportingQuote: keptMention.supportingQuote,
      );
    }

    final NoteRuleMention firstMention = ruleMentions.first;
    return ProposedDayRuleOutcome(
      ruleId: rule.id,
      ruleTextSnapshot: rule.text,
      ruleReasonSnapshot: rule.reason,
      outcome: DayRuleOutcome.kept,
      supportingQuote: firstMention.supportingQuote,
    );
  }).toList(growable: false);
}

/// Composite summary of a trading day with its confirmed rule results and notes.
///
/// Per §5.5: "A day is 'clean' when it is closed with no rule marked broken.
/// A day never closed is neither clean nor broken; it simply has no result."
class DaySummary {
  const DaySummary({
    required this.day,
    required this.results,
    required this.notes,
  });

  final TradingDay day;
  final List<DayRuleResult> results;
  final List<JournalNote> notes;

  bool get isClosed => day.isClosed;

  /// True only when the day is closed and zero rules are marked broken (§5.5).
  bool get isClean =>
      day.isClosed &&
      results.every((DayRuleResult r) => r.outcome != DayRuleOutcome.broken);

  /// True only when the day is closed and at least one rule is marked broken.
  bool get hasBrokenRule =>
      day.isClosed &&
      results.any((DayRuleResult r) => r.outcome == DayRuleOutcome.broken);

  int get keptCount =>
      results.where((DayRuleResult r) => r.outcome == DayRuleOutcome.kept).length;

  int get brokenCount => results
      .where((DayRuleResult r) => r.outcome == DayRuleOutcome.broken)
      .length;

  int get didNotComeUpCount => results
      .where((DayRuleResult r) => r.outcome == DayRuleOutcome.didNotComeUp)
      .length;

  List<NoteSignDetection> get confirmedSigns {
    final List<NoteSignDetection> signs = <NoteSignDetection>[];
    for (final JournalNote note in notes) {
      if (note.deletedAt != null) continue;
      for (final NoteSignDetection sign in note.signs) {
        if (sign.confirmationStatus == ConfirmationStatus.confirmed) {
          signs.add(sign);
        }
      }
    }
    return signs;
  }
}
