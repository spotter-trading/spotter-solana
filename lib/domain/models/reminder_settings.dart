/// Optional local notification settings (§5.7).
///
/// Off by default until the user sets their session times:
/// - One notification before session start time to open Spotter.
/// - One notification after session end time if the day is not closed.
class ReminderSettings {
  const ReminderSettings({
    this.beforeSessionEnabled = false,
    this.sessionStartMinutes,
    this.afterSessionEnabled = false,
    this.sessionEndMinutes,
  });

  /// Whether the pre-session reminder is active.
  final bool beforeSessionEnabled;

  /// Minutes from midnight (`0..1439`) for the pre-session reminder
  /// (e.g. `9 * 60 + 25 = 565` for 09:25).
  final int? sessionStartMinutes;

  /// Whether the post-session daily close reminder is active.
  final bool afterSessionEnabled;

  /// Minutes from midnight (`0..1439`) for the post-session reminder
  /// (e.g. `16 * 60 + 5 = 965` for 16:05).
  final int? sessionEndMinutes;

  bool get hasAnyActiveReminder =>
      (beforeSessionEnabled && sessionStartMinutes != null) ||
      (afterSessionEnabled && sessionEndMinutes != null);

  static String formatMinutesOfDay(int minutesFromMidnight) {
    final int clamped = minutesFromMidnight.clamp(0, 1439);
    final int hour24 = clamped ~/ 60;
    final int minute = clamped % 60;
    final String period = hour24 >= 12 ? 'PM' : 'AM';
    final int hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12:${minute.toString().padLeft(2, '0')} $period';
  }

  ReminderSettings copyWith({
    bool? beforeSessionEnabled,
    int? sessionStartMinutes,
    bool clearSessionStartMinutes = false,
    bool? afterSessionEnabled,
    int? sessionEndMinutes,
    bool clearSessionEndMinutes = false,
  }) {
    return ReminderSettings(
      beforeSessionEnabled: beforeSessionEnabled ?? this.beforeSessionEnabled,
      sessionStartMinutes: clearSessionStartMinutes
          ? null
          : (sessionStartMinutes ?? this.sessionStartMinutes),
      afterSessionEnabled: afterSessionEnabled ?? this.afterSessionEnabled,
      sessionEndMinutes: clearSessionEndMinutes
          ? null
          : (sessionEndMinutes ?? this.sessionEndMinutes),
    );
  }
}
