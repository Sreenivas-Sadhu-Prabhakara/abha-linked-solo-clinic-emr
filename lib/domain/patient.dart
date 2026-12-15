/// Who the patient is. Demographics only — nothing clinical lives here.
///
/// Demographics are the one part of a chart that is *correctable in place*: a
/// misspelt name or a wrong phone number is an administrative error, not a
/// clinical finding, and overwriting it loses nothing a doctor would need in a
/// dispute. Visit notes and prescriptions are the opposite, and are handled by
/// `records.dart`, which never overwrites anything.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'abha.dart';

/// How the patient's sex or gender is recorded.
///
/// Three values, because that is what Indian health and identity forms ask for
/// and a clinic has to be able to fill the form in front of it. `preferNot` is
/// here so an unanswered question is recorded as unanswered rather than
/// guessed.
enum Sex {
  female('F', 'Female'),
  male('M', 'Male'),
  other('O', 'Other'),
  preferNot('U', 'Not recorded');

  const Sex(this.code, this.label);

  final String code;
  final String label;

  static Sex fromCode(String? code) {
    for (final s in Sex.values) {
      if (s.code == code) return s;
    }
    return Sex.preferNot;
  }
}

/// How old the patient is, as the clinic actually knows it.
///
/// Many patients at a small clinic do not know their date of birth, and a
/// made-up 1 January is a lie that then drives dose calculations. So age is
/// one of two things and says which: an exact [dateOfBirth], or a stated
/// number of years recorded on a given day.
class Age {
  const Age._unknown()
    : dateOfBirth = null,
      statedYears = null,
      statedOn = null;

  /// Known date of birth.
  const Age.fromDateOfBirth(DateTime date)
    : dateOfBirth = date,
      statedYears = null,
      statedOn = null;

  /// The patient said "about 40", written down on [on].
  const Age.stated(int years, {required DateTime on})
    : dateOfBirth = null,
      statedYears = years,
      statedOn = on;

  /// Neither known.
  static const Age unknown = Age._unknown();

  final DateTime? dateOfBirth;
  final int? statedYears;
  final DateTime? statedOn;

  bool get isKnown => dateOfBirth != null || statedYears != null;

  bool get isExact => dateOfBirth != null;

  /// Completed years as of [asOf]. `null` when nothing is known.
  ///
  /// For a stated age, the years that have passed since it was stated are
  /// added on, so a chart opened three years later does not still say 40.
  int? yearsAt(DateTime asOf) {
    final dob = dateOfBirth;
    if (dob != null) {
      var years = asOf.year - dob.year;
      final hadBirthday =
          asOf.month > dob.month ||
          (asOf.month == dob.month && asOf.day >= dob.day);
      if (!hadBirthday) years -= 1;
      return years < 0 ? null : years;
    }
    final stated = statedYears;
    final on = statedOn;
    if (stated == null || on == null) return null;
    var elapsed = asOf.year - on.year;
    final hadAnniversary =
        asOf.month > on.month || (asOf.month == on.month && asOf.day >= on.day);
    if (!hadAnniversary) elapsed -= 1;
    return stated + (elapsed < 0 ? 0 : elapsed);
  }

  /// `42 y` for a known date of birth, `~42 y` for a stated age, `age not
  /// recorded` for neither — so the screen never hides which it is.
  String labelAt(DateTime asOf) {
    final years = yearsAt(asOf);
    if (years == null) return 'age not recorded';
    return isExact ? '$years y' : '~$years y';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (dateOfBirth != null)
      'dateOfBirth': _dateOnly(dateOfBirth!)
    else if (statedYears != null) ...<String, dynamic>{
      'statedYears': statedYears,
      'statedOn': _dateOnly(statedOn!),
    },
  };

  static String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Age fromJson(Object? raw) {
    if (raw is! Map) return Age.unknown;
    final dob = raw['dateOfBirth'];
    if (dob is String) {
      final parsed = DateTime.tryParse(dob);
      if (parsed != null) return Age.fromDateOfBirth(parsed);
    }
    final years = raw['statedYears'];
    final on = raw['statedOn'];
    if (years is int && years >= 0 && on is String) {
      final parsed = DateTime.tryParse(on);
      if (parsed != null) return Age.stated(years, on: parsed);
    }
    return Age.unknown;
  }
}

/// The oldest age this app will accept, as a guard against a slipped finger
/// turning 45 into 450. Not a medical claim.
const int maxStatedAgeYears = 125;

/// A patient of this clinic.
class Patient {
  /// Throws [ArgumentError] on an empty id or a blank name. A record with no
  /// name cannot be found again, and an unfindable health record is worse than
  /// none.
  Patient({
    required this.id,
    required this.name,
    this.sex = Sex.preferNot,
    this.age = Age.unknown,
    this.phone = '',
    this.address = '',
    this.abha,
    required this.registeredAt,
    this.notes = '',
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'must not be empty');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be blank');
    }
  }

  final String id;

  /// As the clinic writes it, in whatever script. Not transliterated.
  final String name;

  final Sex sex;
  final Age age;

  /// Kept so the clinic can call about a result. The app never dials, never
  /// messages and never uploads it.
  final String phone;

  final String address;

  /// The ABHA identity recorded against this patient, if any. See `abha.dart`
  /// — recorded, never verified.
  final AbhaLink? abha;

  final DateTime registeredAt;

  /// Administrative notes: "comes with her son", "pays weekly". Clinical
  /// findings belong in a visit note, which cannot be edited.
  final String notes;

  bool get hasAbha => abha != null && !abha!.isEmpty;

  /// Everything an entry screen may change. Clinical history is untouchable
  /// and is not reachable from here.
  Patient copyWith({
    String? name,
    Sex? sex,
    Age? age,
    String? phone,
    String? address,
    Object? abha = _unset,
    String? notes,
  }) => Patient(
    id: id,
    name: name ?? this.name,
    sex: sex ?? this.sex,
    age: age ?? this.age,
    phone: phone ?? this.phone,
    address: address ?? this.address,
    abha: identical(abha, _unset) ? this.abha : abha as AbhaLink?,
    registeredAt: registeredAt,
    notes: notes ?? this.notes,
  );

  static const Object _unset = Object();

  /// True when [query] matches the name, the phone, or the ABHA number or
  /// address, with spacing and case ignored.
  ///
  /// The ABHA number is matched on its digits, so a doctor can type what is
  /// printed on the card — dashes and all — and still find the patient.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q)) return true;
    if (phone.replaceAll(RegExp(r'\s'), '').contains(q.replaceAll(' ', ''))) {
      return phone.isNotEmpty;
    }
    final link = abha;
    if (link != null) {
      final digits = AbhaNumber.stripSeparators(q);
      if (digits.isNotEmpty &&
          RegExp(r'^\d+$').hasMatch(digits) &&
          (link.number?.digits.contains(digits) ?? false)) {
        return true;
      }
      if (link.address?.value.contains(q) ?? false) return true;
    }
    return false;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'sex': sex.code,
    'age': age.toJson(),
    if (phone.isNotEmpty) 'phone': phone,
    if (address.isNotEmpty) 'address': address,
    if (abha != null) 'abha': abha!.toJson(),
    'registeredAt': registeredAt.toIso8601String(),
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Reads a patient back from storage, or `null` if the record is unusable.
  /// A chart with one corrupt patient still opens for everybody else.
  static Patient? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.trim().isEmpty) return null;
    final registeredAt = DateTime.tryParse(
      raw['registeredAt'] is String ? raw['registeredAt'] as String : '',
    );
    return Patient(
      id: id,
      name: name,
      sex: Sex.fromCode(raw['sex'] as String?),
      age: Age.fromJson(raw['age']),
      phone: raw['phone'] is String ? raw['phone'] as String : '',
      address: raw['address'] is String ? raw['address'] as String : '',
      abha: AbhaLink.fromJson(raw['abha']),
      registeredAt:
          registeredAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      notes: raw['notes'] is String ? raw['notes'] as String : '',
    );
  }
}
