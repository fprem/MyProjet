import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/models.dart';
import 'package:medicine_archive/data/supply_alerts.dart';
import 'package:medicine_archive/data/tags.dart';

void main() {
  // 50 tablets, one each morning, opened 14 Nov: runs out on 3 Jan, so the
  // warning is due on 27 Dec at 9.
  Medicine eutirox({String id = 'a', DateTime? openedOn, bool archived = false, int quantity = 50}) =>
      Medicine(
        id: id,
        profileId: 'p',
        name: 'Eutirox',
        quantity: quantity,
        unit: 'compresse',
        tags: const [MedicineTags.morning],
        openedOn: openedOn ?? DateTime(2026, 11, 14),
        archived: archived,
      );
  final due = DateTime(2026, 12, 27, 9);

  SupplyAlertPlan plan(List<Medicine> medicines, DateTime now, [Map<String, DateTime>? sent]) =>
      SupplyAlerts.plan(
        medicines: medicines,
        profileNames: const {'p': 'Mario'},
        sent: sent ?? const {},
        now: now,
      );

  test('a week before it runs out, at 9 in the morning', () {
    final p = plan([eutirox()], DateTime(2026, 12, 1));
    expect(p.now, isEmpty);
    expect(p.later.keys, [due]);
    expect(p.later[due]!.single.profileName, 'Mario');
    expect(p.sent, {'a': due});
  });

  test('at once when that moment has passed, also when already finished', () {
    final now = DateTime(2027, 1, 10, 15);
    final p = plan([eutirox()], now);
    expect(p.now.single.medicine.id, 'a');
    expect(p.later, isEmpty);
    expect(p.sent, {'a': now});
  });

  test('only once: not again after it was shown, read or not', () {
    final p = plan([eutirox()], DateTime(2027, 1, 5), {'a': due});
    expect(p.isEmpty, isTrue);
    expect(p.sent, {'a': due});
  });

  test('not again when finished after warning that it was running low', () {
    final p = plan([eutirox()], DateTime(2027, 1, 4), {'a': DateTime(2026, 12, 28, 10)});
    expect(p.isEmpty, isTrue);
  });

  test('not again when the count changes a little during the last week', () {
    final shown = DateTime(2026, 12, 28, 10);
    final p = plan([eutirox(quantity: 52)], DateTime(2026, 12, 29), {'a': shown});
    expect(p.isEmpty, isTrue);
  });

  test('a new box gets its own notification', () {
    final newBox = eutirox(openedOn: DateTime(2027, 1, 3));
    final p = plan([newBox], DateTime(2027, 1, 3, 12), {'a': due});
    expect(p.now, isEmpty);
    expect(p.later.keys, [DateTime(2027, 2, 15, 9)]);
  });

  test('one notification for medicines due at the same time', () {
    final p = plan([eutirox(), eutirox(id: 'b')], DateTime(2027, 1, 10));
    expect(p.now.length, 2);
    final q = plan([eutirox(), eutirox(id: 'b')], DateTime(2026, 12, 1));
    expect(q.later[due]!.length, 2);
  });

  test('archived or uncounted: nothing, and a pending one is dropped', () {
    final p = plan([eutirox(archived: true)], DateTime(2026, 12, 1), {'a': due});
    expect(p.isEmpty, isTrue);
    expect(p.sent, isEmpty);
  });

  test('archived after it was shown: the record is kept', () {
    final p = plan([eutirox(archived: true)], DateTime(2027, 1, 1), {'a': due});
    expect(p.sent, {'a': due});
  });

  test('deleted medicines are forgotten', () {
    final p = plan([], DateTime(2027, 1, 1), {'a': due});
    expect(p.sent, isEmpty);
  });
}
