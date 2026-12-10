import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/tags.dart';
import 'package:medicine_archive/scan/label_parser.dart';

import 'fakes.dart';

void main() {
  late ArchiveRepository repo;
  late Profile anna;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime daysAgo(int n) => DateTime(today.year, today.month, today.day - n);

  setUp(() async {
    repo = await memoryRepository();
    anna = await repo.createProfile('Anna');
  });

  Future<void> pumpAnna(WidgetTester tester, {Locale? locale}) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty()),
        takePhoto: () async => null,
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();
  }

  /// Eutirox, 30 tablets a box, one each morning, with [left] days to go
  /// counting the [spareBoxes] too.
  Future<Medicine> eutirox({required int left, int spareBoxes = 0, List<String>? tags}) =>
      repo.addMedicine(
        anna.id,
        name: 'Eutirox',
        quantity: 30,
        unit: 'compresse',
        tags: tags ?? const [MedicineTags.morning],
        openedOn: daysAgo(30 * (1 + spareBoxes) - left),
        spareBoxes: spareBoxes,
      );

  /// Opens Eutirox, already saved, in the form and scrolls to the count.
  Future<void> editEutirox(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Options for Eutirox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  Finder banner() => find.byKey(const ValueKey('supply-banner'));

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Type it in'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Eutirox');
    await tester.enterText(find.widgetWithText(TextField, 'Quantity (optional)'), '30');
    await tester.pump();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) => tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)
        .last,
  );

  group('in the form', () {
    testWidgets('a new medicine counts from today, one each time, no spares', (tester) async {
      await pumpAnna(tester);
      await openForm(tester);
      await scrollTo(tester, find.text('Morning'));
      await tester.tap(find.text('Morning'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Box opened on'));
      expect(find.text(DateFormat.yMMMMd('en').format(today)), findsOneWidget);
      final runsOut = DateFormat.MMMMd(
        'en',
      ).format(DateTime(today.year, today.month, today.day + 30));
      await scrollTo(tester, find.textContaining('Lasts until'));
      expect(find.textContaining('Lasts until $runsOut'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final m = repo.medicinesOf(anna.id).single;
      expect((m.perDose, m.spareBoxes, m.openedOn), (1.0, 0, today));
    });

    testWidgets('without a time of day it says what the count needs', (tester) async {
      await pumpAnna(tester);
      await openForm(tester);
      await scrollTo(tester, find.textContaining('warns you before'));
      expect(find.textContaining('Lasts until'), findsNothing);
    });

    testWidgets('a medicine from before 1.6 is asked for the opening day', (tester) async {
      await repo.addMedicine(
        anna.id,
        name: 'Eutirox',
        quantity: 30,
        unit: 'compresse',
        tags: const [MedicineTags.morning],
      );
      await pumpAnna(tester);
      await editEutirox(tester);
      await scrollTo(tester, find.textContaining('day the box was opened'));
      expect(find.textContaining('Add the quantity'), findsNothing);
    });

    testWidgets('liquids are said to have no count', (tester) async {
      await pumpAnna(tester);
      await openForm(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Unit (optional)'), 'ml');
      await scrollTo(tester, find.text('Morning'));
      await tester.tap(find.text('Morning'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.textContaining("can't be counted"));
      expect(find.textContaining('Lasts until'), findsNothing);
    });

    testWidgets('a box that ran out says so, with the day', (tester) async {
      await eutirox(left: -3);
      await pumpAnna(tester);
      await editEutirox(tester);
      final day = DateFormat.MMMMd('en').format(daysAgo(3));
      await scrollTo(tester, find.textContaining('Probably finished on $day'));
      expect(find.textContaining('Lasts until'), findsNothing);
    });

    testWidgets('a date in another year shows the year', (tester) async {
      await eutirox(left: 400, spareBoxes: 20);
      await pumpAnna(tester);
      await editEutirox(tester);
      final day = DateFormat.yMMMMd('en').format(daysAgo(-400));
      await scrollTo(tester, find.textContaining('Lasts until $day'));
    });

    testWidgets('an opening day from long ago can still be changed', (tester) async {
      await repo.addMedicine(
        anna.id,
        name: 'Eutirox',
        quantity: 30,
        tags: const [MedicineTags.morning],
        openedOn: DateTime(today.year - 4, 3, 1),
      );
      await pumpAnna(tester);
      await editEutirox(tester);
      await scrollTo(tester, find.text('Box opened on'));
      await tester.tap(find.text('Box opened on'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets('the opening day can be cleared, which stops the count', (tester) async {
      await eutirox(left: 5);
      await pumpAnna(tester);
      await editEutirox(tester);
      await scrollTo(tester, find.byTooltip('Clear the date'));
      await tester.tap(find.byTooltip('Clear the date'));
      await tester.pumpAndSettle();
      expect(find.text('Not set'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.medicinesOf(anna.id).single.openedOn, isNull);
      expect(banner(), findsNothing);
    });

    testWidgets('half a tablet each time, and spare boxes, are set with buttons', (tester) async {
      await pumpAnna(tester);
      await openForm(tester);
      await scrollTo(tester, find.byTooltip('More boxes'));
      await tester.ensureVisible(find.byTooltip('Fewer each time'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fewer each time'));
      await tester.tap(find.byTooltip('More boxes'));
      await tester.pumpAndSettle();
      expect(find.text('0.5'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final m = repo.medicinesOf(anna.id).single;
      expect((m.perDose, m.spareBoxes), (0.5, 1));
    });

    testWidgets('it never goes below half a tablet', (tester) async {
      await pumpAnna(tester);
      await openForm(tester);
      await scrollTo(tester, find.byTooltip('More boxes'));
      await tester.ensureVisible(find.byTooltip('Fewer each time'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Fewer each time'));
        await tester.pump();
      }
      expect(find.text('0.5'), findsOneWidget);
    });
  });

  group('in the list', () {
    testWidgets('nothing shows while there is more than a week left', (tester) async {
      await eutirox(left: 12);
      await pumpAnna(tester);
      expect(find.textContaining('days left'), findsNothing);
      expect(banner(), findsNothing);
    });

    testWidgets('the last week shows on the card and under the name', (tester) async {
      await eutirox(left: 5);
      await pumpAnna(tester);
      expect(find.text('About 5 days left'), findsOneWidget);
      expect(
        find.descendant(of: banner(), matching: find.text('Eutirox runs out in about 5 days')),
        findsOneWidget,
      );
    });

    testWidgets('the last day says tomorrow', (tester) async {
      await eutirox(left: 1);
      await pumpAnna(tester);
      expect(find.text('Runs out tomorrow'), findsOneWidget);
      expect(find.text('Eutirox runs out tomorrow'), findsOneWidget);
    });

    testWidgets('after that it is probably finished', (tester) async {
      await eutirox(left: -3);
      await pumpAnna(tester);
      expect(find.text('Probably finished'), findsOneWidget);
      expect(find.text('Eutirox is probably finished'), findsOneWidget);
    });

    testWidgets('When needed medicines and archived ones never warn', (tester) async {
      await eutirox(left: 2, tags: const ['When needed']);
      final old = await repo.addMedicine(
        anna.id,
        name: 'Augmentin',
        quantity: 12,
        tags: const [MedicineTags.morning],
        openedOn: daysAgo(40),
      );
      await repo.setArchived(old.id, true);
      await pumpAnna(tester);
      expect(banner(), findsNothing);
      expect(find.text('Probably finished'), findsNothing);
    });

    testWidgets('a screen reader hears the warning with the medicine', (tester) async {
      final handle = tester.ensureSemantics();
      await eutirox(left: 5);
      await pumpAnna(tester);
      expect(find.bySemanticsLabel(RegExp(r'Eutirox[\s\S]*About 5 days left')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the doctor page shows no warnings', (tester) async {
      await eutirox(left: -3);
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Show the doctor'));
      await tester.pumpAndSettle();
      expect(find.textContaining('finished'), findsNothing);
    });
  });

  group('a new box', () {
    testWidgets('is the first thing in the ⋮ menu, and restarts the count', (tester) async {
      await eutirox(left: -3, spareBoxes: 1);
      await pumpAnna(tester);
      expect(find.text('Probably finished'), findsOneWidget);
      await tester.tap(find.byTooltip('Options for Eutirox'));
      await tester.pumpAndSettle();
      final newBox = find.text('I opened a new box today');
      final edit = find.text('Edit');
      expect(tester.getTopLeft(newBox).dy, lessThan(tester.getTopLeft(edit).dy));
      await tester.tap(newBox);
      await tester.pumpAndSettle();

      final m = repo.medicinesOf(anna.id).single;
      expect((m.openedOn, m.spareBoxes), (today, 0));
      expect(find.text('Probably finished'), findsNothing);
      expect(find.text('New box noted for Eutirox'), findsOneWidget);
    });

    testWidgets('can be undone', (tester) async {
      final before = await eutirox(left: -3);
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Options for Eutirox'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I opened a new box today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.medicinesOf(anna.id).single.openedOn, before.openedOn);
    });

    testWidgets('undo keeps changes made since, and only puts the count back', (tester) async {
      final before = await eutirox(left: -3, spareBoxes: 1);
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Options for Eutirox'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I opened a new box today'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => repo.setTags(before.id, const [MedicineTags.evening]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final m = repo.medicinesOf(anna.id).single;
      expect((m.openedOn, m.spareBoxes), (before.openedOn, 1));
      expect(m.tags, [MedicineTags.evening]);
    });

    testWidgets('undo does nothing once the medicine is deleted', (tester) async {
      final before = await eutirox(left: -3);
      await pumpAnna(tester);
      await tester.tap(find.byTooltip('Options for Eutirox'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I opened a new box today'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => repo.deleteMedicine(before.id));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(repo.medicinesOf(anna.id), isEmpty);
    });

    testWidgets('is not offered for archived medicines', (tester) async {
      final m = await eutirox(left: 5);
      await repo.setArchived(m.id, true);
      await pumpAnna(tester);
      await tester.tap(find.textContaining('Archived'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Options for Eutirox'));
      await tester.pumpAndSettle();
      expect(find.text('I opened a new box today'), findsNothing);
    });
  });

  testWidgets('in Italian', (tester) async {
    await eutirox(left: 5);
    await repo.addMedicine(
      anna.id,
      name: 'Cardioaspirina',
      quantity: 30,
      tags: const [MedicineTags.noon],
      openedOn: daysAgo(40),
    );
    await pumpAnna(tester, locale: const Locale('it'));
    expect(find.text('Finisce tra circa 5 giorni'), findsOneWidget);
    expect(find.text('Probabilmente finito'), findsOneWidget);
    expect(find.text('Eutirox finisce tra circa 5 giorni'), findsOneWidget);
    expect(find.text('Cardioaspirina è probabilmente finito'), findsOneWidget);
  });

  testWidgets('in Italian the form says "fino al giorno"', (tester) async {
    await eutirox(left: 12);
    await pumpAnna(tester, locale: const Locale('it'));
    await tester.tap(find.byTooltip('Opzioni per Eutirox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifica'));
    await tester.pumpAndSettle();
    final day = DateFormat.MMMMd('it').format(daysAgo(-12));
    await scrollTo(tester, find.textContaining('Dura fino al giorno $day'));
  });
}
