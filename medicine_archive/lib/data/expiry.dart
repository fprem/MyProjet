/// How close a medicine is to its expiry.
enum ExpiryStatus { fine, soon, expired }

/// The expiry printed on a box: a month and a year ("SCAD. 03/2027"). Boxes
/// give no day, so a box is good until the last day of that month.
class Expiry {
  const Expiry(this.year, this.month);

  final int year;
  final int month;

  /// The last day the box is good.
  DateTime get lastDay => DateTime(year, month + 1, 0);

  /// "Soon" from 30 days before [lastDay]; expired the day after it.
  ExpiryStatus status(DateTime today) {
    final day = DateTime(today.year, today.month, today.day);
    if (day.isAfter(lastDay)) return ExpiryStatus.expired;
    if (!day.isBefore(lastDay.subtract(const Duration(days: 30)))) return ExpiryStatus.soon;
    return ExpiryStatus.fine;
  }

  /// "03/2027", as boxes print it.
  String get label => '${month.toString().padLeft(2, '0')}/$year';

  String toJson() => '$year-${month.toString().padLeft(2, '0')}';

  static final _json = RegExp(r'^(\d{4})-(\d{2})$');

  /// Reads [toJson]'s "2027-03"; null for anything else.
  static Expiry? tryParse(Object? value) {
    if (value is! String) return null;
    final m = _json.firstMatch(value);
    if (m == null) return null;
    return valid(int.parse(m[1]!), int.parse(m[2]!));
  }

  /// An expiry, or null when [month] or [year] can't be one.
  static Expiry? valid(int year, int month) {
    if (month < 1 || month > 12 || year < 2000 || year > 2099) return null;
    return Expiry(year, month);
  }

  @override
  bool operator ==(Object other) => other is Expiry && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => 'Expiry($label)';
}
