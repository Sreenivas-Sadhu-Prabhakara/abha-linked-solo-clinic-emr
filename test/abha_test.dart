import 'package:clinicbook/domain/abha.dart';
import 'package:flutter_test/flutter_test.dart';

/// ABHA identity is **format-checked only**. These tests pin that down in both
/// directions: well-formed numbers are accepted whatever separators they
/// arrive with, and the app never claims more than shape.
void main() {
  group('ABHA number shape', () {
    const good = <String>[
      '12345678901234',
      '12-3456-7890-1234',
      '12 3456 7890 1234',
      '  12-3456-7890-1234  ',
      '00000000000000', // all zeros is well-formed; see the comment below
    ];

    for (final raw in good) {
      test('"$raw" is well-formed', () {
        expect(AbhaNumber.problemWith(raw), isNull);
        expect(AbhaNumber.parse(raw)?.digits.length, abhaNumberDigits);
      });
    }

    test('all-zeros passes because no checksum is implemented', () {
      // Deliberate and documented: this app checks 14 digits and nothing else.
      // A tool that rejected obviously-fake numbers would imply it validates
      // real ones, which it does not. The README and the UI say so.
      expect(AbhaNumber.parse('00000000000000'), isNotNull);
    });

    test('an empty string is rejected', () {
      expect(AbhaProblem.empty, AbhaNumber.problemWith('   '));
      expect(AbhaNumber.parse(''), isNull);
    });

    test('13 and 15 digits are rejected', () {
      expect(AbhaProblem.wrongLength, AbhaNumber.problemWith('1234567890123'));
      expect(
        AbhaProblem.wrongLength,
        AbhaNumber.problemWith('123456789012345'),
      );
    });

    test('letters are rejected', () {
      expect(AbhaProblem.notDigits, AbhaNumber.problemWith('1234567890123a'));
    });

    test('separators do not change the identity', () {
      expect(
        AbhaNumber.parse('12-3456-7890-1234'),
        AbhaNumber.parse('12345678901234'),
      );
    });
  });

  group('ABHA number formatting', () {
    final number = AbhaNumber.parse('12345678901234')!;

    test('is grouped 2-4-4-4', () {
      expect(number.formatted, '12-3456-7890-1234');
    });

    test('masks everything but the last four digits', () {
      expect(number.masked, 'XX-XXXX-XXXX-1234');
    });

    test('a formatted number reads back to the same digits', () {
      expect(AbhaNumber.parse(number.formatted)?.digits, number.digits);
    });
  });

  group('ABHA address shape', () {
    test('name@abdm is well-formed', () {
      final address = AbhaAddress.parse('someone@abdm');
      expect(address?.username, 'someone');
      expect(address?.suffix, 'abdm');
      expect(address?.value, 'someone@abdm');
    });

    test('case and spacing are normalised away', () {
      expect(AbhaAddress.parse('  SomeOne@ABDM '), AbhaAddress.parse('someone@abdm'));
    });

    test('any well-formed suffix is accepted', () {
      // The National Health Authority decides which suffixes exist and the
      // list changes, so hard-coding one would reject real addresses.
      expect(AbhaAddress.problemWith('someone@sbx'), isNull);
      expect(AbhaAddress.problemWith('someone@abdm.gov.in'), isNull);
    });

    test('dots, dashes and underscores inside the username are fine', () {
      expect(AbhaAddress.problemWith('a.b-c_d1@abdm'), isNull);
    });

    test('a username cannot start or end with punctuation', () {
      expect(
        AbhaProblem.addressBadUsername,
        AbhaAddress.problemWith('.someone@abdm'),
      );
      expect(
        AbhaProblem.addressBadUsername,
        AbhaAddress.problemWith('someone.@abdm'),
      );
    });

    test('a missing or doubled @ is rejected', () {
      expect(
        AbhaProblem.addressNoSeparator,
        AbhaAddress.problemWith('someone'),
      );
      expect(
        AbhaProblem.addressNoSeparator,
        AbhaAddress.problemWith('a@b@c'),
      );
    });

    test('a suffix with a space is rejected', () {
      expect(
        AbhaProblem.addressBadSuffix,
        AbhaAddress.problemWith('someone@ab dm'),
      );
    });
  });

  group('reading a scanned card', () {
    test('pulls a bare number out of plain text', () {
      final found = readScannedIdentity('ABHA 12-3456-7890-1234 issued 2023');
      expect(found.number?.digits, '12345678901234');
      expect(found.address, isNull);
    });

    test('pulls both out of a JSON-looking payload', () {
      final found = readScannedIdentity(
        '{"hidn":"12345678901234","phr":"someone@abdm","name":"A Patient"}',
      );
      expect(found.number?.formatted, '12-3456-7890-1234');
      expect(found.address?.value, 'someone@abdm');
    });

    test('ignores a number of the wrong length', () {
      final found = readScannedIdentity('ref 123456789012345678');
      expect(found.number, isNull);
    });

    test('finds nothing in text that holds nothing', () {
      final found = readScannedIdentity('just some words');
      expect(found.number, isNull);
      expect(found.address, isNull);
    });
  });

  group('AbhaLink storage', () {
    test('round-trips, and carries the not-verified marker in the file', () {
      final link = AbhaLink(
        number: AbhaNumber.parse('12345678901234'),
        address: AbhaAddress.parse('someone@abdm'),
        source: AbhaSource.scanned,
        recordedAt: DateTime(2026, 3, 4, 10, 30),
      );
      final json = link.toJson();
      expect(json['verification'], contains('not checked with ABDM'));

      final back = AbhaLink.fromJson(json)!;
      expect(back.number, link.number);
      expect(back.address, link.address);
      expect(back.source, AbhaSource.scanned);
      expect(back.recordedAt, link.recordedAt);
    });

    test('a link with neither number nor address reads back as nothing', () {
      expect(AbhaLink.fromJson(<String, dynamic>{'source': 'typed'}), isNull);
      expect(AbhaLink.fromJson(null), isNull);
    });

    test('a stored number of the wrong shape is dropped, not shown', () {
      final back = AbhaLink.fromJson(<String, dynamic>{
        'number': '123',
        'address': 'someone@abdm',
        'source': 'typed',
        'recordedAt': '2026-03-04T10:30:00.000',
      });
      expect(back?.number, isNull);
      expect(back?.address?.value, 'someone@abdm');
    });

    test('the standing notice says exactly what was and was not checked', () {
      expect(AbhaLink.notVerifiedNotice, contains('Format checked only'));
      expect(AbhaLink.notVerifiedNotice, contains('no checksum'));
      expect(AbhaLink.notVerifiedNotice, contains('not connected to ABDM'));
    });
  });
}
