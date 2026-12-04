import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/expiry.dart';

void main() {
  group('Expiry', () {
    test('a box is good until the end of its month', () {
      const march = Expiry(2027, 3);
      expect(march.status(DateTime(2027, 3, 31)), isNot(ExpiryStatus.expired));
      expect(march.status(DateTime(2027, 4, 1)), ExpiryStatus.expired);
    });

    test('it is "soon" within 30 days of the end, fine before that', () {
      const march = Expiry(2027, 3);
      expect(march.status(DateTime(2027, 1, 15)), ExpiryStatus.fine);
      expect(march.status(DateTime(2027, 2, 28)), ExpiryStatus.fine);
      expect(march.status(DateTime(2027, 3, 1)), ExpiryStatus.soon);
      expect(march.status(DateTime(2027, 3, 31)), ExpiryStatus.soon);
    });

    test('December rolls into the next year', () {
      const december = Expiry(2026, 12);
      expect(december.status(DateTime(2026, 12, 31)), ExpiryStatus.soon);
      expect(december.status(DateTime(2027, 1, 1)), ExpiryStatus.expired);
    });

    test('reads and writes "YYYY-MM", and shows "MM/YYYY"', () {
      expect(Expiry.tryParse('2027-03'), const Expiry(2027, 3));
      expect(const Expiry(2027, 3).toJson(), '2027-03');
      expect(const Expiry(2027, 3).label, '03/2027');
      expect(Expiry.tryParse('2027-13'), isNull);
      expect(Expiry.tryParse('nonsense'), isNull);
      expect(Expiry.tryParse(null), isNull);
    });
  });

  group('a medicine', () {
    test('keeps its expiry through JSON', () {
      const m = Medicine(id: 'a', profileId: 'p', name: 'Eutirox', expires: Expiry(2027, 3));
      expect(Medicine.fromJson(m.toJson()).expires, const Expiry(2027, 3));
    });

    test('from before expiry dates has none', () {
      final m = Medicine.fromJson({'id': 'a', 'profileId': 'p', 'name': 'Eutirox'});
      expect(m.expires, isNull);
    });

    test('copyWith can set and clear the expiry', () {
      const m = Medicine(id: 'a', profileId: 'p', name: 'Eutirox');
      final set = m.copyWith(expires: const Expiry(2027, 3));
      expect(set.expires, const Expiry(2027, 3));
      expect(set.copyWith(name: 'X').expires, const Expiry(2027, 3));
      expect(set.copyWith(expires: null).expires, isNull);
    });
  });
}
