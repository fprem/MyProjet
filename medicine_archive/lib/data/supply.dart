import 'models.dart';
import 'tags.dart';

/// How a box being taken every day is lasting.
enum SupplyStatus { fine, low, out }

/// Why there is no count: what the medicine still needs, or that it is
/// measured rather than counted.
enum SupplyGap { schedule, quantity, openedOn, measured }

/// When a medicine taken at set times of day runs out, from the pills in
/// the box (and the spare boxes), how many are taken each time, and the day
/// the open box was started. It assumes every dose is taken.
class Supply {
  const Supply._(this.runsOut);

  /// The first day without a dose left.
  final DateTime runsOut;

  /// Units that are not counted one by one, so they can't be counted down.
  static final _measured = RegExp(r'^(ml|gocce|drops|g)$', caseSensitive: false);

  /// The count for [m], or null when it can't be worked out: no times of
  /// day (such as "When needed"), no quantity, no opening day, or a liquid.
  static Supply? of(Medicine m) {
    if (missing(m) != null || m.perDose <= 0) return null;
    final doses = m.tags.where(MedicineTags.isFixed).length;
    final opened = m.openedOn!;
    final days = (m.quantity! * (1 + m.spareBoxes) / (doses * m.perDose)).floor();
    return Supply._(DateTime(opened.year, opened.month, opened.day + days));
  }

  /// Why [m] has no count, or null when it has everything it needs.
  static SupplyGap? missing(Medicine m) {
    if (_measured.hasMatch(m.unit.trim())) return SupplyGap.measured;
    if (!m.tags.any(MedicineTags.isFixed)) return SupplyGap.schedule;
    if ((m.quantity ?? 0) <= 0) return SupplyGap.quantity;
    if (m.openedOn == null) return SupplyGap.openedOn;
    return null;
  }

  /// Whole days from [today] until it runs out; 0 or less once it has.
  int daysLeft(DateTime today) {
    final day = DateTime.utc(today.year, today.month, today.day);
    final end = DateTime.utc(runsOut.year, runsOut.month, runsOut.day);
    return end.difference(day).inDays;
  }

  /// Low for the last week; out from the day it runs out.
  SupplyStatus status(DateTime today) => switch (daysLeft(today)) {
    <= 0 => SupplyStatus.out,
    <= 7 => SupplyStatus.low,
    _ => SupplyStatus.fine,
  };
}
