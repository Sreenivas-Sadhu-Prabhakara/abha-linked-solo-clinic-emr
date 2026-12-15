import 'package:flutter/foundation.dart';

import '../domain/abha.dart';
import '../domain/chart.dart';
import '../domain/disclosure.dart';
import '../domain/patient.dart';
import '../domain/prescription.dart';
import '../domain/records.dart';
import 'chart_repository.dart';

/// Holds the one chart the app is showing and writes every change straight to
/// the device.
///
/// All the rules live in `lib/domain/`; this class only decides *when* to
/// save, where new ids come from, and what the clock says. In particular it is
/// the only place that sets `recordedAt`, and it always sets it to
/// [DateTime.now] — a record's written-at time is never supplied by a screen,
/// which is what makes back-dating impossible rather than merely discouraged.
class ChartStore extends ChangeNotifier {
  ChartStore(this._repository) {
    final read = _repository.load();
    _chart = read.chart;
    _droppedPatients = read.droppedPatients;
    _droppedRecords = read.droppedRecords;
    _unreadable = read.unreadable;
  }

  final ChartRepository _repository;

  late Chart _chart;
  Chart get chart => _chart;

  int _droppedPatients = 0;
  int _droppedRecords = 0;
  bool _unreadable = false;

  /// How many stored patients and records would not read back on the last
  /// load. Normally zero; shown on the home screen when it is not.
  int get droppedPatients => _droppedPatients;
  int get droppedRecords => _droppedRecords;

  /// True when the stored document itself could not be parsed at all.
  bool get storeUnreadable => _unreadable;

  bool get hasLoadWarning =>
      _unreadable || _droppedPatients > 0 || _droppedRecords > 0;

  /// Whether the device is keeping the chart at all.
  bool get isPersistent => _repository.isPersistent;

  /// Set when the last write could not be stored, so a screen can say so
  /// instead of pretending a record is safe.
  String? _saveError;
  String? get saveError => _saveError;

  int _sequence = 0;

  /// Ids only have to be unique inside one device's chart, so the clock plus a
  /// counter is enough and keeps the app free of another dependency.
  String _newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  Future<void> _commit(Chart next) async {
    _chart = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok
        ? null
        : 'This device would not store the last change. The record is on '
              'screen but NOT saved.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// Clears the "part of the stored chart would not open" banner once the
  /// doctor has read it. The records themselves are untouched.
  void acknowledgeLoadWarning() {
    if (!hasLoadWarning) return;
    _droppedPatients = 0;
    _droppedRecords = 0;
    _unreadable = false;
    notifyListeners();
  }

  // --------------------------------------------------------------- patients

  /// Registers a new patient and returns them.
  Future<Patient> registerPatient({
    required String name,
    Sex sex = Sex.preferNot,
    Age age = Age.unknown,
    String phone = '',
    String address = '',
    String notes = '',
    AbhaLink? abha,
  }) async {
    final patient = Patient(
      id: _newId('p'),
      name: name.trim(),
      sex: sex,
      age: age,
      phone: phone.trim(),
      address: address.trim(),
      notes: notes.trim(),
      abha: abha,
      registeredAt: DateTime.now(),
    );
    await _commit(_chart.withPatient(patient));
    return patient;
  }

  /// Corrects demographics in place. Clinical records are not reachable from
  /// here and are never affected.
  Future<void> updatePatient(Patient patient) =>
      _commit(_chart.withPatient(patient));

  /// Records an ABHA number and/or address against a patient.
  ///
  /// Returns the patient already holding this ABHA number when there is one,
  /// and changes nothing — two patients on one ABHA number is one patient
  /// registered twice, and splitting a history across two charts is a real
  /// clinical risk. The caller shows the clash and lets the doctor decide.
  Future<Patient?> linkAbha({
    required String patientId,
    AbhaNumber? number,
    AbhaAddress? address,
    required AbhaSource source,
  }) async {
    final patient = _chart.patientById(patientId);
    if (patient == null) return null;
    if (number != null) {
      final clash = _chart.patientWithAbhaNumber(number);
      if (clash != null && clash.id != patientId) return clash;
    }
    if (number == null && address == null) {
      await _commit(_chart.withPatient(patient.copyWith(abha: null)));
      return null;
    }
    await _commit(
      _chart.withPatient(
        patient.copyWith(
          abha: AbhaLink(
            number: number,
            address: address,
            source: source,
            recordedAt: DateTime.now(),
          ),
        ),
      ),
    );
    return null;
  }

  /// Removes the recorded ABHA identity from a patient. The patient and every
  /// clinical record stay exactly as they are.
  Future<void> unlinkAbha(String patientId) async {
    final patient = _chart.patientById(patientId);
    if (patient == null) return;
    await _commit(_chart.withPatient(patient.copyWith(abha: null)));
  }

  // ---------------------------------------------------------------- records

  /// Writes a visit note, or an amendment to one.
  ///
  /// Pass [amends] and [amendmentReason] together to correct an earlier note;
  /// the earlier note stays in the chart untouched. Returns the new record, or
  /// `null` if the chart refused it — ask [Chart.refusalFor] why before
  /// calling if the UI needs to explain.
  Future<VisitNote?> writeVisitNote({
    required String patientId,
    required DateTime encounterAt,
    String complaint = '',
    String findings = '',
    String diagnosis = '',
    String advice = '',
    String followUp = '',
    String? amends,
    String amendmentReason = '',
  }) async {
    final now = DateTime.now();
    final VisitNote record;
    try {
      record = VisitNote(
        id: _newId('v'),
        patientId: patientId,
        // A screen may state an earlier visit date but never a later one, and
        // never the moment of writing: that comes from the clock, here.
        encounterAt: encounterAt.isAfter(now) ? now : encounterAt,
        recordedAt: now,
        authorName: _chart.profile.doctorName.trim(),
        amends: amends,
        amendmentReason: amendmentReason.trim(),
        complaint: complaint.trim(),
        findings: findings.trim(),
        diagnosis: diagnosis.trim(),
        advice: advice.trim(),
        followUp: followUp.trim(),
      );
    } on ArgumentError {
      return null;
    }
    if (_chart.refusalFor(record) != null) return null;
    await _commit(_chart.withRecord(record));
    return record;
  }

  /// Writes a prescription, or an amendment to one.
  Future<Prescription?> writePrescription({
    required String patientId,
    required DateTime encounterAt,
    required List<PrescribedDrug> drugs,
    String notes = '',
    String? amends,
    String amendmentReason = '',
  }) async {
    final now = DateTime.now();
    final Prescription record;
    try {
      record = Prescription(
        id: _newId('r'),
        patientId: patientId,
        encounterAt: encounterAt.isAfter(now) ? now : encounterAt,
        recordedAt: now,
        authorName: _chart.profile.doctorName.trim(),
        amends: amends,
        amendmentReason: amendmentReason.trim(),
        drugs: drugs,
        notes: notes.trim(),
      );
    } on ArgumentError {
      return null;
    }
    if (_chart.refusalFor(record) != null) return null;
    await _commit(_chart.withRecord(record));
    return record;
  }

  // ------------------------------------------------------------ disclosures

  /// Adds one line to the clinic's disclosure register.
  ///
  /// This records something the doctor already did by hand. It sends nothing
  /// and it is not an ABDM consent artefact — see `lib/domain/disclosure.dart`.
  Future<Disclosure?> recordDisclosure({
    required String patientId,
    required String recipient,
    required DisclosureChannel channel,
    required List<String> recordIds,
    String purpose = '',
    DateTime? patientToldOn,
    String note = '',
  }) async {
    if (!_chart.hasPatient(patientId)) return null;
    if (recipient.trim().isEmpty) return null;
    final entry = Disclosure(
      id: _newId('d'),
      patientId: patientId,
      recipient: recipient.trim(),
      channel: channel,
      recordedAt: DateTime.now(),
      recordIds: List<String>.unmodifiable(recordIds),
      purpose: purpose.trim(),
      patientToldOn: patientToldOn,
      note: note.trim(),
    );
    await _commit(_chart.withDisclosure(entry));
    return entry;
  }

  // ---------------------------------------------------------------- clinic

  Future<void> setProfile(ClinicProfile profile) =>
      _commit(_chart.copyWith(profile: profile));

  /// Deletes the entire chart from this device.
  ///
  /// The only erasure the app offers, and deliberately all-or-nothing: there
  /// is no way to quietly remove one inconvenient note. There is no copy
  /// anywhere else, so the caller must confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _chart = Chart.empty;
    _droppedPatients = 0;
    _droppedRecords = 0;
    _unreadable = false;
    notifyListeners();
  }
}
