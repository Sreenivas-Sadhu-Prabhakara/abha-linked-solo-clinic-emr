/// One line of a prescription, and the rules that keep it dispensable.
///
/// A pharmacist reads four things off a prescription line and acts on them:
/// the **drug**, its **strength**, the **dose** and the **duration**. If any
/// one of them changes between being written and being read — by a rounding
/// step, a dropped unit, a trimmed character — the patient gets the wrong
/// medicine. So those four are treated here as a single unit that must survive
/// being written to storage and read back **character for character**.
///
/// Two rules follow from that, and they are the whole design of this file:
///
/// 1. **Strength and dose are never parsed into a number.** `0.5 mg` is stored
///    as the text `0.5 mg`. A binary `double` cannot hold 0.5 exactly in every
///    arithmetic path, and no part of this app has any reason to do arithmetic
///    on a dose, so it never converts one. The shape is *checked* with a
///    regular expression; the text is *kept* as typed, with nothing but
///    outside whitespace removed.
/// 2. **An incomplete line cannot exist.** The constructor throws rather than
///    letting a drug with no dose reach the chart, because a prescription that
///    says "Amoxicillin 500 mg" and nothing else is one a pharmacist has to
///    guess at.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Which of a prescription line's fields is wrong.
enum DrugProblem {
  drugMissing,
  strengthMissing,
  strengthShape,
  doseMissing,
  durationMissing,
  frequencyMissing;

  String get message {
    switch (this) {
      case DrugProblem.drugMissing:
        return 'Name the medicine.';
      case DrugProblem.strengthMissing:
        return 'Give the strength, e.g. 500 mg, 5 mg/5 ml, 2.5 mg.';
      case DrugProblem.strengthShape:
        return 'Write the strength as a number and a unit, e.g. 500 mg, '
            '5 mg/5 ml, 0.5 mg.';
      case DrugProblem.doseMissing:
        return 'Give the dose, e.g. 1 tablet, 5 ml.';
      case DrugProblem.frequencyMissing:
        return 'Give the frequency, e.g. twice a day, 1-0-1.';
      case DrugProblem.durationMissing:
        return 'Give the duration, e.g. 5 days.';
    }
  }
}

/// A number with a unit, optionally per another number with a unit:
/// `500 mg`, `5mg/5ml`, `0.5 mg`, `2 g`, `40 mg/ml`.
///
/// Decimal points are allowed and kept as written. The pattern deliberately
/// does not know a list of units — a clinic writes `IU`, `mcg`, `µg`, `%`,
/// `MIU` and more, and rejecting an unknown unit would stop a real
/// prescription being written.
final RegExp _strengthShape = RegExp(
  r'^\d+(\.\d+)?\s*[^\s/\d][^/]*?(\s*/\s*\d*(\.\d+)?\s*[^\s/\d][^/]*?)?$',
);

/// One medicine on a prescription.
class PrescribedDrug {
  /// Throws [ArgumentError] when any dispensing-relevant field is missing or
  /// misshapen; use [problemWith] first to show the doctor what is wrong.
  ///
  /// Every field is stored with only its outer whitespace removed. Nothing is
  /// case-folded, rounded, reordered or abbreviated, so what the pharmacist
  /// reads is exactly what the doctor typed.
  PrescribedDrug({
    required String drug,
    required String strength,
    required String dose,
    required String frequency,
    required String duration,
    String form = '',
    String route = '',
    String instructions = '',
  }) : drug = drug.trim(),
       strength = strength.trim(),
       dose = dose.trim(),
       frequency = frequency.trim(),
       duration = duration.trim(),
       form = form.trim(),
       route = route.trim(),
       instructions = instructions.trim() {
    final problem = problemWith(
      drug: drug,
      strength: strength,
      dose: dose,
      frequency: frequency,
      duration: duration,
    );
    if (problem != null) {
      throw ArgumentError(problem.message);
    }
  }

  /// The medicine, as written. Generic or brand — the app does not have a drug
  /// database and does not pretend to correct a name.
  final String drug;

  /// `500 mg`, `5 mg/5 ml`. Text, never a number.
  final String strength;

  /// What the patient takes at one time: `1 tablet`, `5 ml`, `2 puffs`.
  final String dose;

  /// How often: `twice a day`, `1-0-1`, `at night`, `SOS`.
  final String frequency;

  /// How long: `5 days`, `2 weeks`, `continue`.
  final String duration;

  /// Tablet, capsule, syrup, drops. Optional.
  final String form;

  /// Oral, topical, inhaled. Optional.
  final String route;

  /// `after food`, `do not drive`. Optional.
  final String instructions;

  /// The four fields a pharmacist dispenses on, joined with a separator that
  /// cannot occur inside them.
  ///
  /// Used by [test/prescription_test.dart] to assert that a round trip through
  /// storage changes nothing, and by the share bundle so a receiving system
  /// can check the same thing.
  String get dispensingFingerprint =>
      <String>[drug, strength, dose, duration].join('\u001f');

  /// One line, the way it is written on a paper prescription.
  String get asLine {
    final head = <String>[
      drug,
      if (form.isNotEmpty) form,
      strength,
    ].join(' ');
    final tail = <String>[
      dose,
      frequency,
      'for $duration',
      if (route.isNotEmpty) route,
      if (instructions.isNotEmpty) instructions,
    ].join(' · ');
    return '$head — $tail';
  }

  /// The first problem with these fields, or `null` when the line is
  /// dispensable.
  static DrugProblem? problemWith({
    required String drug,
    required String strength,
    required String dose,
    required String frequency,
    required String duration,
  }) {
    if (drug.trim().isEmpty) return DrugProblem.drugMissing;
    if (strength.trim().isEmpty) return DrugProblem.strengthMissing;
    if (!_strengthShape.hasMatch(strength.trim())) {
      return DrugProblem.strengthShape;
    }
    if (dose.trim().isEmpty) return DrugProblem.doseMissing;
    if (frequency.trim().isEmpty) return DrugProblem.frequencyMissing;
    if (duration.trim().isEmpty) return DrugProblem.durationMissing;
    return null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'drug': drug,
    'strength': strength,
    'dose': dose,
    'frequency': frequency,
    'duration': duration,
    if (form.isNotEmpty) 'form': form,
    if (route.isNotEmpty) 'route': route,
    if (instructions.isNotEmpty) 'instructions': instructions,
  };

  /// Reads one line back.
  ///
  /// Returns `null` only when the stored line is not dispensable — which, for
  /// a prescription, is the right answer: a half-readable drug line must not
  /// be shown as if it were whole. The caller counts what it dropped and says
  /// so, rather than silently showing a shorter prescription.
  static PrescribedDrug? fromJson(Object? raw) {
    if (raw is! Map) return null;
    String str(String key) {
      final v = raw[key];
      return v is String ? v : '';
    }

    if (problemWith(
          drug: str('drug'),
          strength: str('strength'),
          dose: str('dose'),
          frequency: str('frequency'),
          duration: str('duration'),
        ) !=
        null) {
      return null;
    }
    return PrescribedDrug(
      drug: str('drug'),
      strength: str('strength'),
      dose: str('dose'),
      frequency: str('frequency'),
      duration: str('duration'),
      form: str('form'),
      route: str('route'),
      instructions: str('instructions'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PrescribedDrug &&
      other.drug == drug &&
      other.strength == strength &&
      other.dose == dose &&
      other.frequency == frequency &&
      other.duration == duration &&
      other.form == form &&
      other.route == route &&
      other.instructions == instructions;

  @override
  int get hashCode => Object.hash(
    drug,
    strength,
    dose,
    frequency,
    duration,
    form,
    route,
    instructions,
  );

  @override
  String toString() => asLine;
}
