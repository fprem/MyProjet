import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medicine_archive/app.dart';
import 'package:medicine_archive/data/archive_repository.dart';
import 'package:medicine_archive/data/tags.dart';
import 'package:medicine_archive/scan/label_parser.dart';
import 'package:medicine_archive/ui/brand.dart';

import 'fakes.dart';

void main() {
  late ArchiveRepository repo;
  late Profile anna;

  setUp(() async {
    repo = await memoryRepository();
    anna = await repo.createProfile('Anna');
    await repo.addMedicine(anna.id, name: 'Eutirox', tags: [MedicineTags.morning]);
    await repo.addMedicine(
      anna.id,
      name: 'Amoxicillina',
      tags: [MedicineTags.morning, MedicineTags.evening],
    );
    await repo.addMedicine(anna.id, name: 'Cardioaspirina', tags: [MedicineTags.noon]);
    await repo.addMedicine(anna.id, name: 'Delorazepam', tags: [MedicineTags.evening]);
    await repo.addMedicine(anna.id, name: 'Tachipirina', tags: ['When needed']);
  });

  Future<void> pumpAnna(WidgetTester tester, {ThemeMode themeMode = ThemeMode.light}) async {
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty()),
        takePhoto: () async => null,
        themeMode: themeMode,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();
  }

  Finder section(String? tag) => find.byKey(ValueKey('section-${tag ?? 'none'}'));
  Finder header(String? tag) => find.byKey(ValueKey('header-${tag ?? 'none'}'));
  Finder inSection(String? tag, String text) =>
      find.descendant(of: section(tag), matching: find.text(text));

  Future<void> toggle(WidgetTester tester, String? tag) async {
    await tester.tap(header(tag));
    await tester.pumpAndSettle();
  }

  testWidgets('every section starts open, with a header row you can tap', (tester) async {
    await pumpAnna(tester);
    for (final tag in [
      MedicineTags.morning,
      MedicineTags.noon,
      MedicineTags.evening,
      'When needed',
    ]) {
      expect(header(tag), findsOneWidget);
    }
    expect(inSection(MedicineTags.morning, 'Eutirox'), findsOneWidget);
    expect(inSection(MedicineTags.evening, 'Delorazepam'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less_rounded), findsNWidgets(4));
  });

  testWidgets('tapping a header folds its medicines away, and again opens them', (tester) async {
    await pumpAnna(tester);
    await toggle(tester, MedicineTags.morning);

    expect(inSection(MedicineTags.morning, 'Eutirox'), findsNothing);
    expect(inSection(MedicineTags.morning, 'Amoxicillina'), findsNothing);
    // The header stays, with its count, and the other sections are untouched.
    expect(
      find.descendant(of: header(MedicineTags.morning), matching: find.text('2')),
      findsOneWidget,
    );
    expect(inSection(MedicineTags.evening, 'Amoxicillina'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);
    expect(repo.foldedSections(anna.id), {MedicineTags.morning});

    await toggle(tester, MedicineTags.morning);
    expect(inSection(MedicineTags.morning, 'Eutirox'), findsOneWidget);
    expect(repo.foldedSections(anna.id), isEmpty);
  });

  testWidgets('a folded section stays folded when the profile is opened again', (tester) async {
    await repo.setSectionFolded(anna.id, MedicineTags.noon, true);
    await pumpAnna(tester);
    expect(header(MedicineTags.noon), findsOneWidget);
    expect(find.text('Cardioaspirina'), findsNothing);
  });

  testWidgets('a medicine dragged onto a folded header joins that section', (tester) async {
    await repo.setSectionFolded(anna.id, MedicineTags.noon, true);
    await pumpAnna(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(inSection(MedicineTags.evening, 'Delorazepam')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveTo(tester.getCenter(header(MedicineTags.noon)) + const Offset(0, 4));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(header(MedicineTags.noon)));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final moved = repo.medicinesOf(anna.id).firstWhere((m) => m.name == 'Delorazepam');
    expect(moved.tags, [MedicineTags.noon]);
    expect(
      find.descendant(of: header(MedicineTags.noon), matching: find.text('2')),
      findsOneWidget,
    );
  });

  testWidgets('TalkBack hears a button with its name, count and open state', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAnna(tester);
    expect(
      tester.getSemantics(header(MedicineTags.morning)),
      matchesSemantics(
        label: 'Morning, 2',
        isButton: true,
        isHeader: true,
        hasExpandedState: true,
        isExpanded: true,
        hasTapAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await toggle(tester, MedicineTags.morning);
    expect(
      tester.getSemantics(header(MedicineTags.morning)),
      matchesSemantics(
        label: 'Morning, 2',
        isButton: true,
        isHeader: true,
        hasExpandedState: true,
        isExpanded: false,
        hasTapAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('each time of day has its own colour, on the icon and the line', (tester) async {
    await pumpAnna(tester);
    final colours = {
      for (final tag in [MedicineTags.morning, MedicineTags.noon, MedicineTags.evening])
        tag: Brand.sectionColours(tag, Brightness.light),
    };
    expect(colours.values.map((c) => c.tint).toSet(), hasLength(3));
    for (final MapEntry(key: tag, value: c) in colours.entries) {
      final line = tester.widget<DecoratedBox>(find.byKey(ValueKey('line-$tag')));
      final border = (line.decoration as BoxDecoration).border as Border;
      expect(border.left.color, c.ink);
      final tile = tester.widget<DecoratedBox>(find.byKey(ValueKey('icon-$tag')));
      expect((tile.decoration as BoxDecoration).color, c.tint);
    }
  });

  testWidgets('the section colours keep text readable in both themes', (tester) async {
    for (final b in Brightness.values) {
      for (final tag in [...MedicineTags.fixed, 'When needed', null]) {
        final c = Brand.sectionColours(tag, b);
        final l1 = c.tint.computeLuminance(), l2 = c.ink.computeLuminance();
        final ratio = (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: '$tag in ${b.name}');
      }
    }
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('folded and open sections meet Android guidelines, ${mode.name}', (tester) async {
      final handle = tester.ensureSemantics();
      await repo.setSectionFolded(anna.id, MedicineTags.noon, true);
      await pumpAnna(tester, themeMode: mode);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}

double max(double a, double b) => a > b ? a : b;
double min(double a, double b) => a < b ? a : b;
