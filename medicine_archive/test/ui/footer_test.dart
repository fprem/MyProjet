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
  Finder inBar(String text) => find.descendant(of: bar(), matching: find.text(text));

  testWidgets('Scan box and Type it in sit side by side in a bar at the bottom', (tester) async {
    await addMany(3);
    await pumpAnna(tester);

    expect(inBar('Scan box'), findsOneWidget);
    expect(inBar('Type it in'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(bar()).dy, screen.height);
    expect(tester.getSize(bar()).width, screen.width);

    Rect button(String text) => tester.getRect(
      find.ancestor(
        of: inBar(text),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    final scan = button('Scan box'), type = button('Type it in');
    expect(scan.top, type.top, reason: 'on one row');
    expect(scan.right, lessThan(type.left), reason: 'Scan box first');
    expect((scan.width - type.width).abs(), lessThan(1), reason: 'same width');
    expect(scan.height, greaterThanOrEqualTo(48));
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

  testWidgets('the doctor page has no bar', (tester) async {
    await addMany(2);
    await pumpAnna(tester);
    await tester.tap(find.text('Show the doctor'));
    await tester.pumpAndSettle();
    expect(bar(), findsNothing);
  });
}
