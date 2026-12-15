import 'dart:convert';

import 'package:clinicbook/domain/abha.dart';
import 'package:clinicbook/domain/chart.dart';
import 'package:clinicbook/domain/disclosure.dart';
import 'package:clinicbook/domain/patient.dart';
import 'package:clinicbook/domain/prescription.dart';
import 'package:clinicbook/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Patient patient(String id, String name, {AbhaLink? abha}) => Patient(
    id: id,
    name: name,
    sex: Sex.female,
    age: Age.stated(34, on: DateTime(2026)),
    abha: abha,
    registeredAt: DateTime(2026, 1, 1),
  );

  VisitNote note(
    String id,
    String patientId, {
    DateTime? encounterAt,
    String? amends,
    String reason = '',
  }) => VisitNote(
    id: id,
    patientId: patientId,
    encounterAt: encounterAt ?? DateTime(2026, 5, 2, 9),
    recordedAt: (encounterAt ?? DateTime(2026, 5, 2, 9)).add(
      const Duration(minutes: 30),
    ),
    authorName: 'Dr A',
    amends: amends,
    amendmentReason: reason,
    diagnosis: 'Viral fever',
  );

  Chart twoPatients() => Chart.empty
      .withPatient(patient('p1', 'Lakshmi Devi'))
      .withPatient(patient('p2', 'Ramesh Kumar'));

  group('records and patients together', () {
    test('a record for an unknown patient is refused', () {
      expect(
        () => Chart.empty.withRecord(note('v1', 'p1')),
        throwsStateError,
      );
      expect(
        Chart.empty.refusalFor(note('v1', 'p1')),
        RecordRefusal.unknownPatient,
      );
    });

    test('correcting demographics leaves the records alone', () {
      final chart = twoPatients().withRecord(note('v1', 'p1'));
      final fixed = chart.withPatient(
        chart.patientById('p1')!.copyWith(name: 'Lakshmi Devee'),
      );
      expect(fixed.patientById('p1')!.name, 'Lakshmi Devee');
      expect(fixed.records.length, 1);
      expect(fixed.records.byId('v1')!.patientId, 'p1');
    });

    test('there is no way to remove a patient or a record', () {
      // The only erasure is deleting the whole store, which lives in the data
      // layer and which the doctor confirms. See `records_test.dart` for the
      // append-only rules and `domain_purity_test.dart` for the source guard.
      final chart = twoPatients().withRecord(note('v1', 'p1'));
      expect(chart.records.length, 1);
      expect(chart.patients, hasLength(2));
    });
  });

  group('ABHA uniqueness', () {
    test('finds the patient already holding a number', () {
      final number = AbhaNumber.parse('12345678901234')!;
      final chart = twoPatients().withPatient(
        patient(
          'p3',
          'Already Linked',
          abha: AbhaLink(
            number: number,
            source: AbhaSource.typedFromCard,
            recordedAt: DateTime(2026, 1, 2),
          ),
        ),
      );
      expect(chart.patientWithAbhaNumber(number)?.id, 'p3');
      expect(
        chart.patientWithAbhaNumber(AbhaNumber.parse('99999999999999')!),
        isNull,
      );
    });
  });

  group('search ordering', () {
    test('most recently seen first, then by name', () {
      final chart = twoPatients()
          .withPatient(patient('p3', 'Anita Rao'))
          .withRecord(note('v1', 'p1', encounterAt: DateTime(2026, 5, 1, 9)))
          .withRecord(note('v2', 'p2', encounterAt: DateTime(2026, 5, 3, 9)));
      final results = chart.search('');
      expect(
        results.map((r) => r.patient.id),
        // p2 seen 3 May, p1 seen 1 May, p3 never seen.
        <String>['p2', 'p1', 'p3'],
      );
      expect(results.first.recordCount, 1);
      expect(results.last.recordCount, 0);
      expect(results.last.lastSeen, isNull);
    });

    test('counts amendments separately from standing records', () {
      final chart = twoPatients()
          .withRecord(note('v1', 'p1'))
          .withRecord(
            note(
              'v2',
              'p1',
              amends: 'v1',
              reason: 'corrected',
              encounterAt: DateTime(2026, 5, 4, 9),
            ),
          );
      final summary = chart.search('Lakshmi').single;
      expect(summary.recordCount, 1); // only the version that stands
      expect(summary.amendmentCount, 1);
    });

    test('a query narrows the list', () {
      final chart = twoPatients();
      expect(chart.search('ramesh').single.patient.id, 'p2');
      expect(chart.search('nobody'), isEmpty);
    });
  });

  group('the day list', () {
    test('holds only records whose visit date is that day', () {
      final chart = twoPatients()
          .withRecord(note('v1', 'p1', encounterAt: DateTime(2026, 5, 2, 9)))
          .withRecord(note('v2', 'p2', encounterAt: DateTime(2026, 5, 2, 15)))
          .withRecord(note('v3', 'p1', encounterAt: DateTime(2026, 5, 3, 9)));
      expect(chart.recordsOn(DateTime(2026, 5, 2)), hasLength(2));
      expect(chart.recordsOn(DateTime(2026, 5, 3)), hasLength(1));
      expect(chart.recordsOn(DateTime(2026, 5, 4)), isEmpty);
    });
  });

  group('the disclosure register', () {
    test('is append-only and newest first', () {
      var chart = twoPatients();
      for (var i = 1; i <= 2; i++) {
        chart = chart.withDisclosure(
          Disclosure(
            id: 'd$i',
            patientId: 'p1',
            recipient: 'Recipient $i',
            channel: DisclosureChannel.printed,
            recordedAt: DateTime(2026, 5, i + 1),
            recordIds: const <String>['v1'],
          ),
        );
      }
      expect(
        chart.disclosuresFor('p1').map((d) => d.id),
        <String>['d2', 'd1'],
      );
      expect(chart.disclosuresFor('p2'), isEmpty);
    });

    test('an entry for an unknown patient is refused', () {
      expect(
        () => Chart.empty.withDisclosure(
          Disclosure(
            id: 'd1',
            patientId: 'ghost',
            recipient: 'Someone',
            channel: DisclosureChannel.printed,
            recordedAt: DateTime(2026, 5, 2),
            recordIds: const <String>[],
          ),
        ),
        throwsStateError,
      );
    });

    test('an entry with no recipient cannot be made', () {
      expect(
        () => Disclosure(
          id: 'd1',
          patientId: 'p1',
          recipient: '  ',
          channel: DisclosureChannel.printed,
          recordedAt: DateTime(2026, 5, 2),
          recordIds: const <String>[],
        ),
        throwsArgumentError,
      );
    });

    test('an unticked "patient told" reads as not recorded, never consent', () {
      final entry = Disclosure(
        id: 'd1',
        patientId: 'p1',
        recipient: 'Dr Rao',
        channel: DisclosureChannel.readAloud,
        recordedAt: DateTime(2026, 5, 2),
        recordIds: const <String>['v1'],
      );
      expect(entry.patientWasTold, isFalse);
      expect(entry.patientToldLabel, 'Not recorded');
      expect(entry.patientToldLabel.toLowerCase(), isNot(contains('consent')));
      expect(
        entry.toJson()['mechanism'],
        contains('not an ABDM consent artefact'),
      );
    });
  });

  group('storage', () {
    test('a whole chart round-trips', () {
      final chart = twoPatients()
          .copyWith(
            profile: const ClinicProfile(
              doctorName: 'Dr A Sharma',
              clinicName: 'Sharma Clinic',
              registrationNumber: 'KMC-12345',
            ),
          )
          .withRecord(note('v1', 'p1'))
          .withRecord(
            note(
              'v2',
              'p1',
              amends: 'v1',
              reason: 'report came back',
              encounterAt: DateTime(2026, 5, 4, 9),
            ),
          )
          .withRecord(
            Prescription(
              id: 'r1',
              patientId: 'p2',
              encounterAt: DateTime(2026, 5, 2, 10),
              recordedAt: DateTime(2026, 5, 2, 10, 15),
              authorName: 'Dr A Sharma',
              drugs: <PrescribedDrug>[
                PrescribedDrug(
                  drug: 'Amoxicillin',
                  strength: '500 mg',
                  dose: '1 capsule',
                  frequency: 'TDS',
                  duration: '5 days',
                ),
              ],
            ),
          )
          .withDisclosure(
            Disclosure(
              id: 'd1',
              patientId: 'p1',
              recipient: 'the patient',
              channel: DisclosureChannel.printed,
              recordedAt: DateTime(2026, 5, 4, 10),
              recordIds: const <String>['v2'],
              purpose: 'patient asked for a copy',
            ),
          );

      final read = Chart.fromJson(jsonDecode(jsonEncode(chart.toJson())));
      expect(read.droppedPatients, 0);
      expect(read.droppedRecords, 0);
      final back = read.chart;

      expect(back.patients, hasLength(2));
      expect(back.profile.doctorName, 'Dr A Sharma');
      expect(back.profile.registrationNumber, 'KMC-12345');
      expect(back.records.length, 3);
      expect(back.records.chainOf('v1').map((r) => r.id), <String>['v1', 'v2']);
      expect(back.records.isCurrent('v1'), isFalse);
      expect(
        (back.records.byId('r1')! as Prescription).drugs.single.strength,
        '500 mg',
      );
      expect(back.disclosures.single.purpose, 'patient asked for a copy');
    });

    test('the stored file states that ABDM is not connected', () {
      expect(
        Chart.empty.toJson()['abdm'],
        contains('not connected'),
      );
      expect(Chart.empty.toJson()['version'], Chart.formatVersion);
    });

    test('an unusable stored patient is dropped and counted', () {
      final read = Chart.fromJson(<String, dynamic>{
        'patients': <Object>[
          patient('p1', 'Kept').toJson(),
          <String, dynamic>{'name': 'No id'},
        ],
        'records': <Object>[],
      });
      expect(read.chart.patients, hasLength(1));
      expect(read.droppedPatients, 1);
    });

    test('a record whose patient is gone is dropped and counted', () {
      final read = Chart.fromJson(<String, dynamic>{
        'patients': <Object>[patient('p1', 'Kept').toJson()],
        'records': <Object>[
          note('v1', 'p1').toJson(),
          note('v2', 'ghost').toJson(),
        ],
      });
      expect(read.chart.records.length, 1);
      expect(read.droppedRecords, 1);
    });

    test('nonsense reads back as an empty chart, not a crash', () {
      final read = Chart.fromJson('not a chart');
      expect(read.chart.patients, isEmpty);
      expect(read.chart.records.isEmpty, isTrue);
    });
  });
}
