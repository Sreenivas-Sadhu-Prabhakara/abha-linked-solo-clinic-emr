/// The whole clinic: its patients, their records, and the disclosure register.
///
/// Immutable. Every change returns a new [Chart], which keeps the queries pure
/// and makes the store a single assignment. The append-only guarantees live in
/// [RecordLog]; this class is what holds a log and a patient list together and
/// enforces the one rule that spans both — a record may only be written for a
/// patient who exists.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'abha.dart';
import 'disclosure.dart';
import 'patient.dart';
import 'records.dart';

/// The clinic's own details, written on every record and every printout.
class ClinicProfile {
  const ClinicProfile({
    this.doctorName = '',
    this.clinicName = '',
    this.registrationNumber = '',
  });

  /// The doctor, as it should appear on a record.
  final String doctorName;

  final String clinicName;

  /// The doctor's state medical council registration number, as they enter
  /// it. This app does not know the format of any council's numbers and does
  /// not check it — it is printed as typed. Check the current requirement for
  /// what must appear on a prescription with your own council.
  final String registrationNumber;

  bool get isNamed => doctorName.trim().isNotEmpty;

  ClinicProfile copyWith({
    String? doctorName,
    String? clinicName,
    String? registrationNumber,
  }) => ClinicProfile(
    doctorName: doctorName ?? this.doctorName,
    clinicName: clinicName ?? this.clinicName,
    registrationNumber: registrationNumber ?? this.registrationNumber,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (doctorName.isNotEmpty) 'doctorName': doctorName,
    if (clinicName.isNotEmpty) 'clinicName': clinicName,
    if (registrationNumber.isNotEmpty)
      'registrationNumber': registrationNumber,
  };

  static ClinicProfile fromJson(Object? raw) {
    if (raw is! Map) return const ClinicProfile();
    String str(String key) {
      final v = raw[key];
      return v is String ? v : '';
    }

    return ClinicProfile(
      doctorName: str('doctorName'),
      clinicName: str('clinicName'),
      registrationNumber: str('registrationNumber'),
    );
  }
}

/// A patient plus the few counts the list screen needs, worked out once.
class PatientSummary {
  const PatientSummary({
    required this.patient,
    required this.recordCount,
    required this.amendmentCount,
    this.lastSeen,
  });

  final Patient patient;

  /// Current versions only — what the chart shows as standing.
  final int recordCount;

  /// How many of this patient's records are corrections of an earlier one.
  final int amendmentCount;

  /// The latest encounter date among the records that stand, or `null`.
  final DateTime? lastSeen;
}

/// Everything the app holds.
class Chart {
  const Chart({
    this.patients = const <Patient>[],
    this.records = RecordLog.empty,
    this.disclosures = const <Disclosure>[],
    this.profile = const ClinicProfile(),
  });

  static const Chart empty = Chart();

  final List<Patient> patients;
  final RecordLog records;

  /// Append-only, oldest first.
  final List<Disclosure> disclosures;

  final ClinicProfile profile;

  // ---------------------------------------------------------------- queries

  Patient? patientById(String id) {
    for (final p in patients) {
      if (p.id == id) return p;
    }
    return null;
  }

  bool hasPatient(String id) => patientById(id) != null;

  /// The patient already holding this ABHA number, if any.
  ///
  /// Two patients with the same ABHA number is almost always one patient
  /// registered twice, which in a health record is a real danger: half the
  /// history ends up on each. The store uses this to warn before linking.
  Patient? patientWithAbhaNumber(AbhaNumber number) {
    for (final p in patients) {
      if (p.abha?.number == number) return p;
    }
    return null;
  }

  /// Patients matching [query], most recently seen first, then by name.
  ///
  /// An empty query returns everybody. Matching covers name, phone and the
  /// ABHA number or address — see [Patient.matches].
  List<PatientSummary> search(String query) {
    final out = <PatientSummary>[];
    for (final p in patients) {
      if (!p.matches(query)) continue;
      final current = records.currentFor(p.id);
      DateTime? lastSeen;
      for (final v in current) {
        final at = v.record.encounterAt;
        if (lastSeen == null || at.isAfter(lastSeen)) lastSeen = at;
      }
      out.add(
        PatientSummary(
          patient: p,
          recordCount: current.length,
          amendmentCount: records
              .allFor(p.id)
              .where((r) => r.isAmendment)
              .length,
          lastSeen: lastSeen,
        ),
      );
    }
    out.sort((a, b) {
      final al = a.lastSeen;
      final bl = b.lastSeen;
      if (al != null && bl != null && !al.isAtSameMomentAs(bl)) {
        return bl.compareTo(al);
      }
      if (al == null && bl != null) return 1;
      if (al != null && bl == null) return -1;
      return a.patient.name.toLowerCase().compareTo(
        b.patient.name.toLowerCase(),
      );
    });
    return out;
  }

  /// How many patients have an ABHA number or address recorded.
  int get patientsWithAbha => patients.where((p) => p.hasAbha).length;

  /// Records whose stated visit date falls on [day], newest first — the
  /// clinic's day list.
  List<RecordVersion> recordsOn(DateTime day) {
    final out = <RecordVersion>[];
    for (final p in patients) {
      for (final v in records.currentFor(p.id)) {
        final at = v.record.encounterAt;
        if (at.year == day.year &&
            at.month == day.month &&
            at.day == day.day) {
          out.add(v);
        }
      }
    }
    out.sort((a, b) => b.record.recordedAt.compareTo(a.record.recordedAt));
    return out;
  }

  /// The disclosure register for one patient, newest first.
  List<Disclosure> disclosuresFor(String patientId) {
    final mine = disclosures.where((d) => d.patientId == patientId).toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return mine;
  }

  // --------------------------------------------------------------- mutation

  /// Adds [patient], or replaces the demographics of the existing record with
  /// the same id.
  ///
  /// Demographics only. A patient's clinical records are in [records] and this
  /// cannot touch them: replacing a patient here leaves every note and
  /// prescription exactly where it was.
  Chart withPatient(Patient patient) {
    final next = patients.map((p) => p.id == patient.id ? patient : p).toList();
    if (!next.any((p) => p.id == patient.id)) next.add(patient);
    return copyWith(patients: next);
  }

  /// Appends one clinical record. Throws [StateError] if [RecordLog] refuses
  /// it — see [RecordLog.refusalFor] for every reason it might.
  Chart withRecord(ClinicalRecord record) =>
      copyWith(records: records.append(record, patientExists: hasPatient));

  /// Why [record] cannot be appended, or `null`.
  RecordRefusal? refusalFor(ClinicalRecord record) =>
      records.refusalFor(record, patientExists: hasPatient);

  /// Adds one line to the disclosure register.
  Chart withDisclosure(Disclosure disclosure) {
    if (!hasPatient(disclosure.patientId)) {
      throw StateError(RecordRefusal.unknownPatient.message);
    }
    return copyWith(
      disclosures: <Disclosure>[...disclosures, disclosure],
    );
  }

  Chart copyWith({
    List<Patient>? patients,
    RecordLog? records,
    List<Disclosure>? disclosures,
    ClinicProfile? profile,
  }) => Chart(
    patients: patients ?? this.patients,
    records: records ?? this.records,
    disclosures: disclosures ?? this.disclosures,
    profile: profile ?? this.profile,
  );

  // There is deliberately no `withoutRecord` and no `withoutPatient`.
  //
  // Removing a patient would orphan or destroy clinical records that are
  // append-only by design, and "delete this one note" is exactly the operation
  // this app exists to refuse. The only erasure the app offers is deleting the
  // entire local store at once, from settings, which the doctor confirms and
  // which is visibly all-or-nothing.

  // -------------------------------------------------------------- storage

  /// The storage format version. Bumped only when the shape changes, so a
  /// future reader can migrate instead of guessing.
  static const int formatVersion = 1;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': formatVersion,
    'profile': profile.toJson(),
    'patients': patients.map((p) => p.toJson()).toList(),
    'records': records.toJson(),
    'disclosures': disclosures.map((d) => d.toJson()).toList(),
    // A note to whoever opens this file outside the app. It is data, not a
    // claim the app makes about itself anywhere else.
    'abdm': 'not connected; ABHA identifiers here are recorded locally and '
        'are not verified with ABDM',
  };

  /// Reads the chart back.
  ///
  /// Anything unusable is skipped rather than failing the whole load — a
  /// doctor opening the app with a patient in front of them cannot act on a
  /// parse error. What was skipped is counted and returned so the UI can say
  /// so plainly instead of showing a short chart as a complete one.
  static ({Chart chart, int droppedPatients, int droppedRecords}) fromJson(
    Object? raw,
  ) {
    if (raw is! Map) {
      return (chart: Chart.empty, droppedPatients: 0, droppedRecords: 0);
    }

    final patients = <Patient>[];
    var droppedPatients = 0;
    final rawPatients = raw['patients'];
    if (rawPatients is List) {
      for (final item in rawPatients) {
        final p = Patient.fromJson(item);
        if (p == null || patients.any((x) => x.id == p.id)) {
          droppedPatients++;
          continue;
        }
        patients.add(p);
      }
    }

    final ids = patients.map((p) => p.id).toSet();
    final read = RecordLog.fromJson(raw['records']);
    // A record whose patient is gone cannot be shown under anyone, but it is
    // still counted as dropped so the number on screen is the truth.
    final kept = read.log.records
        .where((r) => ids.contains(r.patientId))
        .toList();
    final droppedRecords =
        read.dropped + (read.log.records.length - kept.length);

    final disclosures = <Disclosure>[];
    final rawDisclosures = raw['disclosures'];
    if (rawDisclosures is List) {
      for (final item in rawDisclosures) {
        final d = Disclosure.fromJson(item);
        if (d != null && ids.contains(d.patientId)) disclosures.add(d);
      }
    }

    return (
      chart: Chart(
        patients: patients,
        records: RecordLog(kept),
        disclosures: disclosures,
        profile: ClinicProfile.fromJson(raw['profile']),
      ),
      droppedPatients: droppedPatients,
      droppedRecords: droppedRecords,
    );
  }
}
