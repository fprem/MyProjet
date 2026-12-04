import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/expiry.dart';
import 'package:medicine_archive/scan/barcode_scan.dart';
import 'package:medicine_archive/scan/label_parser.dart';

import 'fakes.dart';

void main() {
  late ArchiveRepository repo;
  late Profile anna;
  final now = DateTime.now();
  final thisMonth = Expiry(now.year, now.month);
  final lastMonth = now.month == 1 ? Expiry(now.year - 1, 12) : Expiry(now.year, now.month - 1);
  final farAhead = Expiry(now.year + 3, 3);

  setUp(() async {
    repo = await memoryRepository();
    anna = await repo.createProfile('Anna');
  });

  Future<void> pumpAnna(
    WidgetTester tester, {
    BarcodeScan? barcode,
    Map<String, LabelResult> catalog = const {},
    Locale? locale,
  }) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty(), catalog: catalog),
        scanBarcode: (_) async => barcode,
        takePhoto: () async => null,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();
  }

  Finder banner() => find.byKey(const ValueKey('expiry-banner'));

  group('in the form', () {
    testWidgets('the expiry is optional and picked in two taps', (tester) async {
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Type it in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Eutirox');

      await tester.ensureVisible(find.text('Expiry (optional)'));
      await tester.tap(find.text('Expiry (optional)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mar'));
      await tester.pumpAndSettle();
      expect(find.text('03/${now.year + 1}'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.medicinesOf(anna.id).single.expires, Expiry(now.year + 1, 3));
    });

    testWidgets('saving without one is fine', (tester) async {
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Type it in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Eutirox');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.medicinesOf(anna.id).single.expires, isNull);
    });

    testWidgets('an expiry can be cleared', (tester) async {
      await repo.addMedicine(anna.id, name: 'Eutirox', expires: farAhead);
      await pumpAnna(tester);
      await tester.tap(find.text('Eutirox'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(farAhead.label));
      await tester.tap(find.text(farAhead.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.medicinesOf(anna.id).single.expires, isNull);
    });

    testWidgets('a scanned barcode with an expiry fills it in', (tester) async {
      await pumpAnna(
        tester,
        barcode: const BarcodeRead('012745093', expires: Expiry(2027, 3)),
        catalog: {'012745093': const LabelResult(name: 'Tachipirina')},
      );
      await tester.tap(find.byTooltip('Scan box'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('03/2027'));
      expect(find.text('03/2027'), findsOneWidget);
    });
  });

  group('in the list', () {
    testWidgets('a date far off stays off the card, to keep the list calm', (tester) async {
      await repo.addMedicine(anna.id, name: 'Eutirox', strength: '50 mcg', expires: farAhead);
      await pumpAnna(tester);
      expect(find.textContaining(farAhead.label), findsNothing);
      expect(find.textContaining('Expires soon'), findsNothing);
      expect(find.textContaining('Expired'), findsNothing);
      expect(banner(), findsNothing, reason: 'nothing to warn about');
    });

    testWidgets('one expiring this month is marked, and counted under the name', (tester) async {
      await repo.addMedicine(anna.id, name: 'Eutirox', expires: thisMonth);
      await pumpAnna(tester);
      expect(find.text('Expires soon · ${thisMonth.label}'), findsOneWidget);
      expect(
        find.descendant(of: banner(), matching: find.text('1 medicine expires soon')),
        findsOneWidget,
      );
    });

    testWidgets('one past its date is marked expired', (tester) async {
      await repo.addMedicine(anna.id, name: 'Eutirox', expires: lastMonth);
      await repo.addMedicine(anna.id, name: 'Tachipirina', expires: lastMonth);
      await pumpAnna(tester);
      expect(find.text('Expired · ${lastMonth.label}'), findsNWidgets(2));
      expect(
        find.descendant(of: banner(), matching: find.text('2 medicines have expired')),
        findsOneWidget,
      );
    });

    testWidgets('archived medicines do not warn', (tester) async {
      final old = await repo.addMedicine(anna.id, name: 'Eutirox', expires: lastMonth);
      await repo.setArchived(old.id, true);
      await pumpAnna(tester);
      expect(banner(), findsNothing);
    });

    testWidgets('a screen reader hears the warning with the medicine', (tester) async {
      final handle = tester.ensureSemantics();
      await repo.addMedicine(anna.id, name: 'Eutirox', expires: lastMonth);
      await pumpAnna(tester);
      expect(find.bySemanticsLabel(RegExp(r'Eutirox[\s\S]*Expired')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('in Italian', (tester) async {
      await repo.addMedicine(anna.id, name: 'Eutirox', expires: thisMonth);
      await repo.addMedicine(anna.id, name: 'Tachipirina', expires: lastMonth);
      await pumpAnna(tester, locale: const Locale('it'));
      expect(find.text('Scade a breve · ${thisMonth.label}'), findsOneWidget);
      expect(find.text('Scaduto · ${lastMonth.label}'), findsOneWidget);
      expect(find.text('1 farmaco scade a breve'), findsOneWidget);
      expect(find.text('1 farmaco è scaduto'), findsOneWidget);
    });
  });

  testWidgets('the doctor page does not show expiry dates', (tester) async {
    await repo.addMedicine(anna.id, name: 'Eutirox', expires: lastMonth);
    await pumpAnna(tester);
    await tester.tap(find.byTooltip('Show the doctor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Expired'), findsNothing);
    expect(find.textContaining(lastMonth.label), findsNothing);
  });
}
