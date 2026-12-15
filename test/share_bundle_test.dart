import 'package:clinicbook/domain/abha.dart';
import 'package:clinicbook/domain/chart.dart';
import 'package:clinicbook/domain/patient.dart';
import 'package:clinicbook/domain/prescription.dart';
import 'package:clinicbook/domain/records.dart';
import 'package:clinicbook/domain/share_bundle.dart';
import 'package:flutter_test/flutter_test.dart';

/// A handed-over copy is the only part of this app another clinician reads, so
/// these tests check two things above all: that the copy says plainly what it
/// is not, and that an amendment is visible in it.
void main() {
  final preparedAt = DateTime(2026, 5, 10, 11, 30);

  Chart buildChart() {
    final chart = Chart.empty
        .copyWith(
          profile: const ClinicProfile(
            doctorName: 'Dr A Sharma',
            clinicName: 'Sharma Clinic',
            registrationNumber: 'KMC-12345',
          ),
        )
        .withPatient(
          Patient(
            id: 'p1',
            name: 'Lakshmi Devi',
            sex: Sex.female,
            age: Age.stated(34, on: DateTime(2026, 1, 1)),
            phone: '98765 43210',
            abha: AbhaLink(
              number: AbhaNumber.parse('12345678901234'),
              address: AbhaAddress.parse('lakshmi@abdm'),
              source: AbhaSource.typedFromCard,
              recordedAt: DateTime(2026, 1, 2),
            ),
            registeredAt: DateTime(2026, 1, 1),
          ),
        );

    return chart
        .withRecord(
          VisitNote(
            id: 'v1',
            patientId: 'p1',
            encounterAt: DateTime(2026, 5, 2, 9),
            recordedAt: DateTime(2026, 5, 2, 9, 30),
            authorName: 'Dr A Sharma',
            complaint: 'fever 3 days',
            diagnosis: 'Viral fever',
          ),
        )
        .withRecord(
          VisitNote(
            id: 'v2',
            patientId: 'p1',
            encounterAt: DateTime(2026, 5, 2, 9),
            recordedAt: DateTime(2026, 5, 4, 11),
            authorName: 'Dr A Sharma',
            amends: 'v1',
            amendmentReason: 'NS1 positive',
            complaint: 'fever 3 days',
            diagnosis: 'Dengue fever',
          ),
        )
        .withRecord(
          Prescription(
            id: 'r1',
            patientId: 'p1',
            encounterAt: DateTime(2026, 5, 2, 9, 15),
            recordedAt: DateTime(2026, 5, 2, 9, 40),
            authorName: 'Dr A Sharma',
            drugs: <PrescribedDrug>[
              PrescribedDrug(
                drug: 'Paracetamol',
                strength: '500 mg',
                dose: '1 tablet',
                frequency: 'every 6 hours if fever',
                duration: '3 days',
              ),
            ],
          ),
        );
  }

  BundleSelection everything(Chart chart, {bool superseded = true}) =>
      BundleSelection(
        patientId: 'p1',
        recordIds: chart.records
            .currentFor('p1')
            .map((v) => v.record.id)
            .toList(),
        includeSupersededVersions: superseded,
      );

  group('the copy says what it is not', () {
    test('the notice names every limit', () {
      expect(bundleProvenanceNotice, contains('NOT an ABDM transfer'));
      expect(bundleProvenanceNotice, contains('NOT an ABDM-certified record'));
      expect(bundleProvenanceNotice, contains('not verified with ABDM'));
      expect(bundleProvenanceNotice, contains('no checksum was applied'));
      expect(bundleProvenanceNotice, contains('handed over by a person'));
    });

    test('the text copy carries it, before any clinical content', () {
      final chart = buildChart();
      final text = ShareBundle(
        chart,
      ).bundleText(everything(chart), preparedAt: preparedAt);
      expect(text, contains(bundleProvenanceNotice));
      expect(
        text.indexOf(bundleProvenanceNotice),
        lessThan(text.indexOf('Dengue fever')),
      );
    });

    test('the JSON copy states not-connected and not-certified', () {
      final chart = buildChart();
      final json = ShareBundle(
        chart,
      ).bundleJson(everything(chart), preparedAt: preparedAt);
      final abdm = json['abdm']! as Map<String, dynamic>;
      expect(abdm['connected'], isFalse);
      expect(abdm['certified'], isFalse);
      expect(abdm['consentArtefact'], isNull);
      expect(json['notice'], bundleProvenanceNotice);
      expect(
        (json['patient']! as Map<String, dynamic>)['abhaVerified'],
        isFalse,
      );
    });

    test('an ABHA number in the copy is marked NOT VERIFIED', () {
      final chart = buildChart();
      final text = ShareBundle(
        chart,
      ).bundleText(everything(chart), preparedAt: preparedAt);
      expect(text, contains('ABHA number: 12-3456-7890-1234'));
      expect(text, contains('ABHA status: NOT VERIFIED'));
      expect(text, isNot(contains('ABHA verified')));
    });

    test('a patient with no ABHA says "not recorded", not nothing', () {
      final chart = Chart.empty
          .withPatient(
            Patient(
              id: 'p9',
              name: 'No Abha',
              registeredAt: DateTime(2026, 1, 1),
            ),
          )
          .withRecord(
            VisitNote(
              id: 'v9',
              patientId: 'p9',
              encounterAt: DateTime(2026, 5, 2),
              recordedAt: DateTime(2026, 5, 2),
              authorName: 'Dr A',
              diagnosis: 'Checked',
            ),
          );
      final text = ShareBundle(chart).bundleText(
        const BundleSelection(patientId: 'p9', recordIds: <String>['v9']),
        preparedAt: preparedAt,
      );
      expect(text, contains('ABHA: not recorded'));
    });
  });

  group('amendments are visible in a handed-over copy', () {
    test('both versions appear, each labelled', () {
      final chart = buildChart();
      final text = ShareBundle(
        chart,
      ).bundleText(everything(chart), preparedAt: preparedAt);

      expect(text, contains('Viral fever')); // the superseded text
      expect(text, contains('Dengue fever')); // the version that stands
      expect(text, contains('(SUPERSEDED)'));
      expect(text, contains('(CURRENT)'));
      expect(text, contains('** AMENDMENT **'));
      expect(text, contains('Reason: NS1 positive'));
      // The original comes first, so the reader sees the sequence.
      expect(
        text.indexOf('Viral fever'),
        lessThan(text.indexOf('Dengue fever')),
      );
    });

    test('omitting superseded text still admits a version was superseded', () {
      final chart = buildChart();
      final text = ShareBundle(chart).bundleText(
        everything(chart, superseded: false),
        preparedAt: preparedAt,
      );
      expect(text, isNot(contains('Viral fever')));
      expect(text, contains('Dengue fever'));
      expect(text, contains('version 2 of 2'));
      expect(text, contains('** AMENDMENT **'));
    });

    test('the JSON copy marks which version stands', () {
      final chart = buildChart();
      final json = ShareBundle(
        chart,
      ).bundleJson(everything(chart), preparedAt: preparedAt);
      final records = json['records']! as List<Map<String, dynamic>>;
      final v1 = records.firstWhere((r) => r['id'] == 'v1');
      final v2 = records.firstWhere((r) => r['id'] == 'v2');
      expect(v1['isCurrentVersion'], isFalse);
      expect(v2['isCurrentVersion'], isTrue);
      expect(v2['amends'], 'v1');
      expect(v2['amendmentReason'], 'NS1 positive');
    });
  });

  group('prescriptions in a copy', () {
    test('every dispensing field is written out', () {
      final chart = buildChart();
      final text = ShareBundle(
        chart,
      ).bundleText(everything(chart), preparedAt: preparedAt);
      expect(text, contains('Paracetamol'));
      expect(text, contains('500 mg'));
      expect(text, contains('1 tablet'));
      expect(text, contains('for 3 days'));
    });

    test('the JSON carries a dispensing fingerprint per line', () {
      final chart = buildChart();
      final json = ShareBundle(
        chart,
      ).bundleJson(everything(chart), preparedAt: preparedAt);
      final records = json['records']! as List<Map<String, dynamic>>;
      final rx = records.firstWhere((r) => r['id'] == 'r1');
      final fingerprints = rx['dispensingFingerprints']! as List<String>;
      expect(fingerprints, hasLength(1));
      expect(
        fingerprints.single,
        (chart.records.byId('r1')! as Prescription)
            .drugs
            .single
            .dispensingFingerprint,
      );
      expect(fingerprints.single, contains('Paracetamol'));
      expect(fingerprints.single, contains('500 mg'));
    });

    test('an incomplete prescription is flagged in the copy', () {
      final broken =
          ClinicalRecord.fromJson(<String, dynamic>{
                'id': 'r2',
                'kind': 'rx',
                'patientId': 'p1',
                'encounterAt': '2026-05-02T09:00:00.000',
                'recordedAt': '2026-05-02T09:45:00.000',
                'drugs': <Object>[
                  <String, dynamic>{
                    'drug': 'Paracetamol',
                    'strength': '500 mg',
                    'dose': '1 tablet',
                    'frequency': 'QDS',
                    'duration': '3 days',
                  },
                  <String, dynamic>{'drug': 'Mystery'},
                ],
              })!
              as Prescription;
      final chart = buildChart().withRecord(broken);
      final text = ShareBundle(chart).bundleText(
        const BundleSelection(patientId: 'p1', recordIds: <String>['r2']),
        preparedAt: preparedAt,
      );
      expect(text, contains('** WARNING **'));
      expect(text, contains('NOT in this copy'));
      expect(text, contains('Do not treat this prescription as complete'));
    });
  });

  group('edge cases', () {
    test('nothing selected produces no copy at all', () {
      final chart = buildChart();
      expect(
        ShareBundle(chart).bundleText(
          const BundleSelection(patientId: 'p1', recordIds: <String>[]),
          preparedAt: preparedAt,
        ),
        isEmpty,
      );
      expect(
        ShareBundle(chart).bundleJson(
          const BundleSelection(patientId: 'p1', recordIds: <String>[]),
          preparedAt: preparedAt,
        )['error'],
        'no records selected',
      );
    });

    test('an unknown patient produces no copy', () {
      expect(
        ShareBundle(buildChart()).bundleText(
          const BundleSelection(patientId: 'ghost', recordIds: <String>['v1']),
          preparedAt: preparedAt,
        ),
        isEmpty,
      );
    });

    test('an unknown record id is skipped, not faked', () {
      final chart = buildChart();
      final text = ShareBundle(chart).bundleText(
        const BundleSelection(patientId: 'p1', recordIds: <String>['ghost']),
        preparedAt: preparedAt,
      );
      expect(text, isEmpty);
    });

    test('picking two versions of one chain does not duplicate it', () {
      final chart = buildChart();
      final text = ShareBundle(chart).bundleText(
        const BundleSelection(
          patientId: 'p1',
          recordIds: <String>['v1', 'v2'],
        ),
        preparedAt: preparedAt,
      );
      expect('Dengue fever'.allMatches(text), hasLength(1));
      expect(text, contains('1 record included'));
    });

    test('the clinic and the registration number are printed as entered', () {
      final chart = buildChart();
      final text = ShareBundle(
        chart,
      ).bundleText(everything(chart), preparedAt: preparedAt);
      expect(text, contains('Clinic: Sharma Clinic'));
      expect(text, contains('Dr A Sharma'));
      expect(text, contains('reg. KMC-12345, as entered by the clinic'));
    });
  });
}
