import '../models/reminder_settings.dart';
import '../models/trading_day.dart';
import '../models/trading_session.dart';

/// Pure-Dart repository interface for managing trading days, focus rule
/// carry-forward, daily close outcomes, reminder settings, and live sessions.
abstract interface class DaySessionRepository {
  /// Ensures a [TradingDay] record exists for today's local calendar date
  /// (`YYYY-MM-DD` derived from the injected clock).
  ///
  /// When creating a new day, carries forward the explicitly chosen
  /// tomorrow's focus rule (if set during Daily Close) or the most recent
  /// prior day's `focusRuleId` **only if** that rule is currently `RuleStatus.active`.
  Future<TradingDay> ensureToday();

  /// Streams a [TradingDay] by its local calendar [dateKey] (`YYYY-MM-DD`).
  Stream<TradingDay?> watchDayByDateKey(String dateKey);

  /// Streams a [TradingDay] by its [dayId].
  Stream<TradingDay?> watchDayById(String dayId);

  /// Returns a [TradingDay] by its [dayId], or `null` if not found.
  Future<TradingDay?> getDayById(String dayId);

  /// Streams all non-deleted [TradingDay]s in reverse chronological order (`dateKey DESC`).
  Stream<List<TradingDay>> watchAllDays();

  /// Returns all non-deleted [TradingDay]s in reverse chronological order (`dateKey DESC`).
  Future<List<TradingDay>> getAllDays();

  /// Sets or clears the focus rule for [dayId], snapshotting the rule's current
  /// text and reason onto the day record.
  Future<TradingDay> setFocusRule({
    required String dayId,
    required String? ruleId,
  });

  /// Returns the currently unfinished [TradingSession] (`endedAt == null`),
  /// if any exists, regardless of whether it started before midnight.
  Future<TradingSession?> getActiveSession();

  /// Streams the currently unfinished [TradingSession] (`endedAt == null`),
  /// if any exists.
  Stream<TradingSession?> watchActiveSession();

  /// Starts a new [TradingSession] attached to today's [TradingDay] (or returns
  /// the existing unfinished session if one is already running).
  Future<TradingSession> startSession();

  /// Ends the specified [sessionId] by recording `endedAt` from the clock.
  Future<TradingSession> endSession(String sessionId);

  /// Returns `true` if [dayId] has at least one finished session (`endedAt != null`).
  Future<bool> hasCompletedSessionForDay(String dayId);

  /// Streams whether [dayId] has at least one finished session (`endedAt != null`).
  Stream<bool> watchHasCompletedSessionForDay(String dayId);

  /// Streams the saved [DayRuleResult] snapshots for [dayId].
  Stream<List<DayRuleResult>> watchRuleResultsForDay(String dayId);

  /// Returns the saved [DayRuleResult] snapshots for [dayId].
  Future<List<DayRuleResult>> getRuleResultsForDay(String dayId);

  /// Streams all non-deleted [DayRuleResult] rows across all days.
  Stream<List<DayRuleResult>> watchAllRuleResults();

  /// Closes [dayId] with the user-confirmed [ruleOutcomes] (each snapshotting
  /// the rule's wording at close time so future edits never rewrite past days)
  /// and records [tomorrowFocusRuleId] for the next trading day (§5.5).
  Future<TradingDay> closeDay({
    required String dayId,
    required List<ProposedDayRuleOutcome> ruleOutcomes,
    String? tomorrowFocusRuleId,
  });

  /// Reopens a closed day so it can be amended (§5.5).
  Future<TradingDay> reopenDay(String dayId);

  /// Returns the currently configured tomorrow's focus rule ID (if chosen at close).
  Future<String?> getNextDayFocusRuleId();

  /// Streams the user's optional session reminder settings (§5.7).
  Stream<ReminderSettings> watchReminderSettings();

  /// Returns the user's optional session reminder settings (§5.7).
  Future<ReminderSettings> getReminderSettings();

  /// Saves the user's optional session reminder settings (§5.7).
  Future<void> saveReminderSettings(ReminderSettings settings);
}
