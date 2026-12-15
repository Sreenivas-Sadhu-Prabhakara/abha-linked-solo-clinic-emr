import 'dart:convert';

import 'package:clinicbook/domain/prescription.dart';
import 'package:clinicbook/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

/// The dispensing fields — drug, strength, dose, duration — are what a
/// pharmacist acts on. These tests exist to prove that those four survive
/// storage **character for character**, and that a line missing one of them
/// cannot be created at all.
void main() {
  PrescribedDrug amoxicillin() => PrescribedDrug(
    drug: 'Amoxicillin',
    strength: '500 mg',
    dose: '1 capsule',
    frequency: 'three times a day',
    duration: '5 days',
    form: 'capsule',
    route: 'oral',
    instructions: 'after food',
  );

  group('a dispensable line is required', () {
    test('a complete line is accepted', () {
      expect(
        PrescribedDrug.problemWith(
          drug: 'Amoxicillin',
          strength: '500 mg',
          dose: '1 capsule',
          frequency: 'TDS',
          duration: '5 days',
        ),
        isNull,
      );
    });

    const cases = <({String field, DrugProblem problem})>[
      (field: 'drug', problem: DrugProblem.drugMissing),
      (field: 'strength', problem: DrugProblem.strengthMissing),
      (field: 'dose', problem: DrugProblem.doseMissing),
      (field: 'frequency', problem: DrugProblem.frequencyMissing),
      (field: 'duration', problem: DrugProblem.durationMissing),
    ];

    for (final c in cases) {
      test('a blank ${c.field} is refused', () {
        expect(
          PrescribedDrug.problemWith(
            drug: c.field == 'drug' ? '  ' : 'Amoxicillin',
            strength: c.field == 'strength' ? '  ' : '500 mg',
            dose: c.field == 'dose' ? '  ' : '1 capsule',
            frequency: c.field == 'frequency' ? '  ' : 'TDS',
            duration: c.field == 'duration' ? '  ' : '5 days',
          ),
          c.problem,
        );
      });
    }

    test('the constructor throws rather than storing an incomplete line', () {
      expect(
        () => PrescribedDrug(
          drug: 'Amoxicillin',
          strength: '500 mg',
          dose: '',
          frequency: 'TDS',
          duration: '5 days',
        ),
        throwsArgumentError,
      );
    });
  });

  group('strength shape', () {
    const accepted = <String>[
      '500 mg',
      '500mg',
      '0.5 mg',
      '2.5mg',
      '5 mg/5 ml',
      '40 mg/ml',
      '1000 IU',
      '0.05 %',
      '1 g',
      '12.5 mcg',
    ];
    for (final s in accepted) {
      test('"$s" is accepted', () {
        expect(
          PrescribedDrug.problemWith(
            drug: 'X',
            strength: s,
            dose: '1',
            frequency: 'OD',
            duration: '1 day',
          ),
          isNull,
        );
      });
    }

    const rejected = <String>['mg', '500', 'as directed', 'five hundred mg'];
    for (final s in rejected) {
      test('"$s" is refused as a strength', () {
        expect(
          PrescribedDrug.problemWith(
            drug: 'X',
            strength: s,
            dose: '1',
            frequency: 'OD',
            duration: '1 day',
          ),
          anyOf(DrugProblem.strengthShape, DrugProblem.strengthMissing),
        );
      });
    }

    test('a decimal strength is kept as text, never as a number', () {
      final drug = PrescribedDrug(
        drug: 'Digoxin',
        strength: '0.0625 mg',
        dose: '1 tablet',
        frequency: 'OD',
        duration: 'continue',
      );
      // The exact characters, not 6.25e-2 and not 0.063.
      expect(drug.strength, '0.0625 mg');
      expect(jsonDecode(jsonEncode(drug.toJson()))['strength'], '0.0625 mg');
    });
  });

  group('the dispensing fields round-trip exactly', () {
    test('through JSON encode and decode', () {
      final drug = amoxicillin();
      final back = PrescribedDrug.fromJson(
        jsonDecode(jsonEncode(drug.toJson())),
      )!;

      expect(back.drug, 'Amoxicillin');
      expect(back.strength, '500 mg');
      expect(back.dose, '1 capsule');
      expect(back.duration, '5 days');
      expect(back.dispensingFingerprint, drug.dispensingFingerprint);
      expect(back, drug);
    });

    test('for values that are easy to mangle', () {
      const tricky = <({String strength, String dose, String duration})>[
        (strength: '0.5 mg', dose: '0.5 ml', duration: '1 day'),
        (strength: '5 mg/5 ml', dose: '2.5 ml', duration: '7 days'),
        (strength: '1,000 IU', dose: '1 drop', duration: '14 days'),
        (strength: '100 µg', dose: '2 puffs', duration: 'as needed'),
        (strength: '1 g', dose: '1/2 tablet', duration: '3 days'),
      ];

      for (final t in tricky) {
        final drug = PrescribedDrug(
          drug: 'Test drug',
          strength: t.strength,
          dose: t.dose,
          frequency: 'BD',
          duration: t.duration,
        );
        final back = PrescribedDrug.fromJson(
          jsonDecode(jsonEncode(drug.toJson())),
        );
        expect(
          back?.dispensingFingerprint,
          drug.dispensingFingerprint,
          reason: 'strength "${t.strength}" must survive a round trip',
        );
        expect(back?.strength, t.strength);
        expect(back?.dose, t.dose);
        expect(back?.duration, t.duration);
      }
    });

    test('inside a whole prescription record', () {
      final rx = Prescription(
        id: 'r1',
        patientId: 'p1',
        encounterAt: DateTime(2026, 5, 2, 9),
        recordedAt: DateTime(2026, 5, 2, 9, 30),
        authorName: 'Dr A',
        drugs: <PrescribedDrug>[
          amoxicillin(),
          PrescribedDrug(
            drug: 'Paracetamol',
            strength: '250 mg/5 ml',
            dose: '7.5 ml',
            frequency: 'every 6 hours if fever',
            duration: '3 days',
          ),
        ],
        notes: 'review if fever persists',
      );

      final back =
          ClinicalRecord.fromJson(jsonDecode(jsonEncode(rx.toJson())))
              as Prescription;

      expect(back.drugs, hasLength(2));
      expect(back.dispensingFingerprints, rx.dispensingFingerprints);
      expect(back.drugs[1].dose, '7.5 ml');
      expect(back.drugs[1].strength, '250 mg/5 ml');
      expect(back.notes, 'review if fever persists');
      expect(back.isComplete, isTrue);
      // Order matters on a prescription: it is read top to bottom.
      expect(back.drugs.first.drug, 'Amoxicillin');
    });

    test('whitespace around a field is removed once, then never again', () {
      final drug = PrescribedDrug(
        drug: '  Amoxicillin  ',
        strength: ' 500 mg ',
        dose: ' 1 capsule ',
        frequency: ' TDS ',
        duration: ' 5 days ',
      );
      expect(drug.drug, 'Amoxicillin');
      final back = PrescribedDrug.fromJson(
        jsonDecode(jsonEncode(drug.toJson())),
      )!;
      expect(back.dispensingFingerprint, drug.dispensingFingerprint);
    });
  });

  group('an unreadable stored line is reported, never hidden', () {
    test('a broken line is dropped and counted', () {
      final stored = <String, dynamic>{
        'id': 'r1',
        'kind': 'rx',
        'patientId': 'p1',
        'encounterAt': '2026-05-02T09:00:00.000',
        'recordedAt': '2026-05-02T09:30:00.000',
        'authorName': 'Dr A',
        'drugs': <Map<String, dynamic>>[
          amoxicillin().toJson(),
          <String, dynamic>{'drug': 'Mystery', 'strength': '500 mg'},
        ],
      };
      final back = ClinicalRecord.fromJson(stored)! as Prescription;

      expect(back.drugs, hasLength(1));
      expect(back.unreadableDrugLines, 1);
      expect(back.isComplete, isFalse);
    });

    test('the count survives the next save', () {
      final stored = <String, dynamic>{
        'id': 'r1',
        'kind': 'rx',
        'patientId': 'p1',
        'encounterAt': '2026-05-02T09:00:00.000',
        'recordedAt': '2026-05-02T09:30:00.000',
        'authorName': 'Dr A',
        'drugs': <Map<String, dynamic>>[
          amoxicillin().toJson(),
          <String, dynamic>{'drug': 'Mystery'},
        ],
      };
      final once = ClinicalRecord.fromJson(stored)! as Prescription;
      final twice =
          ClinicalRecord.fromJson(jsonDecode(jsonEncode(once.toJson())))!
              as Prescription;
      expect(twice.unreadableDrugLines, 1);
      expect(twice.isComplete, isFalse);
    });

    test('a prescription with nothing dispensable left is not a record', () {
      final stored = <String, dynamic>{
        'id': 'r1',
        'kind': 'rx',
        'patientId': 'p1',
        'recordedAt': '2026-05-02T09:30:00.000',
        'drugs': <Map<String, dynamic>>[
          <String, dynamic>{'drug': 'Mystery'},
        ],
      };
      expect(ClinicalRecord.fromJson(stored), isNull);
    });

    test('an empty prescription cannot be constructed', () {
      expect(
        () => Prescription(
          id: 'r1',
          patientId: 'p1',
          encounterAt: DateTime(2026, 5, 2),
          recordedAt: DateTime(2026, 5, 2),
          authorName: 'Dr A',
          drugs: const <PrescribedDrug>[],
        ),
        throwsArgumentError,
      );
    });
  });

  test('the printed line names every dispensing field', () {
    final line = amoxicillin().asLine;
    expect(line, contains('Amoxicillin'));
    expect(line, contains('500 mg'));
    expect(line, contains('1 capsule'));
    expect(line, contains('for 5 days'));
  });

  test('the drug list on a record cannot be modified in place', () {
    final rx = Prescription(
      id: 'r1',
      patientId: 'p1',
      encounterAt: DateTime(2026, 5, 2),
      recordedAt: DateTime(2026, 5, 2),
      authorName: 'Dr A',
      drugs: <PrescribedDrug>[amoxicillin()],
    );
    expect(() => rx.drugs.clear(), throwsUnsupportedError);
  });
}
