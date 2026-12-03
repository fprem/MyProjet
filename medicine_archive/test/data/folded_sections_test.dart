import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/tags.dart';

import '../ui/fakes.dart';

void main() {
  test('every section starts open', () async {
    final repo = await memoryRepository();
    final anna = await repo.createProfile('Anna');
    expect(repo.foldedSections(anna.id), isEmpty);
  });

  test('a folded section is remembered, also after reopening', () async {
    final store = MemoryStore();
    final repo = await ArchiveRepository.open(store);
    final anna = await repo.createProfile('Anna');
    var notified = 0;
    repo.addListener(() => notified++);

    await repo.setSectionFolded(anna.id, MedicineTags.morning, true);
    await repo.setSectionFolded(anna.id, null, true);
    expect(notified, 2);
    expect(repo.foldedSections(anna.id), {MedicineTags.morning, null});

    final again = await ArchiveRepository.open(store);
    expect(again.foldedSections(anna.id), {MedicineTags.morning, null});

    await again.setSectionFolded(anna.id, MedicineTags.morning, false);
    expect((await ArchiveRepository.open(store)).foldedSections(anna.id), {null});
  });

  test('each profile has its own folds', () async {
    final repo = await memoryRepository();
    final anna = await repo.createProfile('Anna');
    final marco = await repo.createProfile('Marco');
    await repo.setSectionFolded(anna.id, MedicineTags.evening, true);
    expect(repo.foldedSections(marco.id), isEmpty);
  });

  test('deleting a profile forgets its folds', () async {
    final store = MemoryStore();
    final repo = await ArchiveRepository.open(store);
    final anna = await repo.createProfile('Anna');
    await repo.setSectionFolded(anna.id, 'When needed', true);
    await repo.deleteProfile(anna.id);
    expect(repo.foldedSections(anna.id), isEmpty);
    expect(store.data!['folded'] ?? const {}, isEmpty);
  });

  test('archives from before 1.4.1 open with every section open', () async {
    final store = MemoryStore()
      ..data = {
        'profiles': [
          {'id': 'p1', 'name': 'Anna'},
        ],
        'medicines': [],
        'onboarded': true,
      };
    expect((await ArchiveRepository.open(store)).foldedSections('p1'), isEmpty);
  });
}
