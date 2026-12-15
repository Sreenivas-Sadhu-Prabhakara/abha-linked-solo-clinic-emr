/// ABHA identity as this app handles it: **recorded locally, never verified.**
///
/// ABHA (Ayushman Bharat Health Account) is the health identity issued under
/// the Ayushman Bharat Digital Mission (ABDM), run by India's National Health
/// Authority. A patient has two things:
///
/// * an **ABHA number** — 14 digits, usually written `12-3456-7890-1234`;
/// * an **ABHA address** — a chosen handle of the form `name@suffix`, e.g.
///   `someone@abdm`.
///
/// What this file does: checks the **shape** of both, formats them for display,
/// and pulls an ABHA number out of a string scanned from a card or QR code.
///
/// What this file deliberately does NOT do:
///
/// * **No checksum.** ABHA numbers are widely said to carry a check digit, but
///   this project could not attribute the exact algorithm and its digit
///   ordering to a published specification, so none is implemented. Inventing
///   one would reject valid numbers, which is worse than accepting an invalid
///   one. A number that passes here is *well-formed*, not *valid*.
/// * **No lookup.** Nothing here contacts ABDM, the National Health Authority,
///   a Health Information Exchange or any other server. There is no network
///   code anywhere in this app. A recorded ABHA number is the doctor's
///   transcription of what the patient showed them, and the app never calls it
///   verified.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The length of an ABHA number, in digits.
const int abhaNumberDigits = 14;

/// How an ABHA number is grouped when written out: `12-3456-7890-1234`.
const List<int> abhaNumberGroups = <int>[2, 4, 4, 4];

/// Why an ABHA number or address could not be accepted.
///
/// Every case is about the *shape* of what was typed. There is deliberately no
/// `checksumFailed` and no `notFound`: this app cannot tell either.
enum AbhaProblem {
  empty,
  wrongLength,
  notDigits,
  addressNoSeparator,
  addressBadUsername,
  addressBadSuffix;

  /// Wording for the person typing, in plain English.
  String get message {
    switch (this) {
      case AbhaProblem.empty:
        return 'Nothing entered.';
      case AbhaProblem.wrongLength:
        return 'An ABHA number is $abhaNumberDigits digits.';
      case AbhaProblem.notDigits:
        return 'Digits only — spaces and dashes are fine, letters are not.';
      case AbhaProblem.addressNoSeparator:
        return 'An ABHA address looks like name@suffix.';
      case AbhaProblem.addressBadUsername:
        return 'The part before @ may use letters, digits, dot, dash and '
            'underscore, and must start and end with a letter or digit.';
      case AbhaProblem.addressBadSuffix:
        return 'The part after @ may use letters, digits and dots.';
    }
  }
}

/// An ABHA number whose shape has been checked, held as its 14 digits.
///
/// Construct it through [AbhaNumber.parse]; the constructor is private so that
/// an unchecked string can never be mistaken for one of these.
class AbhaNumber {
  const AbhaNumber._(this.digits);

  /// Exactly [abhaNumberDigits] characters, `0`-`9`, no separators.
  final String digits;

  /// Reads an ABHA number from however the doctor typed or scanned it.
  ///
  /// Spaces and dashes anywhere are ignored, so `12-3456-7890-1234`,
  /// `12 3456 7890 1234` and `12345678901234` are the same number. Returns
  /// `null` when the shape is wrong; [problemWith] says why.
  static AbhaNumber? parse(String raw) {
    final digits = stripSeparators(raw);
    if (problemWith(raw) != null) return null;
    return AbhaNumber._(digits);
  }

  /// The reason [raw] is not a well-formed ABHA number, or `null` when it is.
  static AbhaProblem? problemWith(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return AbhaProblem.empty;
    final digits = stripSeparators(raw);
    if (digits.isEmpty) return AbhaProblem.empty;
    if (!RegExp(r'^\d+$').hasMatch(digits)) return AbhaProblem.notDigits;
    if (digits.length != abhaNumberDigits) return AbhaProblem.wrongLength;
    // Nothing further. Which 14-digit runs the National Health Authority
    // actually issues is not something this app can know offline, so it does
    // not guess: length and digits are the whole rule.
    return null;
  }

  /// Drops the spaces and dashes people put in a 14-digit number.
  static String stripSeparators(String raw) =>
      raw.replaceAll(RegExp(r'[\s‐-―-]'), '').trim();

  /// `12-3456-7890-1234`.
  String get formatted {
    final out = StringBuffer();
    var at = 0;
    for (final size in abhaNumberGroups) {
      if (at > 0) out.write('-');
      out.write(digits.substring(at, at + size));
      at += size;
    }
    return out.toString();
  }

  /// All but the last four digits hidden, for a screen someone else can see:
  /// `XX-XXXX-XXXX-1234`.
  String get masked {
    final out = StringBuffer();
    var at = 0;
    for (final size in abhaNumberGroups) {
      if (at > 0) out.write('-');
      final isLast = at + size == abhaNumberDigits;
      out.write(isLast ? digits.substring(at, at + size) : 'X' * size);
      at += size;
    }
    return out.toString();
  }

  @override
  String toString() => formatted;

  @override
  bool operator ==(Object other) =>
      other is AbhaNumber && other.digits == digits;

  @override
  int get hashCode => digits.hashCode;
}

/// An ABHA address (`name@suffix`) whose shape has been checked.
class AbhaAddress {
  const AbhaAddress._(this.username, this.suffix);

  /// The part before `@`, lower-cased.
  final String username;

  /// The part after `@`, lower-cased — `abdm` for most patients, but the
  /// National Health Authority decides the list and it changes, so this app
  /// accepts any well-formed suffix rather than hard-coding one.
  final String suffix;

  static final RegExp _username = RegExp(r'^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$');
  static final RegExp _suffix = RegExp(r'^[a-z0-9]+(\.[a-z0-9]+)*$');

  /// Reads an ABHA address, or `null` when the shape is wrong.
  static AbhaAddress? parse(String raw) {
    if (problemWith(raw) != null) return null;
    final parts = raw.trim().toLowerCase().split('@');
    return AbhaAddress._(parts[0], parts[1]);
  }

  /// The reason [raw] is not a well-formed ABHA address, or `null`.
  static AbhaProblem? problemWith(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) return AbhaProblem.empty;
    final parts = s.split('@');
    if (parts.length != 2) return AbhaProblem.addressNoSeparator;
    if (parts[0].isEmpty || !_username.hasMatch(parts[0])) {
      return AbhaProblem.addressBadUsername;
    }
    if (parts[1].isEmpty || !_suffix.hasMatch(parts[1])) {
      return AbhaProblem.addressBadSuffix;
    }
    return null;
  }

  String get value => '$username@$suffix';

  @override
  String toString() => value;

  @override
  bool operator ==(Object other) =>
      other is AbhaAddress && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

/// How an ABHA identity came to be in this app's records.
///
/// None of these mean "checked against ABDM". They say what the doctor did,
/// which is the only thing the app actually knows.
enum AbhaSource {
  /// Read off the patient's card or phone and typed in.
  typedFromCard('typed', 'Typed from the patient\'s card'),

  /// Pulled out of a string scanned from an ABHA card or QR code.
  scanned('scanned', 'Read from a scanned card or QR code'),

  /// The patient read it out.
  statedByPatient('stated', 'Read out by the patient');

  const AbhaSource(this.code, this.label);

  /// Stable string used in storage and in export files.
  final String code;
  final String label;

  static AbhaSource fromCode(String? code) {
    for (final s in AbhaSource.values) {
      if (s.code == code) return s;
    }
    return AbhaSource.typedFromCard;
  }
}

/// The ABHA identity recorded against one patient.
///
/// Either part may be absent: plenty of patients know their number but not
/// their address, and a clinic should still be able to see them.
class AbhaLink {
  const AbhaLink({
    this.number,
    this.address,
    required this.source,
    required this.recordedAt,
  });

  final AbhaNumber? number;
  final AbhaAddress? address;

  /// Where the digits came from. Never a verification result.
  final AbhaSource source;

  /// When the clinic wrote it down.
  final DateTime recordedAt;

  bool get isEmpty => number == null && address == null;

  /// The sentence the UI and every export must show next to an ABHA number,
  /// so nobody reads "linked" as "verified by ABDM".
  static const String notVerifiedNotice =
      'Recorded by this clinic from what the patient showed. '
      'Format checked only — not verified with ABDM, and no checksum is '
      'applied. This app is not connected to ABDM.';

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (number != null) 'number': number!.digits,
    if (address != null) 'address': address!.value,
    'source': source.code,
    'recordedAt': recordedAt.toIso8601String(),
    // Written into the file on purpose: anyone who opens the data later, by
    // any route, reads the limit with the number.
    'verification': 'none (format only; not checked with ABDM)',
  };

  /// Reads a link back from storage, or `null` if there is nothing usable.
  static AbhaLink? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final number = raw['number'];
    final address = raw['address'];
    final parsedNumber = number is String ? AbhaNumber.parse(number) : null;
    final parsedAddress = address is String ? AbhaAddress.parse(address) : null;
    if (parsedNumber == null && parsedAddress == null) return null;
    return AbhaLink(
      number: parsedNumber,
      address: parsedAddress,
      source: AbhaSource.fromCode(raw['source'] as String?),
      recordedAt:
          DateTime.tryParse(raw['recordedAt'] is String
              ? raw['recordedAt'] as String
              : '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Pulls an ABHA number and address out of a string scanned from a card or QR
/// code, without pretending to understand the whole payload.
///
/// ABHA cards carry a QR code whose exact payload format is set by the
/// National Health Authority and is not reproduced here. This function does
/// something deliberately dumber and therefore safe: it looks for a 14-digit
/// run and for something shaped like an ABHA address anywhere in the text,
/// whether the payload is JSON, delimited, or the plain number. Whatever it
/// finds is shown to the doctor for confirmation before it is recorded —
/// nothing is linked from a scan alone.
///
/// Returns `(null, null)` when the text holds neither.
({AbhaNumber? number, AbhaAddress? address}) readScannedIdentity(String raw) {
  AbhaNumber? number;
  AbhaAddress? address;

  // 14 digits in a row, possibly written with dashes or spaces between the
  // card's printed groups.
  final numberPattern = RegExp(r'(?<!\d)(\d[\d\s-]{12,20}\d)(?!\d)');
  for (final match in numberPattern.allMatches(raw)) {
    final candidate = AbhaNumber.parse(match.group(1)!);
    if (candidate != null) {
      number = candidate;
      break;
    }
  }

  final addressPattern = RegExp(
    r'[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?@[A-Za-z0-9]+(\.[A-Za-z0-9]+)*',
  );
  for (final match in addressPattern.allMatches(raw)) {
    final candidate = AbhaAddress.parse(match.group(0)!);
    if (candidate != null) {
      address = candidate;
      break;
    }
  }

  return (number: number, address: address);
}
