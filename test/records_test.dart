import 'package:clinicbook/domain/prescription.dart';
import 'package:clinicbook/domain/records.dart';
import 'package:flutter_test/flutter_test.dart';

/// The append-only guarantee, tested without a UI.
///
/// Three things have to hold for the chart to be worth anything in a dispute:
/// a record cannot be changed, a correction is a new record that references
/// the old one, and nothing can be back-dated.
void main() {
  bool anyPatient(String _) => true;
  bool onlyP1(String id) => id == 'p1';

  VisitNote note({
    required String id,
    String patientId = 'p1',
    DateTime? encounterAt,
    DateTime? recordedAt,
    String diagnosis = 'Viral fever',
    String? amends,
    String reason = '',
  }) => VisitNote(
    id: id,
    patientId: patientId,
    encounterAt: encounterAt ?? DateTime(2026, 5, 2, 9),
    recordedAt: recordedAt ?? DateTime(2026, 5, 2, 9, 30),
    authorName: 'Dr A',
    amends: amends,
    amendmentReason: reason,
    diagnosis: diagnosis,
  );

  group('a record is immutable by construction', () {
    test('a note needs something clinical in it', () {
      expect(
        () => VisitNote(
          id: 'v1',
          patientId: 'p1',
          encounterAt: DateTime(2026, 5, 2),
          recordedAt: DateTime(2026, 5, 2),
          authorName: 'Dr A',
          advice: 'rest',
        ),
        throwsArgumentError,
      );
    });

    test('an amendment must carry a reason', () {
      expect(
        () => note(id: 'v2', amends: 'v1'),
        throwsArgumentError,
      );
    });

    test('a reason without an amendment is refused', () {
      expect(
        () => note(id: 'v2', reason: 'typo'),
        throwsArgumentError,
      );
    });
  });

  group('nothing is back-dated', () {
    test('a visit cannot be dated after it was written down', () {
      expect(
        () => note(
          id: 'v1',
          encounterAt: DateTime(2026, 5, 3),
          recordedAt: DateTime(2026, 5, 2),
        ),
        throwsArgumentError,
      );
    });

    test('a visit may be dated earlier — writing up yesterday is normal', () {
      final written = note(
        id: 'v1',
        encounterAt: DateTime(2026, 5, 1, 18),
        recordedAt: DateTime(2026, 5, 2, 9),
      );
      expect(written.encounterAt.isBefore(written.recordedAt), isTrue);
    });

    test('an amendment cannot be recorded before the record it corrects', () {
      final log = RecordLog.empty.append(
        note(id: 'v1', recordedAt: DateTime(2026, 5, 2, 9, 30)),
        patientExists: anyPatient,
      );
      final backdated = note(
        id: 'v2',
        amends: 'v1',
        reason: 'correcting the diagnosis',
        encounterAt: DateTime(2026, 5, 1),
        recordedAt: DateTime(2026, 5, 1, 12),
      );
      expect(
        log.refusalFor(backdated, patientExists: anyPatient),
        RecordRefusal.amendmentPredatesOriginal,
      );
      expect(
        () => log.append(backdated, patientExists: anyPatient),
        throwsStateError,
      );
    });
  });

  group('appending', () {
    test('a duplicate id is refused', () {
      final log = RecordLog.empty.append(
        note(id: 'v1'),
        patientExists: anyPatient,
      );
      expect(
        log.refusalFor(note(id: 'v1'), patientExists: anyPatient),
        RecordRefusal.duplicateId,
      );
    });

    test('a record for an unknown patient is refused', () {
      expect(
        RecordLog.empty.refusalFor(
          note(id: 'v1', patientId: 'nobody'),
          patientExists: onlyP1,
        ),
        RecordRefusal.unknownPatient,
      );
    });

    test('append order is kept', () {
      var log = RecordLog.empty;
      for (var i = 1; i <= 3; i++) {
        log = log.append(
          note(id: 'v$i', recordedAt: DateTime(2026, 5, 2, 9, i)),
          patientExists: anyPatient,
        );
      }
      expect(log.records.map((r) => r.id), <String>['v1', 'v2', 'v3']);
    });
  });

  group('the amendment chain', () {
    late RecordLog log;

    setUp(() {
      log = RecordLog.empty
          .append(
            note(
              id: 'v1',
              diagnosis: 'Viral fever',
              recordedAt: DateTime(2026, 5, 2, 9, 30),
            ),
            patientExists: anyPatient,
          )
          .append(
            note(
              id: 'v2',
              amends: 'v1',
              reason: 'blood report came back: dengue',
              diagnosis: 'Dengue fever',
              recordedAt: DateTime(2026, 5, 4, 11),
            ),
            patientExists: anyPatient,
          );
    });

    test('the original is still there and still says what it said', () {
      final original = log.byId('v1')! as VisitNote;
      expect(original.diagnosis, 'Viral fever');
      expect(original.recordedAt, DateTime(2026, 5, 2, 9, 30));
    });

    test('the original is marked superseded, the amendment current', () {
      expect(log.isCurrent('v1'), isFalse);
      expect(log.isCurrent('v2'), isTrue);
      expect(log.amendmentOf('v1')?.id, 'v2');
      expect(log.amendmentOf('v2'), isNull);
    });

    test('the chain reads the same from either end', () {
      expect(log.chainOf('v1').map((r) => r.id), <String>['v1', 'v2']);
      expect(log.chainOf('v2').map((r) => r.id), <String>['v1', 'v2']);
    });

    test('version numbering runs oldest to newest', () {
      expect(log.versionOf('v1')!.version, 1);
      expect(log.versionOf('v1')!.versionCount, 2);
      expect(log.versionOf('v1')!.supersededBy, 'v2');
      expect(log.versionOf('v1')!.isCurrent, isFalse);
      expect(log.versionOf('v2')!.version, 2);
      expect(log.versionOf('v2')!.isCurrent, isTrue);
      expect(log.versionOf('v1')!.versionLabel, contains('superseded'));
      expect(log.versionOf('v2')!.versionLabel, contains('current'));
    });

    test('only the current version can be amended', () {
      final fork = note(
        id: 'v3',
        amends: 'v1',
        reason: 'a second correction of the original',
        recordedAt: DateTime(2026, 5, 5),
      );
      expect(
        log.refusalFor(fork, patientExists: anyPatient),
        RecordRefusal.amendsSupersededRecord,
      );
    });

    test('a third version extends the same chain', () {
      final longer = log.append(
        note(
          id: 'v3',
          amends: 'v2',
          reason: 'serotype added',
          diagnosis: 'Dengue fever, DENV-2',
          recordedAt: DateTime(2026, 5, 6),
        ),
        patientExists: anyPatient,
      );
      expect(
        longer.chainOf('v1').map((r) => r.id),
        <String>['v1', 'v2', 'v3'],
      );
      expect(longer.versionOf('v2')!.version, 2);
      expect(longer.versionOf('v2')!.isCurrent, isFalse);
      expect(longer.versionOf('v3')!.versionCount, 3);
    });

    test('only the standing version is in the timeline', () {
      final current = log.currentFor('p1');
      expect(current.map((v) => v.record.id), <String>['v2']);
      expect(current.single.record.isAmendment, isTrue);
      expect(current.single.record.amendmentReason, contains('dengue'));
      // ...and the audit view still shows both.
      expect(log.allFor('p1'), hasLength(2));
      expect(log.countFor('p1'), 2);
    });

    test('a record cannot amend itself', () {
      final selfish = VisitNote(
        id: 'v9',
        patientId: 'p1',
        encounterAt: DateTime(2026, 5, 2),
        recordedAt: DateTime(2026, 5, 2),
        authorName: 'Dr A',
        amends: 'v9',
        amendmentReason: 'nonsense',
        diagnosis: 'x',
      );
      expect(
        log.refusalFor(selfish, patientExists: anyPatient),
        RecordRefusal.amendsItself,
      );
    });

    test('a record cannot amend another patient\'s record', () {
      final crossed = note(
        id: 'v3',
        patientId: 'p2',
        amends: 'v2',
        reason: 'wrong chart',
        recordedAt: DateTime(2026, 5, 7),
      );
      expect(
        crossed.patientId,
        isNot(log.byId('v2')!.patientId),
      );
      expect(
        log.refusalFor(crossed, patientExists: anyPatient),
        RecordRefusal.amendsOtherPatient,
      );
    });

    test('a prescription cannot amend a visit note', () {
      final wrongKind = Prescription(
        id: 'r1',
        patientId: 'p1',
        encounterAt: DateTime(2026, 5, 5),
        recordedAt: DateTime(2026, 5, 5),
        authorName: 'Dr A',
        amends: 'v2',
        amendmentReason: 'wrong kind',
        drugs: <PrescribedDrug>[
          PrescribedDrug(
            drug: 'X',
            strength: '1 mg',
            dose: '1',
            frequency: 'OD',
            duration: '1 day',
          ),
        ],
      );
      expect(
        log.refusalFor(wrongKind, patientExists: anyPatient),
        RecordRefusal.amendsOtherKind,
      );
    });

    test('amending a record that is not in the log is refused', () {
      expect(
        log.refusalFor(
          note(
            id: 'v3',
            amends: 'ghost',
            reason: 'nothing to correct',
            recordedAt: DateTime(2026, 5, 7),
          ),
          patientExists: anyPatient,
        ),
        RecordRefusal.amendsUnknownRecord,
      );
    });
  });

  group('storage', () {
    test('a chain round-trips with its links intact', () {
      final log = RecordLog.empty
          .append(note(id: 'v1'), patientExists: anyPatient)
          .append(
            note(
              id: 'v2',
              amends: 'v1',
              reason: 'corrected',
              recordedAt: DateTime(2026, 5, 4),
            ),
            patientExists: anyPatient,
          );
      final back = RecordLog.fromJson(log.toJson());
      expect(back.dropped, 0);
      expect(back.log.chainOf('v2').map((r) => r.id), <String>['v1', 'v2']);
      expect(back.log.byId('v2')!.amendmentReason, 'corrected');
      expect(back.log.isCurrent('v1'), isFalse);
    });

    test('an unusable stored record is dropped and counted', () {
      final back = RecordLog.fromJson(<Object>[
        note(id: 'v1').toJson(),
        <String, dynamic>{'kind': 'visit'}, // no id
        <String, dynamic>{'kind': 'nonsense', 'id': 'x'},
      ]);
      expect(back.log.length, 1);
      expect(back.dropped, 2);
    });

    test('a duplicate stored id is dropped, not merged', () {
      final back = RecordLog.fromJson(<Object>[
        note(id: 'v1').toJson(),
        note(id: 'v1', diagnosis: 'Something else').toJson(),
      ]);
      expect(back.log.length, 1);
      expect(back.dropped, 1);
      expect((back.log.byId('v1')! as VisitNote).diagnosis, 'Viral fever');
    });

    test('a stored amendment with no reason keeps the link and says so', () {
      final back = RecordLog.fromJson(<Object>[
        note(id: 'v1').toJson(),
        <String, dynamic>{
          'id': 'v2',
          'kind': 'visit',
          'patientId': 'p1',
          'encounterAt': '2026-05-04T09:00:00.000',
          'recordedAt': '2026-05-04T09:30:00.000',
          'amends': 'v1',
          'diagnosis': 'Dengue fever',
        },
      ]);
      expect(back.log.length, 2);
      expect(back.log.byId('v2')!.amends, 'v1');
      expect(
        back.log.byId('v2')!.amendmentReason,
        contains('not recorded'),
      );
    });

    test('a cycle in the stored links does not hang the chain walk', () {
      final back = RecordLog.fromJson(<Object>[
        <String, dynamic>{
          'id': 'a',
          'kind': 'visit',
          'patientId': 'p1',
          'recordedAt': '2026-05-02T09:00:00.000',
          'amends': 'b',
          'amendmentReason': 'broken file',
          'diagnosis': 'x',
        },
        <String, dynamic>{
          'id': 'b',
          'kind': 'visit',
          'patientId': 'p1',
          'recordedAt': '2026-05-02T09:00:00.000',
          'amends': 'a',
          'amendmentReason': 'broken file',
          'diagnosis': 'y',
        },
      ]);
      expect(back.log.chainOf('a'), isNotEmpty);
      expect(back.log.chainOf('a').length, lessThanOrEqualTo(2));
    });
  });

  group('the timeline order', () {
    test('is newest encounter first, written-at breaking ties', () {
      final log = RecordLog.empty
          .append(
            note(
              id: 'v1',
              encounterAt: DateTime(2026, 5, 1),
              recordedAt: DateTime(2026, 5, 1, 10),
            ),
            patientExists: anyPatient,
          )
          .append(
            note(
              id: 'v2',
              encounterAt: DateTime(2026, 5, 3),
              recordedAt: DateTime(2026, 5, 3, 10),
            ),
            patientExists: anyPatient,
          )
          .append(
            note(
              id: 'v3',
              encounterAt: DateTime(2026, 5, 3),
              recordedAt: DateTime(2026, 5, 3, 12),
            ),
            patientExists: anyPatient,
          );
      expect(
        log.currentFor('p1').map((v) => v.record.id),
        <String>['v3', 'v2', 'v1'],
      );
    });

    test('can be filtered to one kind', () {
      final log = RecordLog.empty
          .append(note(id: 'v1'), patientExists: anyPatient)
          .append(
            Prescription(
              id: 'r1',
              patientId: 'p1',
              encounterAt: DateTime(2026, 5, 2),
              recordedAt: DateTime(2026, 5, 2, 10),
              authorName: 'Dr A',
              drugs: <PrescribedDrug>[
                PrescribedDrug(
                  drug: 'X',
                  strength: '1 mg',
                  dose: '1',
                  frequency: 'OD',
                  duration: '1 day',
                ),
              ],
            ),
            patientExists: anyPatient,
          );
      expect(
        log.currentFor('p1', kind: RecordKind.prescription).single.record.id,
        'r1',
      );
      expect(
        log.currentFor('p1', kind: RecordKind.visitNote).single.record.id,
        'v1',
      );
    });
  });
}
