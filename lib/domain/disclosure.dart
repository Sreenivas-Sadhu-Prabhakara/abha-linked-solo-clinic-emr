/// The clinic's own register of who it gave a copy of a record to.
///
/// **Read this before changing anything here.** This is NOT an ABDM consent
/// flow and must never be made to look like one. This app has no connection to
/// ABDM, is not a registered Health Information Provider, and cannot send a
/// record anywhere. Nothing in this file transfers data.
///
/// What it is instead: the paper register a careful clinic already keeps. When
/// the doctor hands a patient a printed prescription, reads a note out to a
/// referral hospital, or copies a summary into a message, they write down
/// afterwards that they did it. That is the whole function — a line the
/// **doctor writes about something the doctor did**, after the fact.
///
/// Why it is worth having: a clinic handling patients' personal data is
/// accountable for what it does with it (which law, and from when, is
/// [privacyLawNote]), and "who did we give this to" is the first question in
/// any complaint. A clinic that can answer it from its own notebook is in a better
/// position than one that cannot. This app does not advise on what that
/// accountability requires in detail — see the README.
///
/// Like a clinical record, a disclosure entry is **append-only**: a mistake is
/// corrected by a new entry, never by rewriting the old one.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The one place the app says which privacy law is in force. Source: DPDP
/// Rules, 2025 (G.S.R. 846(E), published November 2025): rules 3, 5 to 16, 22
/// and 23 start 18 months after publication, given as 13 May 2027 (some firms
/// say 14 May). PIB backgrounder https://pib.gov.in/PressReleasePage.aspx?PRID=2190655 .
/// Checked 22 December 2026 (Open MSME law audit, rule c-dpdp-phased).
const String dpdpMainDutiesStart = '13 May 2027';

/// Shown on the share and settings screens.
const String privacyLawNote =
    'The main duties of the Digital Personal Data Protection Act, 2023 '
    '(notice, consent, security, breach reporting, patients\' rights) start '
    '18 months after the DPDP Rules, 2025 were published, given as '
    '$dpdpMainDutiesStart. Until then section 43A of the Information '
    'Technology Act, 2000 and the 2011 rules on sensitive personal data, '
    'which cover medical records, are the law that applies.';

/// How the copy left the clinic. Every one of these is something a person did
/// by hand; none is an action this app performs.
enum DisclosureChannel {
  printed('printed', 'Printed and handed over'),
  readAloud('read', 'Read out in person or by phone'),
  copiedOut('copied', 'Copied from this app into something else'),
  shownOnScreen('shown', 'Shown on this screen'),
  other('other', 'Other');

  const DisclosureChannel(this.code, this.label);

  final String code;
  final String label;

  static DisclosureChannel fromCode(String? code) {
    for (final c in DisclosureChannel.values) {
      if (c.code == code) return c;
    }
    return DisclosureChannel.other;
  }
}

/// One line in the register.
class Disclosure {
  /// Throws [ArgumentError] when there is no recipient: an entry that does not
  /// say who received the record answers nothing.
  Disclosure({
    required this.id,
    required this.patientId,
    required this.recipient,
    required this.channel,
    required this.recordedAt,
    required this.recordIds,
    this.purpose = '',
    this.patientToldOn,
    this.note = '',
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'must not be empty');
    }
    if (patientId.isEmpty) {
      throw ArgumentError.value(patientId, 'patientId', 'must not be empty');
    }
    if (recipient.trim().isEmpty) {
      throw ArgumentError.value(
        recipient,
        'recipient',
        'say who received the record',
      );
    }
  }

  final String id;
  final String patientId;

  /// Who got it, as the doctor describes them: "the patient", "Dr Rao,
  /// City Hospital", "the patient's daughter".
  final String recipient;

  final DisclosureChannel channel;

  /// When the doctor wrote this line. Set from the clock; never edited.
  final DateTime recordedAt;

  /// Which records were in the copy. Ids, so the register points at the exact
  /// versions that left the clinic.
  final List<String> recordIds;

  /// Why: "referral", "patient asked for a copy", "insurance claim".
  final String purpose;

  /// The date the doctor says they told the patient this was being shared, if
  /// they did.
  ///
  /// Nullable on purpose. The app will not tick this box on the doctor's
  /// behalf and will not claim consent that nobody recorded — an unticked box
  /// is shown as "not recorded", never as "consented".
  final DateTime? patientToldOn;

  final String note;

  bool get patientWasTold => patientToldOn != null;

  /// What the register says about the patient being told. Three states, and
  /// "not recorded" is one of them.
  String get patientToldLabel =>
      patientToldOn == null ? 'Not recorded' : 'Told by the clinic';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'patientId': patientId,
    'recipient': recipient,
    'channel': channel.code,
    'recordedAt': recordedAt.toIso8601String(),
    'recordIds': recordIds,
    if (purpose.isNotEmpty) 'purpose': purpose,
    if (patientToldOn != null)
      'patientToldOn': patientToldOn!.toIso8601String(),
    if (note.isNotEmpty) 'note': note,
    // Stored with the entry so that nobody reading the file later mistakes the
    // register for an ABDM consent artefact.
    'mechanism': 'manual entry by the clinic; not an ABDM consent artefact',
  };

  static Disclosure? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final patientId = raw['patientId'];
    final recipient = raw['recipient'];
    if (id is! String || id.isEmpty) return null;
    if (patientId is! String || patientId.isEmpty) return null;
    if (recipient is! String || recipient.trim().isEmpty) return null;
    final recordedAt = DateTime.tryParse(
      raw['recordedAt'] is String ? raw['recordedAt'] as String : '',
    );
    if (recordedAt == null) return null;
    final rawIds = raw['recordIds'];
    return Disclosure(
      id: id,
      patientId: patientId,
      recipient: recipient,
      channel: DisclosureChannel.fromCode(raw['channel'] as String?),
      recordedAt: recordedAt,
      recordIds: rawIds is List
          ? rawIds.whereType<String>().toList()
          : const <String>[],
      purpose: raw['purpose'] is String ? raw['purpose'] as String : '',
      patientToldOn: DateTime.tryParse(
        raw['patientToldOn'] is String ? raw['patientToldOn'] as String : '',
      ),
      note: raw['note'] is String ? raw['note'] as String : '',
    );
  }
}
