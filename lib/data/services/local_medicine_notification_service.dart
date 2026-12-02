import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:wecare/domain/models/wecare_models.dart';

/// Schedules offline-capable daily local device push notifications for
/// medicines on mobile (Android/iOS), so elders never miss a pill even when
/// Wi-Fi or cellular data is disconnected.
class LocalMedicineNotificationService {
  LocalMedicineNotificationService({bool enablePlatformPlugin = true})
      : _enablePlatformPlugin = enablePlatformPlugin;

  final bool _enablePlatformPlugin;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _scheduledCount = 0;
  int sosNotificationSentCount = 0;
  int medicineAlarmNotificationSentCount = 0;

  int get scheduledCount => _scheduledCount;

  Future<void> initialize({
    ValueChanged<String>? onMedicineTakenFromNotification,
  }) async {
    if (_initialized || !_enablePlatformPlugin || kIsWeb) {
      return;
    }

    try {
      tzdata.initializeTimeZones();
      _configureLocalTimezone();
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final medId = response.payload;
          if (response.actionId == 'take_med' &&
              medId != null &&
              medId.isNotEmpty) {
            onMedicineTakenFromNotification?.call(medId);
          }
        },
      );

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      try {
        final canExact =
            await androidPlugin?.canScheduleExactNotifications() ?? false;
        if (!canExact) {
          await androidPlugin?.requestExactAlarmsPermission();
        }
      } catch (_) {}

      _initialized = true;
    } catch (e) {
      debugPrint('Local medicine notification init skipped: $e');
    }
  }

  void _configureLocalTimezone() {
    try {
      final offsetMs = DateTime.now().timeZoneOffset.inMilliseconds;
      // Prefer Asia/Kolkata when offset is +05:30, otherwise match current offset.
      if (offsetMs == const Duration(hours: 5, minutes: 30).inMilliseconds) {
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
        return;
      }
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.currentTimeZone.offset.inMilliseconds == offsetMs) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (_) {}
  }

  /// Pure helper for computing the next local schedule time for a pill slot.
  @visibleForTesting
  static DateTime nextOccurrence(
    DateTime now, {
    required int hour24,
    required int minute,
  }) {
    final todaySlot = DateTime(now.year, now.month, now.day, hour24, minute);
    if (todaySlot.isAfter(now)) {
      return todaySlot;
    }
    return todaySlot.add(const Duration(days: 1));
  }

  static List<({int hour24, int minute})> _doseTimesForFrequency(
    MedicineItem med,
  ) {
    final lower = med.frequency.toLowerCase();
    if (lower.contains('three') || lower.contains('3')) {
      return [
        (hour24: med.hour24, minute: med.minute),
        (hour24: (med.hour24 + 6) % 24, minute: med.minute),
        (hour24: (med.hour24 + 12) % 24, minute: med.minute),
      ];
    }
    if (lower.contains('twice') || lower.contains('2')) {
      return [
        (hour24: med.hour24, minute: med.minute),
        (hour24: (med.hour24 + 12) % 24, minute: med.minute),
      ];
    }
    return [(hour24: med.hour24, minute: med.minute)];
  }

  Future<void> syncDailyReminders(List<MedicineItem> medicines) async {
    _scheduledCount = medicines.where((m) => !m.taken).length;
    if (!_initialized || !_enablePlatformPlugin || kIsWeb) {
      return;
    }

    try {
      for (var id = 1000; id < 1200; id++) {
        await _plugin.cancel(id: id);
      }
      final now = tz.TZDateTime.now(tz.local);
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      var useExact = false;
      try {
        useExact =
            await androidPlugin?.canScheduleExactNotifications() ?? false;
      } catch (_) {
        useExact = false;
      }

      var notifId = 1000;
      for (final med in medicines) {
        if (med.taken) continue;

        final doses = _doseTimesForFrequency(med);
        for (final dose in doses) {
          final nextLocal = nextOccurrence(
            now,
            hour24: dose.hour24,
            minute: dose.minute,
          );
          final scheduledDate = tz.TZDateTime.from(nextLocal, tz.local);

          const androidDetails = AndroidNotificationDetails(
            'wecare_medicine_alarm_v2',
            'Medicine Time Alarms',
            channelDescription:
                'Loud alarm reminders when it is time to take medicines',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            fullScreenIntent: true,
            enableVibration: true,
            actions: <AndroidNotificationAction>[
              AndroidNotificationAction(
                'take_med',
                'I Took This ✓',
                showsUserInterface: true,
              ),
            ],
          );

          const details = NotificationDetails(
            android: androidDetails,
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              interruptionLevel: InterruptionLevel.timeSensitive,
            ),
          );

          final title = 'Medicine Alarm (${med.slotLabel})';
          final body = '${med.name} — ${med.dosage} (${med.frequency})';
          final currentId = notifId++;

          try {
            await _plugin.zonedSchedule(
              id: currentId,
              title: title,
              body: body,
              scheduledDate: scheduledDate,
              notificationDetails: details,
              androidScheduleMode: useExact
                  ? AndroidScheduleMode.exactAllowWhileIdle
                  : AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: DateTimeComponents.time,
              payload: med.id,
            );
          } catch (_) {
            try {
              await _plugin.zonedSchedule(
                id: currentId,
                title: title,
                body: body,
                scheduledDate: scheduledDate,
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                matchDateTimeComponents: DateTimeComponents.time,
                payload: med.id,
              );
            } catch (err) {
              debugPrint('Skipped single pill alarm (${med.name}): $err');
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Scheduling offline pill notifications skipped: $e');
    }
  }

  Future<void> showInstantPreviewNotification(MedicineItem med) async {
    medicineAlarmNotificationSentCount += 1;
    if (!_initialized || !_enablePlatformPlugin || kIsWeb) {
      return;
    }
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'wecare_medicine_alarm_v2',
          'Medicine Time Alarms',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          fullScreenIntent: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      await _plugin.show(
        id: 9999,
        title: 'Time to Take Medicine (${med.slotLabel})',
        body: '${med.name} • ${med.dosage} (${med.frequency})',
        notificationDetails: details,
        payload: med.id,
      );
    } catch (_) {}
  }

  Future<void> showSosAlertNotification({
    required String seniorName,
    required String address,
    required bool isCountdown,
    String recipientLabel = 'Surya (Family)',
  }) async {
    sosNotificationSentCount += 1;
    if (!_initialized || !_enablePlatformPlugin || kIsWeb) {
      return;
    }
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'wecare_sos_alarm_v2',
          'Family Emergency SOS Alarms',
          channelDescription:
              'High-priority SOS alarm notification sent to Family and Ward 12 RWA',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          fullScreenIntent: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.critical,
        ),
      );
      await _plugin.show(
        id: 9110,
        title: isCountdown
            ? 'SOS for $recipientLabel: $seniorName Needs Help!'
            : 'URGENT SOS for $recipientLabel: $seniorName!',
        body: '$address • Open WeCare Family view immediately.',
        notificationDetails: details,
        payload: 'sos_alert',
      );
    } catch (_) {}
  }

  /// Schedules a one-off reminder or alarm created by Jose.
  Future<void> scheduleOneOffReminder({
    required String reminderId,
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    if (!_initialized || !_enablePlatformPlugin || kIsWeb) {
      return;
    }
    if (!scheduledAt.isAfter(DateTime.now())) {
      return;
    }
    try {
      final notifId = 50000 + (reminderId.hashCode.abs() % 40000);
      final scheduledDate = tz.TZDateTime.from(scheduledAt, tz.local);
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      var useExact = false;
      try {
        useExact =
            await androidPlugin?.canScheduleExactNotifications() ?? false;
      } catch (_) {
        useExact = false;
      }

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'wecare_jose_reminders_v1',
          'Jose Reminders & Alarms',
          channelDescription:
              'Personal reminders and alarms scheduled with Jose',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );

      await _plugin.zonedSchedule(
        id: notifId,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: useExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: reminderId,
      );
    } catch (e) {
      debugPrint('Skipping Jose reminder notification: $e');
    }
  }
}
