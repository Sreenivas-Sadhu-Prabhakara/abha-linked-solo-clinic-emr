import 'package:clinicbook/data/chart_repository.dart';
import 'package:clinicbook/data/chart_store.dart';
import 'package:clinicbook/domain/records.dart';
import 'package:clinicbook/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// These run the real widget tree over a chart held in memory, so they cover
/// the things that cannot be unit-tested: that the app says on screen what it
/// is not, that an amendment reaches the chart as a second record, and that
/// both versions are visible afterwards.
///
/// `ChartRepository.unavailable()` keeps the tests off the storage plugin; the
/// store, the screens and the record rules are the real ones.
Future<ChartStore> pumpApp(WidgetTester tester) async {
  // A tall test surface: these screens are long lists, and a lazily built
  // ListView only creates the rows near the viewport.
  tester.view.physicalSize = const Size(440, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final store = ChartStore(ChartRepository.unavailable());
  await tester.pumpWidget(ClinicBookApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> registerPatient(
  WidgetTester tester, {
  required String name,
}) async {
  await tester.tap(find.widgetWithText(FloatingActionButton, 'New patient'));
  await tester.pumpAndSettle();
  // By label, not by index: the home screen's search box is also a TextField
  // and sits earlier in the tree.
  await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
  await tester.pumpAndSettle();
  final register = find.widgetWithText(FilledButton, 'Register patient');
  await tester.ensureVisible(register);
  await tester.pumpAndSettle();
  await tester.tap(register);
  await tester.pumpAndSettle();
}

Future<void> writeNote(WidgetTester tester, {required String diagnosis}) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Visit note'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Diagnosis / assessment'),
    diagnosis,
  );
  await tester.pumpAndSettle();
  final save = find.widgetWithText(FilledButton, 'Save to the chart');
  await tester.ensureVisible(save);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the first screen says it is not connected to ABDM', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('ClinicBook'), findsOneWidget);
    expect(find.text('Not connected to ABDM'), findsOneWidget);
    expect(
      find.textContaining('not an ABDM-certified application'),
      findsOneWidget,
    );
    expect(find.text('No patients yet'), findsOneWidget);
  });

  testWidgets('a patient can be registered and found', (tester) async {
    final store = await pumpApp(tester);

    await registerPatient(tester, name: 'Lakshmi Devi');

    expect(store.chart.patients, hasLength(1));
    expect(store.chart.patients.single.name, 'Lakshmi Devi');
    expect(find.text('Lakshmi Devi'), findsOneWidget);

    // Age was not given, so the list says so rather than guessing.
    expect(find.textContaining('age not recorded'), findsOneWidget);
  });

  testWidgets('a visit note is written once and cannot then be edited', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await registerPatient(tester, name: 'Lakshmi Devi');

    await tester.tap(find.text('Lakshmi Devi'));
    await tester.pumpAndSettle();

    // The patient page warns before anything is written.
    expect(find.text('No ABHA recorded'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Visit note'));
    await tester.pumpAndSettle();

    expect(find.text('New visit note'), findsOneWidget);
    expect(find.textContaining('cannot be edited or deleted'), findsOneWidget);

    // An empty note cannot be saved.
    final save = find.widgetWithText(FilledButton, 'Save to the chart');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(
      find.text('A note needs at least a complaint, findings or a diagnosis.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'Diagnosis / assessment'),
      'Viral fever',
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(store.chart.records.isEmpty, isTrue);

    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(store.chart.records.length, 1);
    final written = store.chart.records.records.single;
    expect((written as VisitNote).diagnosis, 'Viral fever');
    expect(written.isAmendment, isFalse);
    // The visit date cannot be after the moment it was written down.
    expect(written.encounterAt.isAfter(written.recordedAt), isFalse);

    expect(find.text('Visit note'), findsWidgets);
    expect(find.text('Viral fever'), findsOneWidget);
    expect(find.text('Version 1 of 1'), findsNothing);
  });

  testWidgets('amending appends a second record and shows both versions', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await registerPatient(tester, name: 'Lakshmi Devi');
    await tester.tap(find.text('Lakshmi Devi'));
    await tester.pumpAndSettle();
    await writeNote(tester, diagnosis: 'Viral fever');

    // Open the record and amend it.
    await tester.tap(find.text('Viral fever'));
    await tester.pumpAndSettle();
    expect(find.text('One version. Nothing has been amended.'), findsOneWidget);

    final amend = find.widgetWithText(
      FilledButton,
      'Amend the current version',
    );
    await tester.ensureVisible(amend);
    await tester.tap(amend);
    await tester.pumpAndSettle();

    expect(find.text('Amend a visit note'), findsOneWidget);
    expect(find.text('This does not change the old note'), findsOneWidget);

    // An amendment without a reason cannot be saved.
    final save = find.widgetWithText(FilledButton, 'Save amended note');
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'Diagnosis / assessment'),
      'Dengue fever',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Why is this being amended?'),
      'NS1 positive',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    // Two records in the chart, not one changed one.
    expect(store.chart.records.length, 2);
    final log = store.chart.records;
    final original = log.records.first;
    final amendment = log.records.last;
    expect((original as VisitNote).diagnosis, 'Viral fever');
    expect((amendment as VisitNote).diagnosis, 'Dengue fever');
    expect(amendment.amends, original.id);
    expect(amendment.amendmentReason, 'NS1 positive');
    expect(log.isCurrent(original.id), isFalse);
    expect(log.isCurrent(amendment.id), isTrue);
    // The amendment cannot have been recorded before the original.
    expect(amendment.recordedAt.isBefore(original.recordedAt), isFalse);

    // Back on the record page: both versions, each labelled.
    await tester.tap(find.text('Dengue fever').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('2 versions, oldest first'), findsOneWidget);
    expect(find.textContaining('Version 1 of 2'), findsOneWidget);
    expect(find.textContaining('Version 2 of 2'), findsOneWidget);
    expect(find.textContaining('SUPERSEDED'), findsOneWidget);
    expect(find.textContaining('CURRENT'), findsOneWidget);
    expect(find.text('Amendment'), findsOneWidget);
    expect(find.textContaining('Reason: NS1 positive'), findsOneWidget);
    expect(find.text('Viral fever'), findsOneWidget);
  });

  testWidgets('an ABHA number is recorded and never called verified', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await registerPatient(tester, name: 'Lakshmi Devi');
    await tester.tap(find.text('Lakshmi Devi'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Record an ABHA number'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recorded, not verified'), findsOneWidget);
    expect(find.textContaining('applies no checksum'), findsOneWidget);
    // There is deliberately no way to ask for verification.
    expect(find.widgetWithText(FilledButton, 'Verify'), findsNothing);

    final save = find.widgetWithText(FilledButton, 'Record on this chart');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    // A short number is refused with a reason.
    await tester.enterText(
      find.widgetWithText(TextField, 'ABHA number'),
      '123',
    );
    await tester.pumpAndSettle();
    expect(find.text('An ABHA number is 14 digits.'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'ABHA number'),
      '12-3456-7890-1234',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(store.chart.patients.single.abha?.number?.digits, '12345678901234');
    expect(find.text('ABHA recorded — not verified'), findsOneWidget);
    expect(find.textContaining('12-3456-7890-1234'), findsOneWidget);
  });

  testWidgets('a copy to hand over says nothing was sent', (tester) async {
    await pumpApp(tester);
    await registerPatient(tester, name: 'Lakshmi Devi');
    await tester.tap(find.text('Lakshmi Devi'));
    await tester.pumpAndSettle();
    await writeNote(tester, diagnosis: 'Viral fever');

    final prepare = find.widgetWithText(
      OutlinedButton,
      'Prepare a copy to hand over',
    );
    await tester.ensureVisible(prepare);
    await tester.tap(prepare);
    await tester.pumpAndSettle();

    expect(find.text('Nothing is sent from here'), findsOneWidget);
    expect(find.textContaining('not an ABDM transfer'), findsOneWidget);
    expect(
      find.textContaining('no consent artefact is created'),
      findsOneWidget,
    );
    // No share-over-ABDM action exists anywhere on this screen.
    expect(find.textContaining('Share over ABDM'), findsNothing);
    expect(find.textContaining('Request consent'), findsNothing);
    expect(
      find.widgetWithText(FilledButton, 'Copy to clipboard'),
      findsOneWidget,
    );
  });

  testWidgets('settings state the limits and ABDM is not connected', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Not connected and not certified'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Not connected and not certified'), findsOneWidget);
    expect(find.text('What real ABDM integration would need'), findsOneWidget);
    expect(find.textContaining('Health Information Provider'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('What this app does not do'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('What this app does not do'), findsOneWidget);
    expect(find.textContaining('No clinical decision support'), findsOneWidget);
    expect(
      find.textContaining('Digital Personal Data Protection Act'),
      findsOneWidget,
    );
    // Until the DPDP main duties start, the law in force must be named too.
    expect(find.textContaining('section 43A'), findsOneWidget);
    expect(find.textContaining('13 May 2027'), findsOneWidget);
  });

  testWidgets('a device that cannot store anything says so', (tester) async {
    // The test repository is the unavailable one, so this banner is the real
    // behaviour of a device that refused the app its storage.
    await pumpApp(tester);
    expect(find.text('Nothing is being saved'), findsOneWidget);
    expect(
      find.textContaining('Do not use it for real patients'),
      findsOneWidget,
    );
  });
}
