/// Lifecycle status of a user's trading rule.
enum RuleStatus {
  active,
  paused,
  archived;

  static RuleStatus fromStorage(String value) {
    return RuleStatus.values.firstWhere(
      (RuleStatus status) => status.name == value,
      orElse: () => RuleStatus.active,
    );
  }
}

/// A trading rule written in the trader's own words, with an optional
/// one-line reason. Pure Dart model with no Flutter dependencies.
class TradingRule {
  const TradingRule({
    required this.id,
    required this.text,
    this.reason,
    required this.status,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String text;
  final String? reason;
  final RuleStatus status;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isActive => status == RuleStatus.active && deletedAt == null;
  bool get isPaused => status == RuleStatus.paused && deletedAt == null;
  bool get isArchived => status == RuleStatus.archived && deletedAt == null;

  TradingRule copyWith({
    String? id,
    String? text,
    String? reason,
    bool clearReason = false,
    RuleStatus? status,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return TradingRule(
      id: id ?? this.id,
      text: text ?? this.text,
      reason: clearReason ? null : (reason ?? this.reason),
      status: status ?? this.status,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TradingRule &&
        other.id == id &&
        other.text == text &&
        other.reason == reason &&
        other.status == status &&
        other.sortOrder == sortOrder &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        text,
        reason,
        status,
        sortOrder,
        createdAt,
        updatedAt,
        deletedAt,
      );
}

/// Curated inspiration rules offered on first run so the user can tap to
/// adopt and edit them into their own words (§5.1).
class StarterRuleInspiration {
  const StarterRuleInspiration({
    required this.text,
    required this.reason,
  });

  final String text;
  final String reason;
}

const List<StarterRuleInspiration> kStarterRuleInspirations =
    <StarterRuleInspiration>[
  StarterRuleInspiration(
    text: 'Stop after two losses in the first hour.',
    reason:
        'Because my worst days all start with a third revenge trade in choppy tape.',
  ),
  StarterRuleInspiration(
    text: 'Never move an initial stop further from entry.',
    reason: 'If my level breaks, my thesis is wrong.',
  ),
  StarterRuleInspiration(
    text: 'Cut size in half on thin-liquidity SPL tokens (< \$100K pool).',
    reason: 'Thin pools punish oversized entries with slippage and sudden wicks.',
  ),
  StarterRuleInspiration(
    text: 'Wait for a 5-minute candle close before chasing a breakout.',
    reason: 'Green-candle wicks trap me when I enter on impulse.',
  ),
  StarterRuleInspiration(
    text: 'Stop trading for the day after 4 trades, win or lose.',
    reason: 'Decision quality drops sharply after my fourth setup.',
  ),
];
