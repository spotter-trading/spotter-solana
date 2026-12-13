/// Injectable clock abstraction so date rollover, focus carry-forward,
/// and session elapsed timers are deterministic in tests.
abstract interface class Clock {
  DateTime now();
}

/// Production clock backed by the device's local system time.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// Formats a local [DateTime] as a calendar date key `YYYY-MM-DD`.
String formatLocalDateKey(DateTime dateTime) {
  final String year = dateTime.year.toString().padLeft(4, '0');
  final String month = dateTime.month.toString().padLeft(2, '0');
  final String day = dateTime.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

extension ClockDateKeyExtension on Clock {
  String todayDateKey() => formatLocalDateKey(now());
}
