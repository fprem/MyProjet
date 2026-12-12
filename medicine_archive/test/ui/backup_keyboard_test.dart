import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/backup.dart';
import 'package:medicine_archive/scan/label_parser.dart';
import 'package:medicine_archive/ui/backup_flow.dart';

import 'fakes.dart';

class _Files implements BackupFiles {
  _Files(this.toPick);
  final Uint8List toPick;

  @override
  Future<bool> save(String fileName, Uint8List bytes) async => true;

  @override
  Future<Uint8List?> pick() async => toPick;
}

/// With the keyboard open, the backup password boxes stay in view and the
/// buttons never sit on top of them.
void main() {
  const codec = BackupCodec(iterations: 1000);
  late ArchiveRepository repo;

  setUp(() async {
    repo = await memoryRepository();
    await repo.createProfile('Anna');
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    required Size phone,
    double textScale = 1,
    Locale? locale,
  }) async {
    tester.view.physicalSize = phone * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final file = await tester.runAsync(() async => codec.seal(await repo.exportData(), 'x'));
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty()),
        takePhoto: () async => null,
        backupFiles: _Files(file!),
        backupCodec: codec,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Taps [field], scrolling to it first if need be, as a person would, and
  /// the keyboard opens: it takes [keyboard] dp at the bottom.
  Future<void> typeInto(WidgetTester tester, Finder field, double keyboard) async {
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.tap(field);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * tester.view.devicePixelRatio);
    await tester.pumpAndSettle();
  }

  void expectInView(WidgetTester tester, Finder field, double keyboard) {
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final box = tester.getRect(field);
    expect(box.top, greaterThanOrEqualTo(0), reason: 'the box starts on screen');
    expect(box.bottom, lessThanOrEqualTo(screen.height - keyboard), reason: 'above the keyboard');
    // Whatever is drawn on the middle of the box is the box itself.
    final hit = tester.hitTestOnBinding(box.center);
    final inField = hit.path.any(
      (e) => e.target is RenderObject && _isUnder(e.target as RenderObject, field, tester),
    );
    expect(inField, isTrue, reason: 'nothing covers the box');
    final buttons = find.descendant(
      of: find.byType(Dialog),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    for (final button in buttons.evaluate()) {
      final rect = tester.getRect(find.byElementPredicate((e) => e == button));
      expect(rect.overlaps(box), isFalse, reason: 'a button sits on the box');
    }
  }

  const keyboard = 340.0;
  const phones = {'typical phone': Size(412, 915), 'small phone': Size(360, 640)};

  for (final MapEntry(key: name, value: phone) in phones.entries) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('export: both password boxes stay in view ($name, text x$scale)', (tester) async {
        await pumpApp(tester, phone: phone, textScale: scale);
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Export backup'));
        await tester.pumpAndSettle();

        final password = find.widgetWithText(TextField, 'Password');
        final repeat = find.widgetWithText(TextField, 'Repeat password');
        await typeInto(tester, password, keyboard);
        expectInView(tester, password, keyboard);
        await tester.enterText(password, 'secret pass');
        await typeInto(tester, repeat, keyboard);
        expectInView(tester, repeat, keyboard);
        await tester.enterText(repeat, 'secret pass');
        await tester.pumpAndSettle();

        // The buttons are still there to reach, under the boxes.
        final export = find.widgetWithText(FilledButton, 'Export');
        await tester.ensureVisible(export);
        await tester.pumpAndSettle();
        expect(tester.getRect(export).top, greaterThan(tester.getRect(repeat).bottom));
        expect(tester.widget<FilledButton>(export).onPressed, isNotNull);
      });

      testWidgets('import: the password box stays in view ($name, text x$scale)', (tester) async {
        await pumpApp(tester, phone: phone, textScale: scale);
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Import backup'));
        await tester.pumpAndSettle();

        final password = find.widgetWithText(TextField, 'Password');
        await typeInto(tester, password, keyboard);
        expectInView(tester, password, keyboard);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

bool _isUnder(RenderObject target, Finder field, WidgetTester tester) {
  final top = tester.renderObject(field);
  RenderObject? node = target;
  while (node != null) {
    if (node == top) return true;
    node = node.parent;
  }
  return false;
}
