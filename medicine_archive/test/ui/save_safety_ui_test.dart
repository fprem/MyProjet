import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/archive_store.dart';
import 'package:medicine_archive/data/backup.dart';
import 'package:medicine_archive/data/sealer.dart';
import 'package:medicine_archive/data/tags.dart';
import 'package:medicine_archive/scan/label_parser.dart';
import 'package:medicine_archive/ui/backup_flow.dart';
import 'package:medicine_archive/ui/recovery_screen.dart';

import 'fakes.dart';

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

class SavingFiles implements BackupFiles {
  Uint8List? saved;
  bool breaks = false;

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    if (breaks) throw Exception('The file chooser crashed');
    saved = bytes;
    return true;
  }

  @override
  Future<Uint8List?> pick() async => throw Exception('The file chooser crashed');
}

void main() {
  late FlakyStore store;
  late ArchiveRepository repo;

  setUp(() async {
    store = FlakyStore();
    repo = await ArchiveRepository.open(store);
    await repo.completeOnboarding();
  });

  Future<void> pumpApp(WidgetTester tester, {BackupFiles? files, Locale? locale}) async {
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty()),
        takePhoto: () async => null,
        backupFiles: files,
        backupCodec: const BackupCodec(iterations: 1000),
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  group('when the phone cannot save', () {
    testWidgets('a new medicine is not claimed as saved, and the person is told', (tester) async {
      await repo.createProfile('Anna');
      await pumpApp(tester);
      await tester.tap(find.text('Anna'));
      await tester.pumpAndSettle();

      store.fail = true;
      await tester.tap(find.byTooltip('Type it in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Eutirox');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining("Couldn't save on this phone"), findsOneWidget);
      expect(find.textContaining('Eutirox saved'), findsNothing);
      expect(repo.medicinesOf(repo.profiles.single.id), isEmpty);
    });

    testWidgets('folding a section springs back and says so', (tester) async {
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox', tags: [MedicineTags.morning]);
      await pumpApp(tester);
      await tester.tap(find.text('Anna'));
      await tester.pumpAndSettle();

      store.fail = true;
      await tester.tap(find.byKey(const ValueKey('header-${MedicineTags.morning}')));
      await tester.pumpAndSettle();

      expect(find.text('Eutirox'), findsOneWidget, reason: 'the section is still open');
      expect(find.textContaining("Couldn't save on this phone"), findsOneWidget);
    });

    testWidgets('in Italian', (tester) async {
      await pumpApp(tester, locale: const Locale('it'));
      store.fail = true;
      await tester.tap(find.text('Nuovo profilo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.pump();
      await tester.tap(find.text('Crea'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Impossibile salvare'), findsOneWidget);
      expect(repo.profiles, isEmpty);
    });
  });

  group('the backup reminder', () {
    testWidgets('asks for a first backup once there are medicines', (tester) async {
      final anna = await repo.createProfile('Anna');
      await pumpApp(tester, files: SavingFiles());
      expect(find.byKey(const ValueKey('backup-reminder')), findsNothing);

      await repo.addMedicine(anna.id, name: 'Eutirox');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-reminder')), findsOneWidget);
      expect(find.textContaining('No backup yet'), findsOneWidget);
    });

    testWidgets('Later hides it', (tester) async {
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await pumpApp(tester, files: SavingFiles());

      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-reminder')), findsNothing);
    });

    testWidgets('Export now saves a backup and the reminder goes away', (tester) async {
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      final files = SavingFiles();
      await pumpApp(tester, files: files);

      await tester.tap(find.text('Export now'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret pass');
      await tester.enterText(find.widgetWithText(TextField, 'Repeat password'), 'secret pass');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Export'));
      await settle(tester);

      expect(files.saved, isNotNull);
      expect(repo.lastBackupAt, isNotNull);
      expect(find.byKey(const ValueKey('backup-reminder')), findsNothing);
    });

    testWidgets('a broken file chooser says the export failed', (tester) async {
      final anna = await repo.createProfile('Anna');
      await repo.addMedicine(anna.id, name: 'Eutirox');
      await pumpApp(tester, files: SavingFiles()..breaks = true);

      await tester.tap(find.text('Export now'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret pass');
      await tester.enterText(find.widgetWithText(TextField, 'Repeat password'), 'secret pass');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Export'));
      await settle(tester);

      expect(find.textContaining("The backup couldn't be saved"), findsOneWidget);
      expect(repo.lastBackupAt, isNull);
    });

    testWidgets('a broken file chooser on import says nothing changed', (tester) async {
      await pumpApp(tester, files: SavingFiles());
      await tester.tap(find.text('Import a backup'));
      await tester.pumpAndSettle();
      expect(find.textContaining("The backup couldn't be imported"), findsOneWidget);
    });
  });

  group('the form', () {
    testWidgets('keeps a tag that was typed but not added with +', (tester) async {
      final anna = await repo.createProfile('Anna');
      await pumpApp(tester);
      await tester.tap(find.text('Anna'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Type it in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Tachipirina');
      await tester.enterText(find.widgetWithText(TextField, 'Add a tag'), 'When needed');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(repo.medicinesOf(anna.id).single.tags, ['When needed']);
    });
  });

  group('the recovery screen', () {
    Future<List<String>> pumpRecovery(
      WidgetTester tester,
      ArchiveProblem problem, {
      Locale? locale,
    }) async {
      final calls = <String>[];
      await tester.pumpWidget(
        RecoveryApp(
          problem: problem,
          locale: locale,
          onTryAgain: () async => calls.add('try'),
          onStartAgain: () async => calls.add('start'),
        ),
      );
      await tester.pumpAndSettle();
      return calls;
    }

    testWidgets('says why, warns against uninstalling, and can try again', (tester) async {
      final calls = await pumpRecovery(tester, ArchiveProblem.damaged);
      expect(find.text("Your archive can't be opened"), findsOneWidget);
      expect(find.textContaining('damaged'), findsOneWidget);
      expect(find.textContaining("Don't uninstall"), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(calls, ['try']);
    });

    testWidgets('starts again only after asking', (tester) async {
      final calls = await pumpRecovery(tester, ArchiveProblem.keyUnavailable);
      expect(find.textContaining('key'), findsWidgets);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Start again'));
      await tester.pumpAndSettle();
      expect(find.text('Start with an empty archive?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Start again'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Start again'));
      await tester.pumpAndSettle();
      expect(calls, ['start']);
    });

    testWidgets('an archive from a newer app only offers to try again', (tester) async {
      await pumpRecovery(tester, ArchiveProblem.unknownFormat);
      expect(find.textContaining('newer version'), findsOneWidget);
      expect(find.text('Start again'), findsNothing);
    });

    testWidgets('in Italian, with no English left in it', (tester) async {
      await pumpRecovery(tester, ArchiveProblem.damaged, locale: const Locale('it'));
      expect(find.text("Non è possibile aprire l'archivio"), findsOneWidget);
      expect(find.text('Riprova'), findsOneWidget);
      expect(find.textContaining('Wrong key'), findsNothing);
    });

    testWidgets('meets Android guidelines', (tester) async {
      await pumpRecovery(tester, ArchiveProblem.damaged);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  });
}
