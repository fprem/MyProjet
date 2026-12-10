import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  late List<bool> keepOn;
  late List<List<String>> orientations;

  setUp(() async {
    repo = await memoryRepository();
    anna = await repo.createProfile('Anna');
    keepOn = [];
    orientations = [];
  });

  Future<void> addDay() async {
    await repo.addMedicine(
      anna.id,
      name: 'Eutirox',
      strength: '50 mcg',
      quantity: 50,
      unit: 'compresse',
      tags: [MedicineTags.morning],
    );
    await repo.addMedicine(
      anna.id,
      name: 'Amoxicillina',
      strength: '875 mg',
      tags: [MedicineTags.morning, MedicineTags.evening],
    );
    await repo.addMedicine(anna.id, name: 'Cardioaspirina', tags: [MedicineTags.noon]);
    await repo.addMedicine(anna.id, name: 'Tachipirina', tags: ['When needed']);
    await repo.addMedicine(anna.id, name: 'Vitamina D');
    final stopped = await repo.addMedicine(
      anna.id,
      name: 'Augmentin',
      tags: [MedicineTags.evening],
    );
    await repo.setArchived(stopped.id, true);
  }

  Future<void> pumpAnna(
    WidgetTester tester, {
    Locale? locale,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('medicine_archive/screen'), (
      call,
    ) async {
      if (call.method == 'keepOn') keepOn.add(call.arguments as bool);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add([for (final o in call.arguments as List) o as String]);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(const MethodChannel('medicine_archive/screen'), null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      MedicineArchiveApp(
        repository: repo,
        scanner: FakeScanner(const LabelResult.empty()),
        takePhoto: () async => null,
        locale: locale,
        themeMode: themeMode,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anna'));
    await tester.pumpAndSettle();
  }

  Future<void> openDoctor(WidgetTester tester, {String label = 'Show the doctor'}) async {
    await tester.tap(find.byTooltip(label));
    await tester.pumpAndSettle();
  }

  Finder page() => find.byKey(const ValueKey('doctor-page'));
  Finder onPage(String text) => find.descendant(of: page(), matching: find.text(text));

  testWidgets('a profile has a Show the doctor button in the footer', (tester) async {
    await addDay();
    await pumpAnna(tester);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('action-bar')),
        matching: find.byTooltip('Show the doctor'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the page shows the name, the date and what is being taken', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);

    expect(onPage('Anna'), findsOneWidget);
    final today = DateFormat.yMMMMd('en').format(DateTime.now());
    expect(onPage('Medicines taken · $today'), findsOneWidget);
    expect(onPage('Eutirox'), findsOneWidget);
    // The strength and how many each time, not the pack size.
    expect(onPage('50 mcg · 1 each time'), findsOneWidget);
    expect(onPage('50 mcg · 50 compresse'), findsNothing);
    expect(onPage('Cardioaspirina'), findsOneWidget);
    expect(onPage('Vitamina D'), findsOneWidget);
    // Stopped medicines are not shown.
    expect(onPage('Augmentin'), findsNothing);
  });

  testWidgets('it is grouped by the day, then own tags, then the rest', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);

    double y(String text) => tester.getTopLeft(onPage(text).first).dy;
    final order = ['Morning', 'Noon', 'Evening', 'When needed', 'No tag'];
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i - 1]), lessThan(y(order[i])), reason: '${order[i - 1]} before ${order[i]}');
    }
    // Taken twice a day: in both its times.
    expect(onPage('Amoxicillina'), findsNWidgets(2));
    expect(y('Morning'), lessThan(tester.getTopLeft(onPage('Amoxicillina').first).dy));
  });

  testWidgets('names are large enough to read across a desk', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);
    final name = tester.widget<Text>(onPage('Eutirox'));
    final size =
        name.style?.fontSize ??
        DefaultTextStyle.of(tester.element(onPage('Eutirox'))).style.fontSize!;
    expect(size, greaterThanOrEqualTo(26));
  });

  testWidgets('it is read only: no options, no adding, no editing', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);
    expect(find.descendant(of: page(), matching: find.byIcon(Icons.more_vert)), findsNothing);
    expect(find.byTooltip('Scan box'), findsNothing);
    await tester.tap(onPage('Eutirox'));
    await tester.pumpAndSettle();
    expect(find.text('Edit medicine'), findsNothing);
    expect(page(), findsOneWidget);
  });

  testWidgets('the screen stays on while the page is open', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);
    expect(keepOn, [true]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(keepOn, [true, false]);
    expect(page(), findsNothing);
  });

  testWidgets('it turns sideways on request, and back upright on leaving', (tester) async {
    await addDay();
    await pumpAnna(tester);
    await openDoctor(tester);
    await tester.tap(find.byTooltip('Turn sideways'));
    await tester.pumpAndSettle();
    expect(orientations.last, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    expect(find.byTooltip('Turn upright'), findsOneWidget);

    await tester.tap(find.byTooltip('Turn upright'));
    await tester.pumpAndSettle();
    expect(orientations.last, ['DeviceOrientation.portraitUp']);

    await tester.tap(find.byTooltip('Turn sideways'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    // Leaving lets the phone turn freely again.
    expect(orientations.last, isEmpty);
  });

  testWidgets('with nothing being taken, it says so', (tester) async {
    await pumpAnna(tester);
    await openDoctor(tester);
    expect(onPage('Anna is not taking any medicines.'), findsOneWidget);
  });

  testWidgets('in Italian', (tester) async {
    await addDay();
    await pumpAnna(tester, locale: const Locale('it'));
    await openDoctor(tester, label: 'Mostra al medico');
    final today = DateFormat.yMMMMd('it').format(DateTime.now());
    expect(onPage('Farmaci in uso · $today'), findsOneWidget);
    expect(onPage('Mattina'), findsOneWidget);
    expect(find.byTooltip('Ruota in orizzontale'), findsOneWidget);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('meets Android guidelines, ${mode.name}', (tester) async {
      final handle = tester.ensureSemantics();
      await addDay();
      await pumpAnna(tester, themeMode: mode);
      await openDoctor(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}
