import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/tags.dart';
import 'package:medicine_archive/l10n/l10n.dart';
import 'package:medicine_archive/notify/supply_notifier.dart';

import '../ui/fakes.dart';

class FakeNotifications implements PhoneNotifications {
  int asked = 0;
  final shown = <({int id, String title, String body})>[];
  final scheduled = <int, ({DateTime at, String title, String body})>{};

  @override
  Future<void> askPermission() async => asked++;

  @override
  Future<void> show(int id, {required String title, required String body}) async =>
      shown.add((id: id, title: title, body: body));

  @override
  Future<void> schedule(int id, DateTime at, {required String title, required String body}) async =>
      scheduled[id] = (at: at, title: title, body: body);

  @override
  Future<List<int>> pending() async => scheduled.keys.toList();

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ArchiveRepository repo;
  late FakeNotifications phone;
  late DateTime now;
  late SupplyNotifier notifier;

  setUp(() async {
    repo = await memoryRepository();
    phone = FakeNotifications();
    now = DateTime(2026, 12, 1, 10);
    notifier = SupplyNotifier(
      repository: repo,
      notifications: phone,
      l10n: () => lookupAppLocalizations(const Locale('it')),
      clock: () => now,
    );
  });

  Future<Medicine> addEutirox(String profileId, {String name = 'Eutirox'}) => repo.addMedicine(
    profileId,
    name: name,
    quantity: 50,
    unit: 'compresse',
    tags: const [MedicineTags.morning],
    openedOn: DateTime(2026, 11, 14),
  );

  test('schedules the warning ahead, in Italian, and asks permission once', () async {
    final mario = await repo.createProfile('Mario');
    await addEutirox(mario.id);
    await notifier.update();
    await notifier.update();

    expect(phone.asked, 1);
    expect(phone.shown, isEmpty);
    final s = phone.scheduled.values.single;
    expect(s.at, DateTime(2026, 12, 27, 9));
    expect(s.title, 'Eutirox finisce tra circa 7 giorni');
    expect(s.body, 'Per Mario');
  });

  test('already finished: shown at once, and only once', () async {
    final mario = await repo.createProfile('Mario');
    await addEutirox(mario.id);
    now = DateTime(2027, 1, 5, 18);
    await notifier.update();
    await notifier.update();
    now = DateTime(2027, 1, 6, 8);
    await notifier.update();

    expect(phone.shown.length, 1);
    expect(phone.shown.single.title, 'Eutirox è probabilmente finito');
    expect(phone.scheduled, isEmpty);
  });

  test('several medicines in one notification', () async {
    final mario = await repo.createProfile('Mario');
    final anna = await repo.createProfile('Anna');
    await addEutirox(mario.id);
    await addEutirox(anna.id, name: 'Cardioaspirin');
    now = DateTime(2026, 12, 30, 9);
    await notifier.update();

    final n = phone.shown.single;
    expect(n.title, '2 medicine stanno per finire');
    expect(n.body.split('\n'), [
      'Eutirox finisce tra circa 4 giorni (Mario)',
      'Cardioaspirin finisce tra circa 4 giorni (Anna)',
    ]);
  });

  test('a scheduled one is moved when the box changes, and dropped when archived', () async {
    final mario = await repo.createProfile('Mario');
    final m = await addEutirox(mario.id);
    await notifier.update();
    await repo.updateMedicine(m.copyWith(openedOn: DateTime(2026, 11, 20)));
    await notifier.update();
    expect(phone.scheduled.values.single.at, DateTime(2027, 1, 2, 9));

    await repo.setArchived(m.id, true);
    await notifier.update();
    expect(phone.scheduled, isEmpty);
    expect(phone.shown, isEmpty);
  });

  test('the record survives a restart of the app', () async {
    final store = MemoryStore();
    final first = await ArchiveRepository.open(store);
    final p = await first.createProfile('Mario');
    await first.addMedicine(
      p.id,
      name: 'Eutirox',
      quantity: 50,
      tags: const [MedicineTags.morning],
      openedOn: DateTime(2026, 11, 14),
    );
    now = DateTime(2027, 1, 5);
    await SupplyNotifier(repository: first, notifications: phone, clock: () => now).update();

    final again = await ArchiveRepository.open(store);
    await SupplyNotifier(repository: again, notifications: phone, clock: () => now).update();
    expect(phone.shown.length, 1);
  });

  test('nothing to warn about: no permission asked', () async {
    final mario = await repo.createProfile('Mario');
    await repo.addMedicine(mario.id, name: 'Tachipirina', tags: const ['Al bisogno']);
    await notifier.update();
    expect(phone.asked, 0);
    expect(phone.shown, isEmpty);
    expect(phone.scheduled, isEmpty);
  });
}
