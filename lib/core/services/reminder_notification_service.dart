import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/reminder_settings.dart';

/// Abstraction for scheduling and cancelling Spotter's two optional local
/// notifications (§5.7):
/// 1. Before session start time to open Spotter.
/// 2. After session end time if the day is not closed.
abstract interface class ReminderNotificationService {
  /// Requests OS notification permission when the user enables a reminder.
  Future<bool> requestPermission();

  /// Synchronizes the scheduled local notifications with [settings] and
  /// whether today is already closed ([isTodayClosed]).
  Future<void> syncReminders({
    required ReminderSettings settings,
    required bool isTodayClosed,
    required DateTime now,
  });

  /// Cancels all scheduled notifications (e.g. when deleting all data).
  Future<void> cancelAll();
}

/// Production implementation backed by `flutter_local_notifications`.
final class FlutterLocalReminderNotificationService
    implements ReminderNotificationService {
  FlutterLocalReminderNotificationService();

  static const int kBeforeSessionNotificationId = 1001;
  static const int kAfterSessionNotificationId = 1002;
  static const String _kChannelId = 'spotter_session_reminders';
  static const String _kChannelName = 'Session Reminders';
  static const String _kChannelDescription =
      'Optional reminders before session start and after session end if the day is not closed.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const List<String> _kPreferredRegions = <String>[
    'America/',
    'Europe/',
    'Asia/',
    'Australia/',
    'Pacific/',
    'Africa/',
  ];

  /// Resolves a DST-aware local [tz.Location] matching [now]'s current offset
  /// and timezone abbreviation, falling back to offset match or [tz.UTC].
  @visibleForTesting
  static tz.Location resolveLocalLocation(DateTime now) {
    final Duration targetOffset = now.timeZoneOffset;
    final String targetAbbrev = now.timeZoneName;
    final int epochMs = now.millisecondsSinceEpoch;

    tz.Location? bestExact;
    tz.Location? bestOffsetOnly;

    bool isPreferred(String name) =>
        _kPreferredRegions.any((String prefix) => name.startsWith(prefix));

    for (final tz.Location loc in tz.timeZoneDatabase.locations.values) {
      final tz.TimeZone zone = loc.timeZone(epochMs);
      if (zone.offset != targetOffset) continue;

      final bool preferred = isPreferred(loc.name);
      if (zone.abbreviation == targetAbbrev) {
        if (preferred) {
          return loc;
        }
        bestExact ??= loc;
      } else if (preferred && bestOffsetOnly == null) {
        bestOffsetOnly = loc;
      } else {
        bestOffsetOnly ??= loc;
      }
    }

    return bestExact ?? bestOffsetOnly ?? tz.UTC;
  }

  Future<void> _ensureInitialized({DateTime? referenceNow}) async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    tz.setLocalLocation(resolveLocalLocation(referenceNow ?? DateTime.now()));

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(settings: initSettings);
    _initialized = true;
  }

  @override
  Future<bool> requestPermission() async {
    try {
      await _ensureInitialized();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final AndroidFlutterLocalNotificationsPlugin? androidImpl =
            _plugin.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final bool? granted =
            await androidImpl?.requestNotificationsPermission();
        return granted ?? true;
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final IOSFlutterLocalNotificationsPlugin? iosImpl =
            _plugin.resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin>();
        final bool? granted = await iosImpl?.requestPermissions(
          alert: true,
          badge: false,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> syncReminders({
    required ReminderSettings settings,
    required bool isTodayClosed,
    required DateTime now,
  }) async {
    try {
      await _ensureInitialized(referenceNow: now);
      final tz.Location localLocation = resolveLocalLocation(now);
      tz.setLocalLocation(localLocation);

      const NotificationDetails details = NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          _kChannelName,
          channelDescription: _kChannelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );

      // 1. Pre-session reminder
      if (settings.beforeSessionEnabled &&
          settings.sessionStartMinutes != null) {
        final tz.TZDateTime nextStart = computeNextOccurrence(
          now: now,
          minutesFromMidnight: settings.sessionStartMinutes!,
          skipToday: false,
          location: localLocation,
        );
        await _plugin.zonedSchedule(
          id: kBeforeSessionNotificationId,
          title: 'Before the open',
          body: 'Open Spotter and review your focus rule before the session.',
          scheduledDate: nextStart,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } else {
        await _plugin.cancel(id: kBeforeSessionNotificationId);
      }

      // 2. Post-session daily close reminder (skip today if today is already closed!)
      if (settings.afterSessionEnabled && settings.sessionEndMinutes != null) {
        final tz.TZDateTime nextEnd = computeNextOccurrence(
          now: now,
          minutesFromMidnight: settings.sessionEndMinutes!,
          skipToday: isTodayClosed,
          location: localLocation,
        );
        await _plugin.zonedSchedule(
          id: kAfterSessionNotificationId,
          title: 'Close today in Spotter',
          body: 'Your trading day is still open. Review your rules and pick tomorrow\'s focus.',
          scheduledDate: nextEnd,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      } else {
        await _plugin.cancel(id: kAfterSessionNotificationId);
      }
    } on Object {
      // Ignore platform channel errors on unsupported test environments.
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _ensureInitialized();
      await _plugin.cancelAll();
    } on Object {
      // Ignore platform channel errors in tests.
    }
  }

  /// Computes the next local wall-clock occurrence in [location] so daily
  /// `DateTimeComponents.time` reminders stay pinned to local time across DST.
  @visibleForTesting
  static tz.TZDateTime computeNextOccurrence({
    required DateTime now,
    required int minutesFromMidnight,
    required bool skipToday,
    required tz.Location location,
  }) {
    final int hour = (minutesFromMidnight ~/ 60).clamp(0, 23);
    final int minute = (minutesFromMidnight % 60).clamp(0, 59);

    DateTime candidateLocal = DateTime(
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (skipToday || !candidateLocal.isAfter(now)) {
      candidateLocal = candidateLocal.add(const Duration(days: 1));
    }

    return tz.TZDateTime(
      location,
      candidateLocal.year,
      candidateLocal.month,
      candidateLocal.day,
      candidateLocal.hour,
      candidateLocal.minute,
    );
  }
}

/// No-op/in-memory implementation for widget and unit tests.
final class NoopReminderNotificationService
    implements ReminderNotificationService {
  ReminderSettings? lastSyncedSettings;
  bool? lastSyncedIsTodayClosed;
  int syncCallCount = 0;
  int cancelAllCallCount = 0;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> syncReminders({
    required ReminderSettings settings,
    required bool isTodayClosed,
    required DateTime now,
  }) async {
    lastSyncedSettings = settings;
    lastSyncedIsTodayClosed = isTodayClosed;
    syncCallCount++;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCallCount++;
  }
}
