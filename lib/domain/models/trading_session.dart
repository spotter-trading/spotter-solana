/// Represents a live trading session belonging to the [dayId] on which it
/// started (even if the session runs past midnight).
class TradingSession {
  const TradingSession({
    required this.id,
    required this.dayId,
    required this.startedAt,
    this.endedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String dayId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isActive => endedAt == null && deletedAt == null;

  /// Computes elapsed duration from [startedAt] to [endedAt] (or [currentTime]
  /// if still active). Clamped to zero if clock skew occurs.
  Duration elapsedAt(DateTime currentTime) {
    final DateTime end = endedAt ?? currentTime;
    final Duration diff = end.difference(startedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Formats the elapsed duration quietly without seconds (e.g., `0m`, `18m`,
  /// `1h 18m`) so Session Mode never repaints at 60fps or feels like a stopwatch.
  String formatElapsed(DateTime currentTime) {
    final Duration elapsed = elapsedAt(currentTime);
    final int totalMinutes = elapsed.inMinutes;
    final int hours = totalMinutes ~/ 60;
    final int minutes = totalMinutes % 60;
    if (hours == 0) {
      return '${minutes}m';
    }
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }
}
