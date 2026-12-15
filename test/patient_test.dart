import 'dart:convert';

import 'package:clinicbook/domain/abha.dart';
import 'package:clinicbook/domain/patient.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('age', () {
    test('an exact date of birth gives completed years', () {
      final age = Age.fromDateOfBirth(DateTime.utc(1984, 6, 15));
      expect(age.yearsAt(DateTime.utc(2026, 6, 15)), 42);
      expect(age.yearsAt(DateTime.utc(2026, 6, 14)), 41);
      expect(age.isExact, isTrue);
      expect(age.labelAt(DateTime.utc(2026, 6, 15)), '42 y');
    });

    test('a stated age ages with the chart', () {
      final age = Age.stated(40, on: DateTime.utc(2023, 3, 1));
      expect(age.yearsAt(DateTime.utc(2023, 3, 1)), 40);
      expect(age.yearsAt(DateTime.utc(2026, 2, 28)), 42);
      expect(age.yearsAt(DateTime.utc(2026, 3, 1)), 43);
      expect(age.isExact, isFalse);
      // Shown with a ~ so nobody reads a stated age as a date of birth.
      expect(age.labelAt(DateTime.utc(2026, 3, 1)), '~43 y');
    });

    test('an unknown age says so rather than guessing', () {
      expect(Age.unknown.yearsAt(DateTime.utc(2026)), isNull);
      expect(Age.unknown.isKnown, isFalse);
      expect(Age.unknown.labelAt(DateTime.utc(2026)), 'age not recorded');
    });

    test('round-trips through storage, keeping which kind it is', () {
      final exact = Age.fromDateOfBirth(DateTime(1984, 6, 15));
      final backExact = Age.fromJson(
        jsonDecode(jsonEncode(exact.toJson())),
      );
      expect(backExact.isExact, isTrue);
      expect(backExact.dateOfBirth, DateTime(1984, 6, 15));

      final stated = Age.stated(40, on: DateTime(2023, 3, 1));
      final backStated = Age.fromJson(
        jsonDecode(jsonEncode(stated.toJson())),
      );
      expect(backStated.isExact, isFalse);
      expect(backStated.statedYears, 40);
      expect(backStated.statedOn, DateTime(2023, 3, 1));

      expect(
        Age.fromJson(jsonDecode(jsonEncode(Age.unknown.toJson()))).isKnown,
        isFalse,
      );
    });
  });

  group('patient', () {
    Patient make({String name = 'Lakshmi Devi', AbhaLink? abha}) => Patient(
      id: 'p1',
      name: name,
      sex: Sex.female,
      age: Age.stated(34, on: DateTime(2026, 1, 1)),
      phone: '98765 43210',
      abha: abha,
      registeredAt: DateTime(2026, 1, 1),
    );

    test('a blank name is refused — an unfindable record is worse than none', () {
      expect(
        () => Patient(id: 'p1', name: '   ', registeredAt: DateTime(2026)),
        throwsArgumentError,
      );
    });

    test('demographics can be corrected in place', () {
      final fixed = make(name: 'Lakshmi Dvi').copyWith(name: 'Lakshmi Devi');
      expect(fixed.name, 'Lakshmi Devi');
      expect(fixed.id, 'p1');
      expect(fixed.registeredAt, DateTime(2026, 1, 1));
    });

    test('copyWith can clear the ABHA link, not just replace it', () {
      final linked = make(
        abha: AbhaLink(
          number: AbhaNumber.parse('12345678901234'),
          source: AbhaSource.typedFromCard,
          recordedAt: DateTime(2026, 1, 2),
        ),
      );
      expect(linked.hasAbha, isTrue);
      expect(linked.copyWith(abha: null).hasAbha, isFalse);
      // Omitting it leaves it alone.
      expect(linked.copyWith(name: 'X').hasAbha, isTrue);
    });

    group('search', () {
      final patient = make(
        abha: AbhaLink(
          number: AbhaNumber.parse('12345678901234'),
          address: AbhaAddress.parse('lakshmi@abdm'),
          source: AbhaSource.typedFromCard,
          recordedAt: DateTime(2026, 1, 2),
        ),
      );

      test('matches on name, ignoring case', () {
        expect(patient.matches('lakshmi'), isTrue);
        expect(patient.matches('DEVI'), isTrue);
      });

      test('matches on the ABHA number however it is typed', () {
        expect(patient.matches('12345678901234'), isTrue);
        expect(patient.matches('12-3456-7890-1234'), isTrue);
        expect(patient.matches('7890'), isTrue);
      });

      test('matches on the ABHA address', () {
        expect(patient.matches('lakshmi@abdm'), isTrue);
      });

      test('matches on the phone number', () {
        expect(patient.matches('9876543210'), isTrue);
      });

      test('an empty query matches everybody', () {
        expect(patient.matches('   '), isTrue);
      });

      test('does not match something unrelated', () {
        expect(patient.matches('ramesh'), isFalse);
        expect(patient.matches('99999999999999'), isFalse);
      });

      test('a patient with no phone is not matched by a digit query', () {
        expect(make().matches('123'), isFalse);
      });
    });

    test('round-trips through storage', () {
      final patient = make(
        abha: AbhaLink(
          number: AbhaNumber.parse('12345678901234'),
          source: AbhaSource.scanned,
          recordedAt: DateTime(2026, 1, 2),
        ),
      );
      final back = Patient.fromJson(jsonDecode(jsonEncode(patient.toJson())))!;
      expect(back.name, patient.name);
      expect(back.sex, Sex.female);
      expect(back.age.statedYears, 34);
      expect(back.phone, '98765 43210');
      expect(back.abha?.number, patient.abha?.number);
      expect(back.abha?.source, AbhaSource.scanned);
      expect(back.registeredAt, DateTime(2026, 1, 1));
    });

    test('an unusable stored patient reads back as nothing', () {
      expect(Patient.fromJson(<String, dynamic>{'name': 'No id'}), isNull);
      expect(Patient.fromJson(<String, dynamic>{'id': 'p1'}), isNull);
      expect(Patient.fromJson('not a map'), isNull);
    });
  });
}
