/// Prepares a patient's records in a form that can be handed over.
///
/// **This does not send anything.** It produces text. The doctor copies it,
/// prints it, or reads it out; the app has no network code, no share
/// permission and no way to transmit a record. Nothing here is an ABDM
/// transfer, and nothing here is an ABDM consent artefact — see
/// `disclosure.dart` and the README for what real ABDM participation would
/// additionally require.
///
/// Two outputs, because two readers:
///
/// * [bundleText] — for a person. A referral letter, more or less: who the
///   patient is, what was found, what was prescribed, every amendment visible.
/// * [bundleJson] — for a system. The same records as structured data, each
///   prescription line carrying its dispensing fingerprint so a receiving
///   system can check that the drug, strength, dose and duration arrived
///   unchanged.
///
/// Both begin with the same statement of what this is and is not. That header
/// is not decoration: the realistic failure of this tool is somebody reading a
/// handed-over copy as an ABDM-verified record, and the only defence is for
/// every copy to say otherwise on its face.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'abha.dart';
import 'chart.dart';
import 'dates.dart';
import 'patient.dart';
import 'records.dart';

/// The sentence that heads every copy this app produces, in text and in JSON.
const String bundleProvenanceNotice =
    'Prepared by a clinic using ClinicBook, an offline record book. '
    'This is NOT an ABDM transfer and NOT an ABDM-certified record. '
    'Any ABHA number shown was typed or scanned by the clinic from what the '
    'patient presented: its format was checked, it was not verified with ABDM, '
    'and no checksum was applied. This copy was produced by the clinic and '
    'handed over by a person, not transmitted by software.';

/// Which records go into a copy.
class BundleSelection {
  const BundleSelection({
    required this.patientId,
    required this.recordIds,
    this.includeSupersededVersions = true,
  });

  final String patientId;

  /// The records to include. Ids of the versions that stand; superseded
  /// versions come along with them when [includeSupersededVersions] is set.
  final List<String> recordIds;

  /// Whether earlier versions of an amended record are included.
  ///
  /// Default true, and that is the honest default: a receiving doctor who sees
  /// only the corrected text cannot tell that a correction happened. Turning
  /// it off produces a shorter copy that still *says* a version was superseded
  /// — the fact is never hidden, only the superseded text.
  final bool includeSupersededVersions;

  bool get isEmpty => recordIds.isEmpty;
}

/// Builds the copies. Nothing here mutates the chart.
class ShareBundle {
  const ShareBundle(this.chart);

  final Chart chart;

  /// The chains to include, oldest encounter first, with every version of each
  /// when the selection asks for them.
  List<List<ClinicalRecord>> _chains(BundleSelection selection) {
    final seen = <String>{};
    final chains = <List<ClinicalRecord>>[];
    for (final id in selection.recordIds) {
      final chain = chart.records.chainOf(id);
      if (chain.isEmpty) continue;
      if (!seen.add(chain.first.id)) continue; // same chain picked twice
      chains.add(
        selection.includeSupersededVersions
            ? chain
            : <ClinicalRecord>[chain.last],
      );
    }
    chains.sort(
      (a, b) => a.last.encounterAt.compareTo(b.last.encounterAt),
    );
    return chains;
  }

  /// A printable, readable copy for a person.
  ///
  /// Returns an empty string when the patient is unknown or nothing was
  /// selected, so a caller cannot hand over a header with no records under it.
  String bundleText(BundleSelection selection, {required DateTime preparedAt}) {
    final patient = chart.patientById(selection.patientId);
    if (patient == null || selection.isEmpty) return '';
    final chains = _chains(selection);
    if (chains.isEmpty) return '';

    final out = StringBuffer();
    final profile = chart.profile;

    out.writeln('PATIENT RECORD COPY');
    out.writeln('Prepared ${stampLabel(preparedAt)}');
    if (profile.clinicName.trim().isNotEmpty) {
      out.writeln('Clinic: ${profile.clinicName.trim()}');
    }
    if (profile.doctorName.trim().isNotEmpty) {
      final reg = profile.registrationNumber.trim();
      out.writeln(
        'Doctor: ${profile.doctorName.trim()}'
        '${reg.isEmpty ? '' : ' (reg. $reg, as entered by the clinic)'}',
      );
    }
    out.writeln();
    out.writeln(bundleProvenanceNotice);
    out.writeln();
    out.writeln('-' * 60);
    out.writeln();

    out.writeln('PATIENT');
    out.writeln('  Name: ${patient.name}');
    out.writeln('  Sex: ${patient.sex.label}');
    out.writeln('  Age: ${patient.age.labelAt(preparedAt)}');
    if (patient.phone.trim().isNotEmpty) {
      out.writeln('  Phone: ${patient.phone.trim()}');
    }
    if (patient.address.trim().isNotEmpty) {
      out.writeln('  Address: ${patient.address.trim()}');
    }
    _writeAbha(out, patient);
    out.writeln();

    for (final chain in chains) {
      out.writeln('-' * 60);
      out.writeln();
      for (var i = 0; i < chain.length; i++) {
        _writeRecord(
          out,
          chain[i],
          version: selection.includeSupersededVersions
              ? i + 1
              : chart.records.versionOf(chain[i].id)?.version ?? 1,
          versionCount: selection.includeSupersededVersions
              ? chain.length
              : chart.records.chainOf(chain[i].id).length,
          isCurrent: chart.records.isCurrent(chain[i].id),
        );
        out.writeln();
      }
    }

    out.writeln('-' * 60);
    out.writeln('End of copy. ${chains.length} record'
        '${chains.length == 1 ? '' : 's'} included.');
    return out.toString();
  }

  void _writeAbha(StringBuffer out, Patient patient) {
    final link = patient.abha;
    if (link == null || link.isEmpty) {
      out.writeln('  ABHA: not recorded');
      return;
    }
    if (link.number != null) {
      out.writeln('  ABHA number: ${link.number!.formatted}');
    }
    if (link.address != null) {
      out.writeln('  ABHA address: ${link.address!.value}');
    }
    out.writeln('  ABHA source: ${link.source.label}, '
        '${fullDate(link.recordedAt)}');
    out.writeln('  ABHA status: NOT VERIFIED — ${AbhaLink.notVerifiedNotice}');
  }

  void _writeRecord(
    StringBuffer out,
    ClinicalRecord record, {
    required int version,
    required int versionCount,
    required bool isCurrent,
  }) {
    final heading = StringBuffer(record.kind.label.toUpperCase());
    if (versionCount > 1) {
      heading.write(' — version $version of $versionCount');
      heading.write(isCurrent ? ' (CURRENT)' : ' (SUPERSEDED)');
    }
    out.writeln(heading);
    out.writeln('  Visit date: ${fullDate(record.encounterAt)}');
    out.writeln('  Written: ${stampLabel(record.recordedAt)}');
    if (record.authorName.trim().isNotEmpty) {
      out.writeln('  By: ${record.authorName.trim()}');
    }
    if (record.isAmendment) {
      out.writeln('  ** AMENDMENT ** of record ${record.amends}');
      out.writeln('  Reason: ${record.amendmentReason}');
    }

    switch (record) {
      case VisitNote note:
        _line(out, 'Complaint', note.complaint);
        _line(out, 'Findings', note.findings);
        _line(out, 'Diagnosis', note.diagnosis);
        _line(out, 'Advice', note.advice);
        _line(out, 'Follow-up', note.followUp);
      case Prescription rx:
        out.writeln('  Medicines:');
        for (var i = 0; i < rx.drugs.length; i++) {
          out.writeln('    ${i + 1}. ${rx.drugs[i].asLine}');
        }
        _line(out, 'Notes', rx.notes);
        if (!rx.isComplete) {
          out.writeln(
            '  ** WARNING ** ${rx.unreadableDrugLines} medicine line'
            '${rx.unreadableDrugLines == 1 ? '' : 's'} in the stored record '
            'could not be read back and are NOT in this copy. Do not treat '
            'this prescription as complete.',
          );
        }
      case _:
        break;
    }
  }

  static void _line(StringBuffer out, String label, String value) {
    if (value.trim().isEmpty) return;
    out.writeln('  $label: ${value.trim()}');
  }

  /// The same records as structured data.
  ///
  /// Shaped by this app and nothing else: it is not FHIR, not an ABDM health
  /// information artefact, and claims to be neither. Each prescription line
  /// carries `dispensingFingerprint` so a receiving system can verify that the
  /// drug, strength, dose and duration survived the trip.
  Map<String, dynamic> bundleJson(
    BundleSelection selection, {
    required DateTime preparedAt,
  }) {
    final patient = chart.patientById(selection.patientId);
    if (patient == null || selection.isEmpty) {
      return <String, dynamic>{
        'format': 'clinicbook.bundle.v1',
        'notice': bundleProvenanceNotice,
        'error': 'no records selected',
      };
    }
    final chains = _chains(selection);
    return <String, dynamic>{
      'format': 'clinicbook.bundle.v1',
      'notice': bundleProvenanceNotice,
      'abdm': <String, dynamic>{
        'connected': false,
        'certified': false,
        'consentArtefact': null,
        'note': 'This app is not a registered ABDM Health Information '
            'Provider and performed no ABDM exchange.',
      },
      'preparedAt': preparedAt.toIso8601String(),
      'clinic': chart.profile.toJson(),
      'patient': <String, dynamic>{
        ...patient.toJson(),
        'abhaVerified': false,
      },
      'records': <Map<String, dynamic>>[
        for (final chain in chains)
          for (final record in chain)
            <String, dynamic>{
              ...record.toJson(),
              'isCurrentVersion': chart.records.isCurrent(record.id),
              if (record is Prescription)
                'dispensingFingerprints': record.dispensingFingerprints,
            },
      ],
    };
  }
}
