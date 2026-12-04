import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/tags.dart';
import 'package:medicine_archive/scan/label_parser.dart';

import 'fakes.dart';

void main() {
  late ArchiveRepository repo;
  late Profile anna;

  setUp(() async {
    repo = await memoryRepository();
    anna = await repo.createProfile('Anna');
  });

  Future<void> pumpAnna(WidgetTester tester, {Locale? locale}) async {
    // A typical phone: 412 x 915 dp.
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

  Future<void> addMany(int n) async {
    for (var i = 1; i <= n; i++) {
      await repo.addMedicine(
        anna.id,
        name: 'Medicine ${i.toString().padLeft(2, '0')}',
        tags: [MedicineTags.morning],
      );
    }
  }

  Finder bar() => find.byKey(const ValueKey('action-bar'));
  Finder inBar(String name) => find.descendant(of: bar(), matching: find.byTooltip(name));
  Rect button(WidgetTester tester, String name) => tester.getRect(
    find.descendant(
      of: inBar(name),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    ),
  );

  testWidgets('Scan, Type and Doctor sit on one row in a bar at the bottom', (tester) async {
    await addMany(3);
    await pumpAnna(tester);

    expect(inBar('Scan box'), findsOneWidget);
    expect(inBar('Type it in'), findsOneWidget);
    expect(inBar('Show the doctor'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(bar()).dy, screen.height);
    expect(tester.getSize(bar()).width, screen.width);

    final scan = button(tester, 'Scan box');
    final type = button(tester, 'Type it in');
    final doctor = button(tester, 'Show the doctor');
    expect([type.top, doctor.top], everyElement(scan.top), reason: 'on one row');
    expect(scan.right, lessThanOrEqualTo(type.left), reason: 'Scan first');
    expect(type.right, lessThan(doctor.left), reason: 'Doctor last');
  });

  testWidgets('the buttons are icons only, so every language fits', (tester) async {
    await pumpAnna(tester);
    expect(find.descendant(of: bar(), matching: find.byType(Text)), findsNothing);
    for (final icon in [
      Icons.document_scanner_outlined,
      Icons.edit_outlined,
      Icons.medical_information_outlined,
    ]) {
      expect(find.descendant(of: bar(), matching: find.byIcon(icon)), findsOneWidget);
    }
  });

  testWidgets('compact, but every button is at least 48 x 48', (tester) async {
    await pumpAnna(tester);
    for (final name in ['Scan box', 'Type it in', 'Show the doctor']) {
      final r = button(tester, name);
      expect(r.height, inInclusiveRange(48, 52), reason: name);
      expect(r.width, greaterThanOrEqualTo(48), reason: name);
    }
  });

  testWidgets('the group is centred and not edge to edge', (tester) async {
    await pumpAnna(tester);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final left = button(tester, 'Scan box').left;
    final right = screen.width - button(tester, 'Show the doctor').right;
    expect(left, greaterThan(32));
    expect((left - right).abs(), lessThan(1), reason: 'centred');
  });

  testWidgets('Scan and Type are joined; Doctor stands apart and looks different', (tester) async {
    await pumpAnna(tester);
    final scan = button(tester, 'Scan box');
    final type = button(tester, 'Type it in');
    final doctor = button(tester, 'Show the doctor');
    expect(type.left - scan.right, lessThanOrEqualTo(2), reason: 'joined');
    expect(doctor.left - type.right, greaterThanOrEqualTo(8), reason: 'apart');
    final doctorButton = tester.widget(
      find.descendant(
        of: inBar('Show the doctor'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(doctorButton, isA<OutlinedButton>());
  });

  testWidgets('a screen reader hears each button by name', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAnna(tester);
    for (final name in ['Scan box', 'Type it in', 'Show the doctor']) {
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
    handle.dispose();
  });

  testWidgets('the doctor button no longer sits above the list', (tester) async {
    await addMany(2);
    await pumpAnna(tester);
    expect(find.text('Show the doctor'), findsNothing);
    expect(find.byTooltip('Show the doctor'), findsOneWidget);
  });

  testWidgets('the bar has no line or solid band: the list fades out behind it', (tester) async {
    await addMany(20);
    await pumpAnna(tester);
    final box = tester.widget<DecoratedBox>(bar());
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.color, isNull);
    final fade = decoration.gradient! as LinearGradient;
    expect(fade.colors.first.a, 0, reason: 'clear at the top');
    expect(fade.colors.last.a, 1, reason: 'solid behind the buttons');
    // The list runs under the bar.
    final scaffold = tester.widget<Scaffold>(
      find.ancestor(of: bar(), matching: find.byType(Scaffold)),
    );
    expect(scaffold.extendBody, isTrue);
  });

  testWidgets('the bar stays put while the list scrolls', (tester) async {
    await addMany(20);
    await pumpAnna(tester);
    final before = tester.getRect(bar());
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.getRect(bar()), before);
    expect(inBar('Scan box'), findsOneWidget);
  });

  testWidgets('the last medicine scrolls clear of the bar', (tester) async {
    await addMany(20);
    await pumpAnna(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
    await tester.pumpAndSettle();
    final last = find.text('Medicine 20');
    expect(last, findsOneWidget);
    expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(tester.getTopLeft(bar()).dy));
  });

  testWidgets('the buttons still work from the bar', (tester) async {
    await pumpAnna(tester);
    await tester.tap(inBar('Type it in'));
    await tester.pumpAndSettle();
    expect(find.text('Add medicine'), findsOneWidget);
  });

  testWidgets('the empty list points at the scan icon, not a word that is gone', (tester) async {
    await pumpAnna(tester);
    expect(find.textContaining('Tap Scan box'), findsNothing);
    expect(find.textContaining('scan button'), findsOneWidget);
  });

  testWidgets('the doctor page has no bar', (tester) async {
    await addMany(2);
    await pumpAnna(tester);
    await tester.tap(find.byTooltip('Show the doctor'));
    await tester.pumpAndSettle();
    expect(bar(), findsNothing);
  });
}
