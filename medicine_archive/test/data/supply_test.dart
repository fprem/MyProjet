import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/supply.dart';
import 'package:medicine_archive/data/tags.dart';

import '../ui/fakes.dart';

void main() {
  Medicine eutirox({
    int? quantity = 50,
    String unit = 'compresse',
    List<String> tags = const [MedicineTags.morning],
    double perDose = 1,
    DateTime? openedOn,
    int spareBoxes = 0,
  }) => Medicine(
    id: 'a',
    profileId: 'p',
    name: 'Eutirox',
    quantity: quantity,
    unit: unit,
    tags: tags,
    perDose: perDose,
    openedOn: openedOn ?? DateTime(2026, 11, 14),
    spareBoxes: spareBoxes,
  );

  group('the count', () {
    test('50 tablets, one each morning, opened 14 Nov: runs out on 3 Jan', () {
      expect(Supply.of(eutirox())!.runsOut, DateTime(2027, 1, 3));
    });

    test('two times of day use it twice as fast', () {
      final m = eutirox(
        quantity: 30,
        tags: const [MedicineTags.morning, MedicineTags.evening],
        openedOn: DateTime(2026, 12, 1),
      );
      expect(Supply.of(m)!.runsOut, DateTime(2026, 12, 16));
    });

    test('half a tablet each time makes it last twice as long', () {
      final m = eutirox(quantity: 20, perDose: 0.5, openedOn: DateTime(2026, 12, 1));
      expect(Supply.of(m)!.runsOut, DateTime(2027, 1, 10));
    });

    test('spare boxes at home count too', () {
      final m = eutirox(quantity: 20, spareBoxes: 1, openedOn: DateTime(2026, 12, 1));
      expect(Supply.of(m)!.runsOut, DateTime(2027, 1, 10));
    });

    test('your own tags do not count as doses', () {
      final m = eutirox(tags: const [MedicineTags.morning, 'Heart']);
      expect(Supply.of(m)!.runsOut, DateTime(2027, 1, 3));
    });
  });

  group('no count', () {
    test('without a time of day, such as When needed', () {
      expect(Supply.of(eutirox(tags: const ['When needed'])), isNull);
    });

    test('without a quantity', () {
      expect(Supply.of(eutirox(quantity: null)), isNull);
    });

    test('without the day the box was opened', () {
      const m = Medicine(
        id: 'a',
        profileId: 'p',
        name: 'Eutirox',
        quantity: 50,
        tags: [MedicineTags.morning],
      );
      expect(Supply.of(m), isNull);
    });

    test('for liquids measured in ml or drops', () {
      expect(Supply.of(eutirox(unit: 'ml')), isNull);
      expect(Supply.of(eutirox(unit: 'gocce')), isNull);
    });

    test('says which piece is missing', () {
      expect(Supply.missing(eutirox()), isNull);
      expect(Supply.missing(eutirox(tags: const ['When needed'])), SupplyGap.schedule);
      expect(Supply.missing(eutirox(quantity: null)), SupplyGap.quantity);
      expect(Supply.missing(eutirox(quantity: 0)), SupplyGap.quantity);
      expect(Supply.missing(eutirox(unit: 'ml')), SupplyGap.measured);
      const old = Medicine(
        id: 'a',
        profileId: 'p',
        name: 'Eutirox',
        quantity: 50,
        tags: [MedicineTags.morning],
      );
      expect(Supply.missing(old), SupplyGap.openedOn);
    });
  });

  group('the warning', () {
    final supply = Supply.of(eutirox())!; // runs out on 3 Jan
    test('nothing until a week before', () {
      expect(supply.daysLeft(DateTime(2026, 12, 26)), 8);
      expect(supply.status(DateTime(2026, 12, 26)), SupplyStatus.fine);
    });

    test('low for the last week', () {
      expect(supply.status(DateTime(2026, 12, 27)), SupplyStatus.low);
      expect(supply.daysLeft(DateTime(2027, 1, 2, 22, 30)), 1);
      expect(supply.status(DateTime(2027, 1, 2)), SupplyStatus.low);
    });

    test('finished from the day it runs out', () {
      expect(supply.status(DateTime(2027, 1, 3)), SupplyStatus.out);
      expect(supply.status(DateTime(2027, 2, 1)), SupplyStatus.out);
    });
  });

  group('a medicine', () {
    test('keeps its count settings through JSON', () {
      final m = eutirox(perDose: 0.5, spareBoxes: 2);
      final back = Medicine.fromJson(m.toJson());
      expect(back.perDose, 0.5);
      expect(back.spareBoxes, 2);
      expect(back.openedOn, DateTime(2026, 11, 14));
    });

    test('from before this version: one each time, no spares, no opening day', () {
      final m = Medicine.fromJson({'id': 'a', 'profileId': 'p', 'name': 'Eutirox'});
      expect(m.perDose, 1);
      expect(m.spareBoxes, 0);
      expect(m.openedOn, isNull);
    });

    test('a new box starts the count today and uses up a spare', () {
      final m = eutirox(spareBoxes: 2).withNewBox(DateTime(2027, 1, 2, 9, 41));
      expect(m.openedOn, DateTime(2027, 1, 2));
      expect(m.spareBoxes, 1);
      expect(eutirox().withNewBox(DateTime(2027, 1, 2)).spareBoxes, 0);
    });
  });

  test('the repository saves the count settings', () async {
    final repo = await ArchiveRepository.open(MemoryStore());
    final p = await repo.createProfile('Anna');
    await repo.addMedicine(
      p.id,
      name: 'Eutirox',
      quantity: 50,
      perDose: 0.5,
      spareBoxes: 1,
      openedOn: DateTime(2026, 11, 14, 18),
    );
    final m = repo.medicinesOf(p.id).single;
    expect((m.perDose, m.spareBoxes, m.openedOn), (0.5, 1, DateTime(2026, 11, 14)));
    await repo.updateMedicine(m.withNewBox(DateTime(2027, 1, 2)));
    expect(repo.medicinesOf(p.id).single.openedOn, DateTime(2027, 1, 2));
  });
}
