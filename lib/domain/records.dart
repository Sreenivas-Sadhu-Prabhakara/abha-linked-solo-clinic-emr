/// Clinical records and the append-only rules that govern them.
///
/// A visit note and a prescription are legally significant documents. Once one
/// has been written, a doctor may not quietly change it later: if the record
/// said "no drug allergy" on Tuesday and a reaction happened on Wednesday,
/// what matters in any review is what the record said **on Tuesday**.
///
/// So this file gives the chart the properties of a bound paper casebook:
///
/// * **Nothing is edited.** [ClinicalRecord] has no setters, no `copyWith`
///   and no update path. [RecordLog] has no delete and no replace.
/// * **A correction is a new entry.** [RecordLog.amend] appends a record that
///   names the one it supersedes and the reason, and the original stays
///   readable forever. Both are shown, with the amendment marked.
/// * **Only the latest version can be amended**, so the history is a chain and
///   never a fork, and it is always clear which version stands.
/// * **Nothing is back-dated.** Every record carries two times.
///   [ClinicalRecord.recordedAt] is when it was written into this app, set by
///   the caller from the clock and never afterwards changeable, and an
///   amendment's may not precede the record it corrects.
///   [ClinicalRecord.encounterAt] is the clinical date the doctor states —
///   writing up yesterday's visit is normal practice — and may not be in the
///   future. Every version shows both, so a reader can see when a note was
///   written as well as what it is about.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'prescription.dart';

/// The kinds of record this app keeps.
enum RecordKind {
  visitNote('visit', 'Visit note'),
  prescription('rx', 'Prescription');

  const RecordKind(this.code, this.label);

  final String code;
  final String label;

  static RecordKind? fromCode(String? code) {
    for (final k in RecordKind.values) {
      if (k.code == code) return k;
    }
    return null;
  }
}

/// Why the log would not accept a record. Every one of these is a bug or a
/// mis-use caught before anything is written, not a user typo.
enum RecordRefusal {
  duplicateId,
  unknownPatient,
  amendsUnknownRecord,
  amendsOtherPatient,
  amendsOtherKind,
  amendsSupersededRecord,
  amendsItself,
  amendmentPredatesOriginal,
  amendmentNeedsReason,
  reasonWithoutAmendment;

  String get message {
    switch (this) {
      case RecordRefusal.duplicateId:
        return 'A record with this id is already in the chart.';
      case RecordRefusal.unknownPatient:
        return 'There is no patient with this id.';
      case RecordRefusal.amendsUnknownRecord:
        return 'The record being amended is not in the chart.';
      case RecordRefusal.amendsOtherPatient:
        return 'A record cannot amend another patient\'s record.';
      case RecordRefusal.amendsOtherKind:
        return 'A visit note cannot amend a prescription, or the reverse.';
      case RecordRefusal.amendsSupersededRecord:
        return 'That version has already been amended. Amend the current '
            'version instead, so the history stays a single chain.';
      case RecordRefusal.amendsItself:
        return 'A record cannot amend itself.';
      case RecordRefusal.amendmentPredatesOriginal:
        return 'An amendment cannot be recorded before the record it corrects.';
      case RecordRefusal.amendmentNeedsReason:
        return 'An amendment must say why it was made.';
      case RecordRefusal.reasonWithoutAmendment:
        return 'Only an amendment carries an amendment reason.';
    }
  }
}

/// What every clinical record carries, whatever its kind.
abstract class ClinicalRecord {
  /// Throws [ArgumentError] when the two timestamps or the amendment fields
  /// are inconsistent. These are invariants of the record itself; the
  /// cross-record rules live in [RecordLog].
  ClinicalRecord({
    required this.id,
    required this.patientId,
    required this.encounterAt,
    required this.recordedAt,
    required this.authorName,
    this.amends,
    this.amendmentReason = '',
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'must not be empty');
    }
    if (patientId.isEmpty) {
      throw ArgumentError.value(patientId, 'patientId', 'must not be empty');
    }
    if (encounterAt.isAfter(recordedAt)) {
      throw ArgumentError.value(
        encounterAt,
        'encounterAt',
        'a visit cannot be dated after the moment it was written down',
      );
    }
    if (amends != null && amendmentReason.trim().isEmpty) {
      throw ArgumentError.value(
        amendmentReason,
        'amendmentReason',
        'an amendment must say why it was made',
      );
    }
    if (amends == null && amendmentReason.trim().isNotEmpty) {
      throw ArgumentError.value(
        amendmentReason,
        'amendmentReason',
        'only an amendment carries a reason',
      );
    }
  }

  final String id;
  final String patientId;

  /// The clinical date: when the patient was actually seen. Stated by the
  /// doctor, may be in the past, never in the future.
  final DateTime encounterAt;

  /// When this record was written into the app. Set from the clock at the
  /// moment of writing and never changed afterwards — not by an amendment, not
  /// by anything.
  final DateTime recordedAt;

  /// Who wrote it, as entered in settings. One clinic, one doctor, but the
  /// name belongs on the record.
  final String authorName;

  /// The id of the record this one supersedes, or `null` for an original.
  final String? amends;

  /// Why the amendment was made. Required on an amendment, empty otherwise.
  final String amendmentReason;

  RecordKind get kind;

  /// A one-line description for a timeline row.
  String get summary;

  /// Whether this record corrects an earlier one.
  bool get isAmendment => amends != null;

  /// Fields common to every stored record.
  Map<String, dynamic> _baseJson() => <String, dynamic>{
    'id': id,
    'kind': kind.code,
    'patientId': patientId,
    'encounterAt': encounterAt.toIso8601String(),
    'recordedAt': recordedAt.toIso8601String(),
    'authorName': authorName,
    if (amends != null) 'amends': amends,
    if (amendmentReason.isNotEmpty) 'amendmentReason': amendmentReason,
  };

  Map<String, dynamic> toJson();

  /// Reads any record back, dispatching on its stored kind. Returns `null`
  /// when the stored record is unusable.
  static ClinicalRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    switch (RecordKind.fromCode(raw['kind'] as String?)) {
      case RecordKind.visitNote:
        return VisitNote.fromJson(raw);
      case RecordKind.prescription:
        return Prescription.fromJson(raw);
      case null:
        return null;
    }
  }

  /// The parts of [raw] every record shares, or `null` if any is unusable.
  static ({
    String id,
    String patientId,
    DateTime encounterAt,
    DateTime recordedAt,
    String authorName,
    String? amends,
    String amendmentReason,
  })?
  _readBase(Map<dynamic, dynamic> raw) {
    final id = raw['id'];
    final patientId = raw['patientId'];
    if (id is! String || id.isEmpty) return null;
    if (patientId is! String || patientId.isEmpty) return null;
    final recordedAt = DateTime.tryParse(
      raw['recordedAt'] is String ? raw['recordedAt'] as String : '',
    );
    if (recordedAt == null) return null;
    final encounterAt =
        DateTime.tryParse(
          raw['encounterAt'] is String ? raw['encounterAt'] as String : '',
        ) ??
        recordedAt;
    final amends = raw['amends'];
    final reason = raw['amendmentReason'];
    final amendsId = amends is String && amends.isNotEmpty ? amends : null;
    final reasonText = reason is String ? reason : '';
    // A stored amendment with no reason, or a reason with nothing amended,
    // would throw in the constructor. Repair it into the shape that keeps the
    // most truth: the link matters more than the sentence.
    return (
      id: id,
      patientId: patientId,
      encounterAt: encounterAt.isAfter(recordedAt) ? recordedAt : encounterAt,
      recordedAt: recordedAt,
      authorName: raw['authorName'] is String
          ? raw['authorName'] as String
          : '',
      amends: amendsId,
      amendmentReason: amendsId == null
          ? ''
          : (reasonText.trim().isEmpty
                ? 'Reason not recorded (restored from storage)'
                : reasonText),
    );
  }
}

/// What the doctor saw and decided at one visit.
class VisitNote extends ClinicalRecord {
  /// Throws [ArgumentError] when the note says nothing at all: a record with
  /// no complaint, no findings and no diagnosis is noise in a casebook that
  /// cannot be edited.
  VisitNote({
    required super.id,
    required super.patientId,
    required super.encounterAt,
    required super.recordedAt,
    required super.authorName,
    super.amends,
    super.amendmentReason,
    this.complaint = '',
    this.findings = '',
    this.diagnosis = '',
    this.advice = '',
    this.followUp = '',
  }) {
    if (complaint.trim().isEmpty &&
        findings.trim().isEmpty &&
        diagnosis.trim().isEmpty) {
      throw ArgumentError(
        'a visit note needs at least a complaint, findings or a diagnosis',
      );
    }
  }

  /// Why the patient came.
  final String complaint;

  /// Examination findings, vitals as written.
  final String findings;

  /// The doctor's assessment. Free text — this app has no code list and does
  /// not pretend to map to ICD-10 or SNOMED.
  final String diagnosis;

  /// What the patient was told.
  final String advice;

  /// `review in 5 days`, `only if worse`.
  final String followUp;

  @override
  RecordKind get kind => RecordKind.visitNote;

  @override
  String get summary {
    for (final field in <String>[diagnosis, complaint, findings]) {
      if (field.trim().isNotEmpty) return field.trim();
    }
    return 'Visit note';
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ..._baseJson(),
    if (complaint.isNotEmpty) 'complaint': complaint,
    if (findings.isNotEmpty) 'findings': findings,
    if (diagnosis.isNotEmpty) 'diagnosis': diagnosis,
    if (advice.isNotEmpty) 'advice': advice,
    if (followUp.isNotEmpty) 'followUp': followUp,
  };

  static VisitNote? fromJson(Map<dynamic, dynamic> raw) {
    final base = ClinicalRecord._readBase(raw);
    if (base == null) return null;
    String str(String key) {
      final v = raw[key];
      return v is String ? v : '';
    }

    if (str('complaint').trim().isEmpty &&
        str('findings').trim().isEmpty &&
        str('diagnosis').trim().isEmpty) {
      return null;
    }
    return VisitNote(
      id: base.id,
      patientId: base.patientId,
      encounterAt: base.encounterAt,
      recordedAt: base.recordedAt,
      authorName: base.authorName,
      amends: base.amends,
      amendmentReason: base.amendmentReason,
      complaint: str('complaint'),
      findings: str('findings'),
      diagnosis: str('diagnosis'),
      advice: str('advice'),
      followUp: str('followUp'),
    );
  }
}

/// The medicines prescribed at one visit.
class Prescription extends ClinicalRecord {
  /// Throws [ArgumentError] on an empty prescription.
  Prescription({
    required super.id,
    required super.patientId,
    required super.encounterAt,
    required super.recordedAt,
    required super.authorName,
    super.amends,
    super.amendmentReason,
    required List<PrescribedDrug> drugs,
    this.notes = '',
    this.unreadableDrugLines = 0,
  }) : drugs = List<PrescribedDrug>.unmodifiable(drugs) {
    if (drugs.isEmpty) {
      throw ArgumentError('a prescription needs at least one medicine');
    }
  }

  /// The medicine lines, in the order the doctor wrote them. Unmodifiable:
  /// changing a prescription means writing an amendment.
  final List<PrescribedDrug> drugs;

  /// Anything that is not a medicine line: `review if fever persists`.
  final String notes;

  /// How many stored medicine lines could not be read back as dispensable.
  ///
  /// Normally zero. When it is not, the chart says so on the record instead of
  /// showing a shorter prescription as though it were whole — a silently
  /// shortened prescription is the one failure a pharmacist cannot catch. The
  /// count itself is stored, so it survives the next save.
  final int unreadableDrugLines;

  bool get isComplete => unreadableDrugLines == 0;

  @override
  RecordKind get kind => RecordKind.prescription;

  @override
  String get summary => drugs.map((d) => d.drug).join(', ');

  /// The dispensing fingerprints of every line, in order. Equality of this
  /// across a save and a reload is what [test/prescription_test.dart] checks.
  List<String> get dispensingFingerprints =>
      drugs.map((d) => d.dispensingFingerprint).toList();

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ..._baseJson(),
    'drugs': drugs.map((d) => d.toJson()).toList(),
    if (notes.isNotEmpty) 'notes': notes,
    if (unreadableDrugLines > 0) 'unreadableDrugLines': unreadableDrugLines,
  };

  static Prescription? fromJson(Map<dynamic, dynamic> raw) {
    final base = ClinicalRecord._readBase(raw);
    if (base == null) return null;
    final rawDrugs = raw['drugs'];
    if (rawDrugs is! List || rawDrugs.isEmpty) return null;
    final drugs = <PrescribedDrug>[];
    var unreadable = raw['unreadableDrugLines'] is int
        ? raw['unreadableDrugLines'] as int
        : 0;
    for (final item in rawDrugs) {
      final drug = PrescribedDrug.fromJson(item);
      if (drug == null) {
        unreadable++;
      } else {
        drugs.add(drug);
      }
    }
    // Nothing dispensable left: do not show an empty prescription as a record.
    if (drugs.isEmpty) return null;
    return Prescription(
      id: base.id,
      patientId: base.patientId,
      encounterAt: base.encounterAt,
      recordedAt: base.recordedAt,
      authorName: base.authorName,
      amends: base.amends,
      amendmentReason: base.amendmentReason,
      drugs: drugs,
      notes: raw['notes'] is String ? raw['notes'] as String : '',
      unreadableDrugLines: unreadable < 0 ? 0 : unreadable,
    );
  }
}

/// One record together with where it sits in its amendment chain.
class RecordVersion {
  const RecordVersion({
    required this.record,
    required this.version,
    required this.versionCount,
    required this.supersededBy,
  });

  final ClinicalRecord record;

  /// 1 for the original, 2 for its first amendment, and so on.
  final int version;

  /// How many versions the chain holds in total.
  final int versionCount;

  /// The id of the record that supersedes this one, or `null` when this is the
  /// version that stands.
  final String? supersededBy;

  bool get isCurrent => supersededBy == null;

  bool get isOnlyVersion => versionCount == 1;

  /// `Amended · version 2 of 3` — the line a timeline row shows so a reader
  /// never has to work out whether they are looking at the current text.
  String get versionLabel {
    if (isOnlyVersion) return 'Version 1 of 1';
    final standing = isCurrent ? ' · current' : ' · superseded';
    return 'Version $version of $versionCount$standing';
  }
}

/// Every clinical record in the clinic, in the order it was written.
///
/// Immutable. [append] and [amend] return a new log, which keeps the queries
/// below pure and makes the store a single assignment.
class RecordLog {
  const RecordLog([this.records = const <ClinicalRecord>[]]);

  static const RecordLog empty = RecordLog();

  /// Append order: index 0 was written first. Never reordered, never pruned.
  final List<ClinicalRecord> records;

  int get length => records.length;

  bool get isEmpty => records.isEmpty;

  ClinicalRecord? byId(String id) {
    for (final r in records) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// The record that amends [id], or `null` when [id] is the version that
  /// stands.
  ClinicalRecord? amendmentOf(String id) {
    for (final r in records) {
      if (r.amends == id) return r;
    }
    return null;
  }

  /// Whether [id] is the version of its chain that currently stands.
  bool isCurrent(String id) => byId(id) != null && amendmentOf(id) == null;

  /// The whole chain [id] belongs to, oldest version first.
  ///
  /// Walks back to the original and forward to the version that stands, so it
  /// returns the same list whichever version it is given. An empty list means
  /// there is no such record.
  List<ClinicalRecord> chainOf(String id) {
    final start = byId(id);
    if (start == null) return const <ClinicalRecord>[];

    // Back to the original. Each walk keeps its own visited set: sharing one
    // would make the backward walk's ids stop the forward walk, and a chain
    // read from its newest end would come back one version short. The sets
    // exist only to stop a corrupted file whose `amends` links form a cycle
    // from hanging the app.
    var first = start;
    final walkedBack = <String>{first.id};
    while (first.amends != null) {
      final parent = byId(first.amends!);
      if (parent == null || !walkedBack.add(parent.id)) break;
      first = parent;
    }

    final chain = <ClinicalRecord>[first];
    final walkedForward = <String>{first.id};
    var next = amendmentOf(first.id);
    while (next != null && walkedForward.add(next.id)) {
      chain.add(next);
      next = amendmentOf(next.id);
    }
    return chain;
  }

  /// [id] wrapped with its position in its chain, or `null` if unknown.
  RecordVersion? versionOf(String id) {
    final chain = chainOf(id);
    if (chain.isEmpty) return null;
    final index = chain.indexWhere((r) => r.id == id);
    if (index < 0) return null;
    return RecordVersion(
      record: chain[index],
      version: index + 1,
      versionCount: chain.length,
      supersededBy: index + 1 < chain.length ? chain[index + 1].id : null,
    );
  }

  /// The versions that stand for one patient, newest encounter first.
  ///
  /// Superseded versions are not here — they are reached through the chain on
  /// the record itself, which is where a reader expects a correction history.
  /// Ties on encounter date are broken by when the record was written, so the
  /// order never shuffles between builds.
  List<RecordVersion> currentFor(String patientId, {RecordKind? kind}) {
    final out = <RecordVersion>[];
    for (final r in records) {
      if (r.patientId != patientId) continue;
      if (kind != null && r.kind != kind) continue;
      if (!isCurrent(r.id)) continue;
      final version = versionOf(r.id);
      if (version != null) out.add(version);
    }
    out.sort((a, b) {
      final byEncounter = b.record.encounterAt.compareTo(a.record.encounterAt);
      if (byEncounter != 0) return byEncounter;
      return b.record.recordedAt.compareTo(a.record.recordedAt);
    });
    return out;
  }

  /// Every record ever written for one patient, including superseded
  /// versions, newest written first. This is the audit view.
  List<ClinicalRecord> allFor(String patientId) {
    final mine = records.where((r) => r.patientId == patientId).toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return mine;
  }

  int countFor(String patientId) =>
      records.where((r) => r.patientId == patientId).length;

  /// Why [record] cannot be appended, or `null` when it can.
  ///
  /// [patientExists] is asked instead of holding a patient list here, so the
  /// log stays about records only.
  RecordRefusal? refusalFor(
    ClinicalRecord record, {
    required bool Function(String patientId) patientExists,
  }) {
    if (byId(record.id) != null) return RecordRefusal.duplicateId;
    if (!patientExists(record.patientId)) return RecordRefusal.unknownPatient;

    final amends = record.amends;
    if (amends == null) {
      return record.amendmentReason.trim().isEmpty
          ? null
          : RecordRefusal.reasonWithoutAmendment;
    }
    if (record.amendmentReason.trim().isEmpty) {
      return RecordRefusal.amendmentNeedsReason;
    }
    if (amends == record.id) return RecordRefusal.amendsItself;
    final original = byId(amends);
    if (original == null) return RecordRefusal.amendsUnknownRecord;
    if (original.patientId != record.patientId) {
      return RecordRefusal.amendsOtherPatient;
    }
    if (original.kind != record.kind) return RecordRefusal.amendsOtherKind;
    if (amendmentOf(amends) != null) {
      return RecordRefusal.amendsSupersededRecord;
    }
    if (record.recordedAt.isBefore(original.recordedAt)) {
      return RecordRefusal.amendmentPredatesOriginal;
    }
    return null;
  }

  /// Adds one record to the end of the log.
  ///
  /// Throws [StateError] when [refusalFor] refuses it. There is no path that
  /// changes or removes a record that is already here, and there is no
  /// argument that would create one.
  RecordLog append(
    ClinicalRecord record, {
    required bool Function(String patientId) patientExists,
  }) {
    final refusal = refusalFor(record, patientExists: patientExists);
    if (refusal != null) {
      throw StateError(refusal.message);
    }
    return RecordLog(<ClinicalRecord>[...records, record]);
  }

  // -------------------------------------------------------------- storage

  List<Map<String, dynamic>> toJson() =>
      records.map((r) => r.toJson()).toList();

  /// Reads the log back. Unusable records are skipped and counted by
  /// [dropped], so the caller can tell the doctor that part of the casebook
  /// would not open rather than showing a short chart as a whole one.
  static ({RecordLog log, int dropped}) fromJson(Object? raw) {
    if (raw is! List) return (log: RecordLog.empty, dropped: 0);
    final out = <ClinicalRecord>[];
    final ids = <String>{};
    var dropped = 0;
    for (final item in raw) {
      final record = ClinicalRecord.fromJson(item);
      if (record == null || !ids.add(record.id)) {
        dropped++;
        continue;
      }
      out.add(record);
    }
    return (log: RecordLog(out), dropped: dropped);
  }
}
