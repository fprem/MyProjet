import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/archive_store.dart';
import 'package:medicine_archive/data/backup.dart';
import 'package:medicine_archive/data/encrypted_file_store.dart';
import 'package:medicine_archive/data/key_provider.dart';
import 'package:medicine_archive/data/photo_store.dart';
import 'package:medicine_archive/data/tags.dart';

/// A store that can be told to fail, like a full disk.
class FlakyStore implements ArchiveStore {
  Map<String, dynamic>? data;
  bool fail = false;

  @override
  Future<Map<String, dynamic>?> read() async => data;

  @override
  Future<void> write(Map<String, dynamic> json) async {
    if (fail) throw const FileSystemException('No space left on device');
    data = json;
  }
}

/// A photo store whose writes fail after [okWrites] of them.
class FlakyPhotoStore extends MemoryPhotoStore {
  int? okWrites;

  @override
  Future<void> write(String id, Uint8List bytes) async {
    if (okWrites case final n?) {
      if (n <= 0) throw const FileSystemException('No space left on device');
      okWrites = n - 1;
    }
    await super.write(id, bytes);
  }
}

/// Remembers which photos are on the "phone".
class CountingPhotoStore extends MemoryPhotoStore {
  final ids = <String>{};

  @override
  Future<void> write(String id, Uint8List bytes) async {
    ids.add(id);
    await super.write(id, bytes);
  }

  @override
  Future<void> delete(String id) async {
    ids.remove(id);
    await super.delete(id);
  }
}

class BrokenKeys implements KeyProvider {
  @override
  Future<List<int>> key() async => throw Exception('Keystore said no');
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('save_safety'));
  tearDown(() => dir.delete(recursive: true));

  group('the archive file', () {
    test('many saves at once all land, the last one wins, and no temporary file is left', () async {
      final keys = InMemoryKeyProvider();
      final store = EncryptedFileStore(file: File('${dir.path}/archive.enc'), keys: keys);
      await Future.wait([
        for (var i = 0; i < 30; i++) store.write({'n': i}),
      ]);
      final again = EncryptedFileStore(file: File('${dir.path}/archive.enc'), keys: keys);
      expect(await again.read(), {'n': 29});
      expect(dir.listSync().map((f) => f.path.split('/').last), ['archive.enc']);
    });

    test('quick changes to the repository are all saved', () async {
      final keys = InMemoryKeyProvider();
      EncryptedFileStore store() =>
          EncryptedFileStore(file: File('${dir.path}/archive.enc'), keys: keys);
      final repo = await ArchiveRepository.open(store());
      final anna = await repo.createProfile('Anna');
      final m = await repo.addMedicine(anna.id, name: 'Eutirox', tags: [MedicineTags.morning]);
      // Not awaited one by one, as when sections are tapped quickly.
      await Future.wait([
        repo.setSectionFolded(anna.id, MedicineTags.morning, true),
        repo.setSectionFolded(anna.id, null, true),
        repo.setTags(m.id, [MedicineTags.evening]),
        repo.setPhoneColours(true),
      ]);
      final reopened = await ArchiveRepository.open(store());
      expect(reopened.foldedSections(anna.id), {MedicineTags.morning, null});
      expect(reopened.medicinesOf(anna.id).single.tags, [MedicineTags.evening]);
      expect(reopened.phoneColours, isTrue);
    });

    test('set aside, it is kept under another name and the app starts empty', () async {
      final keys = InMemoryKeyProvider();
      final file = File('${dir.path}/archive.enc');
      final store = EncryptedFileStore(file: file, keys: keys);
      await store.write({'profiles': [], 'medicines': []});
      final kept = await store.setAside(DateTime(2026, 12, 10, 20, 15, 30));
      expect(kept!.path.split('/').last, 'archive-set-aside-20261210201530.enc');
      expect(await file.exists(), isFalse);
      expect(await store.read(), isNull);
    });

    test('when the phone does not hand over the key, it says so', () async {
      final file = File('${dir.path}/archive.enc');
      await EncryptedFileStore(file: file, keys: InMemoryKeyProvider()).write({'a': 1});
      final store = EncryptedFileStore(file: file, keys: BrokenKeys());
      await expectLater(
        store.read(),
        throwsA(
          isA<ArchiveDecryptionException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.keyUnavailable,
          ),
        ),
      );
    });

    test('a file from an unknown version is told apart from a damaged one', () async {
      final file = File('${dir.path}/archive.enc');
      await file.writeAsBytes([9, 1, 2, 3]);
      final store = EncryptedFileStore(file: file, keys: InMemoryKeyProvider());
      await expectLater(
        store.read(),
        throwsA(
          isA<ArchiveDecryptionException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.unknownFormat,
          ),
        ),
      );
    });
  });

  group('a change that cannot be saved', () {
    late FlakyStore store;
    late ArchiveRepository repo;
    late Profile anna;

    setUp(() async {
      store = FlakyStore();
      repo = await ArchiveRepository.open(store);
      anna = await repo.createProfile('Anna');
      store.fail = true;
    });

    test('throws, is undone, and is reported once', () async {
      final failures = <SaveFailedException>[];
      repo.saveFailures.listen(failures.add);
      var notified = 0;
      repo.addListener(() => notified++);

      await expectLater(repo.createProfile('Marco'), throwsA(isA<SaveFailedException>()));
      await Future<void>.delayed(Duration.zero);

      expect(repo.profiles.map((p) => p.name), ['Anna']);
      expect(failures, hasLength(1));
      expect(notified, 1, reason: 'the screens are told to show the undone state');
    });

    test('leaves a medicine as it was', () async {
      store.fail = false;
      final m = await repo.addMedicine(anna.id, name: 'Eutirox', quantity: 50);
      store.fail = true;
      await expectLater(
        repo.updateMedicine(m.copyWith(name: 'Eutirox 75', quantity: 30)),
        throwsA(isA<SaveFailedException>()),
      );
      expect(repo.medicinesOf(anna.id).single.name, 'Eutirox');
      expect(repo.medicinesOf(anna.id).single.quantity, 50);
    });

    test('does not keep the photo of a medicine that was not added', () async {
      final photos = CountingPhotoStore();
      final flaky = FlakyStore();
      final repo = await ArchiveRepository.open(flaky, photos: photos);
      final anna = await repo.createProfile('Anna');
      flaky.fail = true;
      await expectLater(
        repo.addMedicine(anna.id, name: 'Eutirox', photo: Uint8List.fromList([1, 2, 3])),
        throwsA(isA<SaveFailedException>()),
      );
      expect(repo.medicinesOf(anna.id), isEmpty);
      expect(photos.ids, isEmpty);
    });

    test('saved() turns it into false', () async {
      expect(await saved(repo.createProfile('Marco')), isFalse);
      store.fail = false;
      expect(await saved(repo.createProfile('Marco')), isTrue);
    });
  });

  group('importing a backup', () {
    Future<Map<String, dynamic>> backupWithPhotos(int count) async {
      final other = await ArchiveRepository.open(FlakyStore(), photos: MemoryPhotoStore());
      final p = await other.createProfile('Marco');
      for (var i = 0; i < count; i++) {
        await other.addMedicine(p.id, name: 'M$i', photo: Uint8List.fromList([i]));
      }
      return other.exportData();
    }

    test('keeps everything as it was when a photo cannot be written', () async {
      final photos = FlakyPhotoStore();
      final repo = await ArchiveRepository.open(FlakyStore(), photos: photos);
      final anna = await repo.createProfile('Anna');
      final kept = await repo.addMedicine(
        anna.id,
        name: 'Eutirox',
        photo: Uint8List.fromList([42]),
      );
      final backup = await backupWithPhotos(3);

      photos.okWrites = 1;
      await expectLater(repo.importData(backup), throwsA(isA<SaveFailedException>()));

      expect(repo.profiles.map((p) => p.name), ['Anna']);
      expect(await repo.photoOf(repo.medicinesOf(anna.id).single), [42]);
      expect(kept.id, repo.medicinesOf(anna.id).single.id);
    });

    test('keeps everything as it was when the archive cannot be saved', () async {
      final store = FlakyStore();
      final photos = MemoryPhotoStore();
      final repo = await ArchiveRepository.open(store, photos: photos);
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox', photo: Uint8List.fromList([42]));
      final backup = await backupWithPhotos(2);

      store.fail = true;
      await expectLater(repo.importData(backup), throwsA(isA<SaveFailedException>()));
      expect(repo.profiles.map((p) => p.name), ['Anna']);
      expect(await repo.photoOf(repo.medicinesOf(anna.id).single), [42]);
    });

    test('importing the same backup twice keeps every photo, and no stray ones', () async {
      final photos = CountingPhotoStore();
      final repo = await ArchiveRepository.open(FlakyStore(), photos: photos);
      final backup = await backupWithPhotos(2);
      await repo.importData(backup);
      await repo.importData(backup);
      final marco = repo.profiles.single;
      final medicines = repo.medicinesOf(marco.id);
      expect(medicines.map((m) => m.name), ['M0', 'M1']);
      expect(await repo.photoOf(medicines[0]), [0]);
      expect(await repo.photoOf(medicines[1]), [1]);
      expect(photos.ids, {for (final m in medicines) m.id});
    });

    test('leaves out medicines whose profile is not in the backup', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      final backup = await backupWithPhotos(1);
      (backup['medicines'] as List).add({'id': 'stray', 'profileId': 'nobody', 'name': 'Stray'});
      await repo.importData(backup);
      expect(repo.medicinesOf(repo.profiles.single.id).map((m) => m.name), ['M0']);
    });

    test('a backup with a nameless medicine is not a backup', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      final backup = await backupWithPhotos(1);
      final p = (backup['profiles'] as List).single as Map<String, dynamic>;
      (backup['medicines'] as List).add({'id': 'x', 'profileId': p['id'], 'name': '  '});
      await expectLater(repo.importData(backup), throwsA(isA<BackupException>()));
    });
  });

  group('the backup reminder', () {
    final day = DateTime(2026, 12, 10);

    test('shows once there are medicines and no backup', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      expect(repo.needsBackupReminder(day), isFalse);
      final anna = await repo.createProfile('Anna');
      expect(repo.needsBackupReminder(day), isFalse, reason: 'no medicines yet');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      expect(repo.needsBackupReminder(day), isTrue);
    });

    test('goes away after a backup, and comes back a month after it once things changed', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await repo.markBackedUp(day);
      expect(
        repo.needsBackupReminder(day.add(const Duration(days: 40))),
        isFalse,
        reason: 'nothing changed since',
      );
      await repo.addMedicine(anna.id, name: 'Brufen');
      expect(repo.needsBackupReminder(day.add(const Duration(days: 29))), isFalse);
      expect(repo.needsBackupReminder(day.add(const Duration(days: 30))), isTrue);
    });

    test('folding a section or picking colours is not a change that needs a backup', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await repo.markBackedUp(day);
      await repo.setSectionFolded(anna.id, null, true);
      await repo.setPhoneColours(true);
      expect(repo.needsBackupReminder(day.add(const Duration(days: 60))), isFalse);
    });

    test('Later puts it off for a week', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await repo.snoozeBackupReminder(day);
      expect(repo.needsBackupReminder(day.add(const Duration(days: 6))), isFalse);
      expect(repo.needsBackupReminder(day.add(const Duration(days: 7))), isTrue);
    });

    test('is remembered on this phone, and an older archive with medicines asks for one', () async {
      final store = FlakyStore();
      final repo = await ArchiveRepository.open(store);
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await repo.markBackedUp(day);
      final reopened = await ArchiveRepository.open(store);
      expect(reopened.lastBackupAt, day);
      expect(reopened.needsBackupReminder(day.add(const Duration(days: 90))), isFalse);

      store.data!
        ..remove('lastBackupAt')
        ..remove('changedSinceBackup');
      final older = await ArchiveRepository.open(store);
      expect(older.needsBackupReminder(day), isTrue);
    });

    test('is not carried in backups', () async {
      final repo = await ArchiveRepository.open(FlakyStore());
      await repo.markBackedUp(day);
      final data = await repo.exportData();
      expect(data.keys, isNot(contains('lastBackupAt')));
    });
  });
}
