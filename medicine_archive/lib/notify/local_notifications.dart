import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../l10n/l10n.dart';
import 'supply_notifier.dart';

/// Android notifications through flutter_local_notifications. Everything
/// stays on the phone: nothing goes through a server.
class LocalNotifications implements PhoneNotifications {
  LocalNotifications._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  static const _channel = 'running_low';

  static Future<LocalNotifications> start() async {
    tzdata.initializeTimeZones();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
    );
    return LocalNotifications._(plugin);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  NotificationDetails _details(String body) {
    final l10n = systemL10n();
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channel,
        l10n.supplyNotificationChannel,
        channelDescription: l10n.supplyNotificationChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        // A lock screen set to hide sensitive content hides the names.
        visibility: NotificationVisibility.private,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
  }

  @override
  Future<void> askPermission() async {
    await _android?.requestNotificationsPermission();
  }

  @override
  Future<void> show(int id, {required String title, required String body}) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: _details(body),
  );

  @override
  Future<void> schedule(int id, DateTime at, {required String title, required String body}) =>
      _plugin.zonedSchedule(
        id: id,
        // The same moment in UTC: the phone's local time was already applied.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: _details(body),
        // No exact alarm permission: a few minutes late is fine.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );

  @override
  Future<List<int>> pending() async => [
    for (final r in await _plugin.pendingNotificationRequests()) r.id,
  ];

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}
