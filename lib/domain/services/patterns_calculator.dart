import '../clock/clock.dart';
import '../models/journal_note.dart';
import '../models/rule.dart';
import '../models/trading_day.dart';

/// Statistics for clean-day streaks computed strictly from closed days (§5.5, §5.6).
class CleanDayRunStats {
  const CleanDayRunStats({
    required this.currentRun,
    required this.longestRun,
    required this.totalClosedDays,
    required this.totalCleanDays,
    required this.currentRunDays,
    required this.longestRunDays,
    required this.allClosedDays,
  });

  final int currentRun;
  final int longestRun;
  final int totalClosedDays;
  final int totalCleanDays;

  /// Closed days making up the current clean-day run (newest first).
  final List<DaySummary> currentRunDays;

  /// Closed days making up the longest clean-day run (newest first).
  final List<DaySummary> longestRunDays;

  /// All closed days (newest first).
  final List<DaySummary> allClosedDays;

  /// Honest plain-English summary of total clean days vs closed days (§3.6).
  String get cleanDaysRatioLabel {
    if (totalClosedDays == 0) {
      return 'No closed days yet';
    }
    final String dayWord = totalClosedDays == 1 ? 'day' : 'days';
    return 'Clean $totalCleanDays of $totalClosedDays closed $dayWord';
  }
}

/// A single closed day where a rule came up (`kept` or `broken`), paired with
/// that day's notes for one-tap drill-down (§5.6).
class RuleDayOccurrence {
  const RuleDayOccurrence({
    required this.day,
    required this.result,
    required this.notes,
  });

  final TradingDay day;
  final DayRuleResult result;
  final List<JournalNote> notes;
}

/// Per-rule adherence counts across closed days (§3.6, §5.6).
/// Never exposes percentages—only honest raw counts.
class RulePatternStats {
  const RulePatternStats({
    required this.ruleId,
    required this.ruleText,
    this.ruleReason,
    required this.daysKept,
    required this.daysBroken,
    required this.daysDidNotComeUp,
    required this.occurrences,
  });

  final String ruleId;
  final String ruleText;
  final String? ruleReason;
  final int daysKept;
  final int daysBroken;
  final int daysDidNotComeUp;

  /// Every closed day where this rule came up (`kept` or `broken`), newest first.
  final List<RuleDayOccurrence> occurrences;

  /// Total closed days where this rule came up (`kept` + `broken`).
  int get daysCameUp => daysKept + daysBroken;

  /// Honest count label ("Kept 3 of 4 days", never percentages, §3.6).
  String get keptVsCameUpLabel {
    if (daysCameUp == 0) {
      return 'Did not come up in closed days yet';
    }
    final String dayWord = daysCameUp == 1 ? 'day' : 'days';
    return 'Kept $daysKept of $daysCameUp $dayWord';
  }

  /// Plain count of broken days if any (`"Broken 2 days"`).
  String? get brokenCountLabel {
    if (daysBroken == 0) return null;
    return 'Broken $daysBroken ${daysBroken == 1 ? 'day' : 'days'}';
  }
}

/// A confirmed early-warning sign paired with its note and day dateKey so
/// tapping a sign in Patterns shows the exact notes behind it (§5.6).
class ConfirmedSignNoteEntry {
  const ConfirmedSignNoteEntry({
    required this.dayId,
    required this.dateKey,
    required this.note,
    required this.detection,
  });

  final String dayId;
  final String dateKey;
  final JournalNote note;
  final NoteSignDetection detection;
}

/// Confirmed counts for a single [EarlyWarningSign] (§3.4, §5.6).
class SignPatternStats {
  const SignPatternStats({
    required this.sign,
    required this.recentConfirmedCount,
    required this.totalConfirmedCount,
    required this.entries,
  });

  final EarlyWarningSign sign;

  /// Confirmed detections within the recent window (last 14 local calendar days).
  final int recentConfirmedCount;

  /// Confirmed detections across all recorded notes.
  final int totalConfirmedCount;

  /// All confirmed occurrences ordered newest first.
  final List<ConfirmedSignNoteEntry> entries;

  String get recentCountLabel {
    final String timesWord = recentConfirmedCount == 1 ? 'time' : 'times';
    return '$recentConfirmedCount $timesWord in last 14 days';
  }
}

/// Complete Patterns report computed in pure Dart from confirmed data (§5.6).
class PatternsReport {
  const PatternsReport({
    required this.cleanRun,
    required this.ruleStats,
    required this.signStats,
  });

  final CleanDayRunStats cleanRun;
  final List<RulePatternStats> ruleStats;
  final List<SignPatternStats> signStats;
}

/// Pure-Dart calculator for all streaks, rule adherence counts, and confirmed
/// sign frequencies (§3.4, §3.5, §3.6, §5.6).
final class PatternsCalculator {
  const PatternsCalculator._();

  static const int kRecentSignWindowDays = 14;

  static PatternsReport compute({
    required List<DaySummary> allDays,
    required List<TradingRule> allRules,
    required DateTime referenceNow,
  }) {
    final CleanDayRunStats cleanRun = _computeCleanDayRun(allDays);
    final List<RulePatternStats> ruleStats = _computeRuleStats(
      allDays: allDays,
      allRules: allRules,
    );
    final List<SignPatternStats> signStats = _computeSignStats(
      allDays: allDays,
      referenceNow: referenceNow,
    );

    return PatternsReport(
      cleanRun: cleanRun,
      ruleStats: ruleStats,
      signStats: signStats,
    );
  }

  /// Builds a calm, single-line deterministic pre-session briefing from
  /// confirmed history (returns `null` when there is not enough data yet).
  static String? buildPreSessionBriefing({
    required PatternsReport report,
    String? focusRuleId,
  }) {
    final List<String> parts = <String>[];

    if (focusRuleId != null) {
      for (final RulePatternStats stat in report.ruleStats) {
        if (stat.ruleId == focusRuleId && stat.daysCameUp > 0) {
          final String dayWord = stat.daysCameUp == 1 ? 'day' : 'days';
          parts.add(
            'Focus rule kept ${stat.daysKept} of ${stat.daysCameUp} $dayWord',
          );
          break;
        }
      }
    }

    if (parts.isEmpty && report.cleanRun.currentRun > 0) {
      final int run = report.cleanRun.currentRun;
      parts.add('Current clean run: $run ${run == 1 ? 'day' : 'days'}');
    }

    final SignPatternStats? topRecentSign = report.signStats
        .where((SignPatternStats s) => s.recentConfirmedCount > 0)
        .firstOrNull;
    if (topRecentSign != null) {
      parts.add(
        'Watch for: ${topRecentSign.sign.label} (${topRecentSign.recentConfirmedCount}\u00D7 in 14d)',
      );
    }

    if (parts.isEmpty) return null;
    return parts.join(' \u00B7 ');
  }

  static CleanDayRunStats _computeCleanDayRun(List<DaySummary> allDays) {
    // Only closed, non-deleted days have a result (§5.5: "A day never closed
    // is neither clean nor broken; it simply has no result.")
    final List<DaySummary> closedChronological = allDays
        .where((DaySummary d) => d.day.isClosed)
        .toList(growable: false)
      ..sort(
        (DaySummary a, DaySummary b) => a.day.dateKey.compareTo(b.day.dateKey),
      );

    final List<DaySummary> closedReverse =
        closedChronological.reversed.toList(growable: false);

    // Current run: consecutive clean closed days starting from most recent closed day.
    final List<DaySummary> currentRunDays = <DaySummary>[];
    for (final DaySummary d in closedReverse) {
      if (d.isClean) {
        currentRunDays.add(d);
      } else {
        break;
      }
    }

    // Longest run: max consecutive clean closed days across chronological history.
    List<DaySummary> longestRunChrono = <DaySummary>[];
    List<DaySummary> running = <DaySummary>[];
    int totalClean = 0;

    for (final DaySummary d in closedChronological) {
      if (d.isClean) {
        totalClean++;
        running.add(d);
        if (running.length >= longestRunChrono.length) {
          longestRunChrono = List<DaySummary>.of(running);
        }
      } else {
        running = <DaySummary>[];
      }
    }

    return CleanDayRunStats(
      currentRun: currentRunDays.length,
      longestRun: longestRunChrono.length,
      totalClosedDays: closedChronological.length,
      totalCleanDays: totalClean,
      currentRunDays: currentRunDays,
      longestRunDays: longestRunChrono.reversed.toList(growable: false),
      allClosedDays: closedReverse,
    );
  }

  static List<RulePatternStats> _computeRuleStats({
    required List<DaySummary> allDays,
    required List<TradingRule> allRules,
  }) {
    final Map<String, TradingRule> rulesById = <String, TradingRule>{
      for (final TradingRule r in allRules) r.id: r,
    };

    // Sort closed days newest-first so snapshots and occurrences are ordered newest-first.
    final List<DaySummary> closedNewestFirst = allDays
        .where((DaySummary d) => d.day.isClosed)
        .toList(growable: false)
      ..sort(
        (DaySummary a, DaySummary b) => b.day.dateKey.compareTo(a.day.dateKey),
      );

    final Map<String, _MutableRuleBucket> buckets =
        <String, _MutableRuleBucket>{};

    // Seed buckets with active rules so active rules are always visible in Patterns.
    for (final TradingRule rule in allRules) {
      if (rule.status == RuleStatus.active && rule.deletedAt == null) {
        buckets[rule.id] = _MutableRuleBucket(
          ruleId: rule.id,
          ruleText: rule.text,
          ruleReason: rule.reason,
          sortOrder: rule.sortOrder,
        );
      }
    }

    for (final DaySummary summary in closedNewestFirst) {
      for (final DayRuleResult res in summary.results) {
        if (res.deletedAt != null) continue;
        final TradingRule? liveRule = rulesById[res.ruleId];
        final _MutableRuleBucket bucket = buckets.putIfAbsent(
          res.ruleId,
          () => _MutableRuleBucket(
            ruleId: res.ruleId,
            ruleText: liveRule?.text ?? res.ruleTextSnapshot,
            ruleReason: liveRule?.reason ?? res.ruleReasonSnapshot,
            sortOrder: liveRule?.sortOrder ?? 9999,
          ),
        );

        switch (res.outcome) {
          case DayRuleOutcome.kept:
            bucket.daysKept++;
            bucket.occurrences.add(
              RuleDayOccurrence(
                day: summary.day,
                result: res,
                notes: summary.notes,
              ),
            );
          case DayRuleOutcome.broken:
            bucket.daysBroken++;
            bucket.occurrences.add(
              RuleDayOccurrence(
                day: summary.day,
                result: res,
                notes: summary.notes,
              ),
            );
          case DayRuleOutcome.didNotComeUp:
            bucket.daysDidNotComeUp++;
        }
      }
    }

    final List<_MutableRuleBucket> sorted = buckets.values.toList()
      ..sort((_MutableRuleBucket a, _MutableRuleBucket b) {
        final int byBroken = b.daysBroken.compareTo(a.daysBroken);
        if (byBroken != 0) return byBroken;
        final int byCameUp =
            (b.daysKept + b.daysBroken).compareTo(a.daysKept + a.daysBroken);
        if (byCameUp != 0) return byCameUp;
        return a.sortOrder.compareTo(b.sortOrder);
      });

    return sorted
        .map(
          (_MutableRuleBucket b) => RulePatternStats(
            ruleId: b.ruleId,
            ruleText: b.ruleText,
            ruleReason: b.ruleReason,
            daysKept: b.daysKept,
            daysBroken: b.daysBroken,
            daysDidNotComeUp: b.daysDidNotComeUp,
            occurrences: List<RuleDayOccurrence>.unmodifiable(b.occurrences),
          ),
        )
        .toList(growable: false);
  }

  static List<SignPatternStats> _computeSignStats({
    required List<DaySummary> allDays,
    required DateTime referenceNow,
  }) {
    final DateTime cutoffDate = DateTime(
      referenceNow.year,
      referenceNow.month,
      referenceNow.day,
    ).subtract(const Duration(days: kRecentSignWindowDays - 1));
    final String cutoffDateKey = formatLocalDateKey(cutoffDate);

    final Map<EarlyWarningSign, List<ConfirmedSignNoteEntry>> entriesBySign =
        <EarlyWarningSign, List<ConfirmedSignNoteEntry>>{};

    final List<DaySummary> daysNewestFirst = List<DaySummary>.of(allDays)
      ..sort(
        (DaySummary a, DaySummary b) => b.day.dateKey.compareTo(a.day.dateKey),
      );

    for (final DaySummary daySummary in daysNewestFirst) {
      if (daySummary.day.deletedAt != null) continue;
      for (final JournalNote note in daySummary.notes) {
        if (note.deletedAt != null) continue;
        for (final NoteSignDetection sign in note.signs) {
          // Principle 4 (§3.4): Only confirmed items feed streaks and patterns!
          if (sign.confirmationStatus != ConfirmationStatus.confirmed) {
            continue;
          }
          entriesBySign
              .putIfAbsent(
                sign.sign,
                () => <ConfirmedSignNoteEntry>[],
              )
              .add(
                ConfirmedSignNoteEntry(
                  dayId: daySummary.day.id,
                  dateKey: daySummary.day.dateKey,
                  note: note,
                  detection: sign,
                ),
              );
        }
      }
    }

    final List<SignPatternStats> stats = <SignPatternStats>[];
    for (final MapEntry<EarlyWarningSign, List<ConfirmedSignNoteEntry>> entry
        in entriesBySign.entries) {
      final List<ConfirmedSignNoteEntry> items = entry.value;
      final int recentCount = items
          .where(
            (ConfirmedSignNoteEntry e) =>
                e.dateKey.compareTo(cutoffDateKey) >= 0,
          )
          .length;
      stats.add(
        SignPatternStats(
          sign: entry.key,
          recentConfirmedCount: recentCount,
          totalConfirmedCount: items.length,
          entries: List<ConfirmedSignNoteEntry>.unmodifiable(items),
        ),
      );
    }

    stats.sort((SignPatternStats a, SignPatternStats b) {
      final int byRecent =
          b.recentConfirmedCount.compareTo(a.recentConfirmedCount);
      if (byRecent != 0) return byRecent;
      final int byTotal =
          b.totalConfirmedCount.compareTo(a.totalConfirmedCount);
      if (byTotal != 0) return byTotal;
      return a.sign.label.compareTo(b.sign.label);
    });

    return stats;
  }
}

class _MutableRuleBucket {
  _MutableRuleBucket({
    required this.ruleId,
    required this.ruleText,
    required this.ruleReason,
    required this.sortOrder,
  });

  final String ruleId;
  final String ruleText;
  final String? ruleReason;
  final int sortOrder;
  int daysKept = 0;
  int daysBroken = 0;
  int daysDidNotComeUp = 0;
  final List<RuleDayOccurrence> occurrences = <RuleDayOccurrence>[];
}
