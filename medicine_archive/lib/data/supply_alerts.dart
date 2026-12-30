import 'models.dart';
import 'supply.dart';

/// A medicine to warn about, and whose it is.
class SupplyAlert {
  const SupplyAlert({required this.medicine, required this.profileName, required this.supply});

  final Medicine medicine;
  final String profileName;
  final Supply supply;
}

/// What the phone should do about running low notifications.
class SupplyAlertPlan {
  const SupplyAlertPlan({required this.now, required this.later, required this.sent});

  /// To show at once, in one notification.
  final List<SupplyAlert> now;

  /// To show later: one notification at each time, for its medicines.
  final Map<DateTime, List<SupplyAlert>> later;

  /// Per medicine id, when its last notification was shown or is due. Kept
  /// so each box is announced only once, read or not.
  final Map<String, DateTime> sent;

  bool get isEmpty => now.isEmpty && later.isEmpty;
}

/// When to notify that medicines are running low: once per box, at 9 in
/// the morning a week before it runs out (when the app starts showing it
/// as running low), or at once if that moment has already passed.
abstract final class SupplyAlerts {
  static const hour = 9;

  /// A warning due within this long after the last one is about the same
  /// running out, so it isn't sent again. Only real new supply (a new box,
  /// spare boxes added) moves it further.
  static const sameEpisode = Duration(days: 7);

  /// When [supply]'s notification is due.
  static DateTime dueAt(Supply supply) {
    final end = supply.runsOut;
    return DateTime(end.year, end.month, end.day - 7, hour);
  }

  /// What to show now and later, given when each medicine was last
  /// notified ([sent]). A medicine already notified is notified again only
  /// once it has new supply: its warning is due over [sameEpisode] after
  /// the last notification.
  static SupplyAlertPlan plan({
    required Iterable<Medicine> medicines,
    required Map<String, String> profileNames,
    required Map<String, DateTime> sent,
    required DateTime now,
  }) {
    final dueNow = <SupplyAlert>[];
    final later = <DateTime, List<SupplyAlert>>{};
    final record = <String, DateTime>{};
    for (final m in medicines) {
      final last = sent[m.id];
      final shown = last != null && !last.isAfter(now);
      final supply = m.archived ? null : Supply.of(m);
      if (supply == null) {
        // Nothing to warn about: forget a notification still ahead, keep one
        // already shown so the same box isn't announced twice.
        if (shown) record[m.id] = last;
        continue;
      }
      final at = dueAt(supply);
      // The same running out (the count only moved by a few days): no repeat.
      if (shown && !at.isAfter(last.add(sameEpisode))) {
        record[m.id] = last;
        continue;
      }
      final alert = SupplyAlert(
        medicine: m,
        profileName: profileNames[m.profileId] ?? '',
        supply: supply,
      );
      if (at.isAfter(now)) {
        later.putIfAbsent(at, () => []).add(alert);
        record[m.id] = at;
      } else {
        dueNow.add(alert);
        record[m.id] = now;
      }
    }
    return SupplyAlertPlan(now: dueNow, later: later, sent: record);
  }
}
