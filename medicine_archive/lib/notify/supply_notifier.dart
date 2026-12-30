import 'package:flutter/widgets.dart';

import '../data/archive_repository.dart';
import '../data/supply_alerts.dart';
import '../l10n/l10n.dart';

/// The phone's notifications, as the app uses them.
abstract class PhoneNotifications {
  /// Asks to show notifications (Android 13 and later ask the person).
  Future<void> askPermission();

  Future<void> show(int id, {required String title, required String body});

  /// Shows a notification at [at], even if the app is closed then.
  Future<void> schedule(int id, DateTime at, {required String title, required String body});

  /// The notifications scheduled and not shown yet, by id.
  Future<List<int>> pending();

  Future<void> cancel(int id);
}

/// Tells the person, with a phone notification, when medicines are running
/// low or should be finished: once for each box, read or not (see
/// [SupplyAlerts]). Notifications still ahead are scheduled with the phone,
/// so they arrive even if the app isn't opened.
class SupplyNotifier with WidgetsBindingObserver {
  SupplyNotifier({
    required this.repository,
    required this.notifications,
    AppLocalizations Function()? l10n,
    DateTime Function()? clock,
  }) : _l10n = l10n ?? systemL10n,
       _clock = clock ?? DateTime.now;

  final ArchiveRepository repository;
  final PhoneNotifications notifications;
  final AppLocalizations Function() _l10n;
  final DateTime Function() _clock;

  bool _asked = false;
  Future<void>? _running;
  bool _again = false;

  /// Checks now, after every change to the archive, and whenever the app
  /// comes back to the front (a day may have passed).
  void start() {
    repository.addListener(update);
    WidgetsBinding.instance.addObserver(this);
    update();
  }

  void stop() {
    repository.removeListener(update);
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) update();
  }

  /// Brings the notifications in line with the archive. Calls while one is
  /// running make it run once more at the end.
  Future<void> update() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    late final Future<void> run;
    run = _loop().whenComplete(() {
      if (identical(_running, run)) _running = null;
    });
    return _running = run;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      try {
        await _sync();
      } catch (_) {
        // A notification that can't be shown must never break the app.
      }
    } while (_again);
  }

  Future<void> _sync() async {
    final now = _clock();
    final plan = SupplyAlerts.plan(
      medicines: repository.allMedicines,
      profileNames: {for (final p in repository.profiles) p.id: p.name},
      sent: repository.supplyAlerts,
      now: now,
    );
    if (!plan.isEmpty && !_asked) {
      _asked = true;
      await notifications.askPermission();
    }
    final l10n = _l10n();
    // Ones still ahead are replaced by the new plan. Ones whose time has come
    // but the phone hasn't shown yet are left to arrive.
    for (final id in await notifications.pending()) {
      if (_timeOf(id).isAfter(now)) await notifications.cancel(id);
    }
    if (plan.now.isNotEmpty) {
      final (:title, :body) = _text(l10n, plan.now, now);
      await notifications.show(_idOf(now), title: title, body: body);
    }
    for (final MapEntry(key: at, value: alerts) in plan.later.entries) {
      final (:title, :body) = _text(l10n, alerts, at);
      await notifications.schedule(_idOf(at), at, title: title, body: body);
    }
    if (!_same(plan.sent, repository.supplyAlerts)) {
      await saved(repository.setSupplyAlerts(plan.sent));
    }
  }

  /// Ids are the minute the notification is due, so the time can be read back.
  static int _idOf(DateTime at) => at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;

  static DateTime _timeOf(int id) =>
      DateTime.fromMillisecondsSinceEpoch(id * Duration.millisecondsPerMinute);

  static ({String title, String body}) _text(
    AppLocalizations l10n,
    List<SupplyAlert> alerts,
    DateTime at,
  ) {
    String line(SupplyAlert a) {
      final days = a.supply.daysLeft(at);
      final name = a.medicine.name;
      return days <= 0 ? l10n.isProbablyFinished(name) : l10n.runsOutIn(name, days);
    }

    if (alerts.length == 1) {
      final a = alerts.single;
      return (title: line(a), body: l10n.supplyNotificationFor(a.profileName));
    }
    return (
      title: l10n.supplyNotificationMany(alerts.length),
      body: [for (final a in alerts) l10n.supplyNotificationLine(line(a), a.profileName)].join('\n'),
    );
  }

  static bool _same(Map<String, DateTime> a, Map<String, DateTime> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
}
