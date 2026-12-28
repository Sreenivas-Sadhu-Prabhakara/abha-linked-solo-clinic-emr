# ClinicBook — offline patient record book for a single-doctor clinic

A phone/tablet EMR for a solo clinic: patient demographics, **append-only** visit notes and
prescriptions, and the patient's ABHA number recorded against their chart. Everything stays
on the device. No account, no server, no sync, no network calls at all.

Explainer site: **[docs/index.html](docs/index.html)** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/).

> ## Not connected to ABDM. Not ABDM-certified.
>
> This app **records** a patient's ABHA number and ABHA address locally and **prepares**
> records in a form you can hand over yourself. It is **not** a registered Health
> Information Provider, it is **not** ABDM-certified, and it **cannot** link an ABHA
> account, request or honour a consent artefact, or exchange anything over the Ayushman
> Bharat Digital Mission. There is no consent screen in this app, because a consent screen
> that approves nothing is worse than no screen at all. See
> [what real integration would need](#what-real-abdm-integration-would-additionally-require).
>
> An ABHA number entered here has had its **shape** checked — 14 digits — and nothing else.
> **No checksum is implemented** (see below). Nothing in this app is ever reported as
> "verified".

## What it does

- **Patient register.** Name, sex, age, phone, address. Search by name, phone, or ABHA
  number typed the way it is printed on the card (`12-3456-7890-1234`).
- **Age recorded as the clinic actually knows it.** Either an exact date of birth, or
  "about 40, stated on this date" — shown as `~40 y` so nobody mistakes it for a date of
  birth. A made-up 1 January later drives a dose.
- **Append-only visit notes.** Complaint, findings, diagnosis, advice, follow-up. Once
  saved, a note cannot be edited or deleted.
- **Append-only prescriptions.** Medicine, strength, form, dose, frequency, duration,
  route, instructions. The four fields a pharmacist dispenses on are required and are
  stored exactly as typed.
- **Corrections are amendments.** An amendment is a *new* record that names the one it
  supersedes and why. Both versions stay, both are shown, and the original keeps the time
  it was written. Only the current version can be amended, so history is a chain, never a
  fork.
- **ABHA recorded, with its provenance.** The number, the address, and *how it was
  obtained* — typed from the card, read from a scan, or stated by the patient. None of
  those means checked against ABDM, and the chart says so wherever the number appears.
  Linking an ABHA number already on another chart is refused, because two charts on one
  number splits a patient's history.
- **A copy you hand over.** A printable letter or structured JSON of the records you pick,
  with every amendment visible and the "not an ABDM transfer" notice on its face. It goes
  to the clipboard; a person does the rest.
- **The clinic's own disclosure register.** After handing a copy over you can note who got
  it, how, and why. Your notebook, written by you, about something you did.
- **Offline, private, no account.** No sign-up, no server, no analytics, no network calls,
  no fonts fetched at runtime.

## Who it's for

A single-doctor clinic in India — the doctor is the receptionist, the records clerk and the
IT department. Full EMRs are desktop-bound and priced per seat; a paper casebook is fast but
cannot be searched and cannot be copied for a referral. This sits between the two: a phone
or tablet, one doctor, no network, no subscription.

## The named rules it implements

| Rule / standard | What this app actually does | What it does NOT do |
| --- | --- | --- |
| **ABHA number** (Ayushman Bharat Health Account, issued under ABDM by the National Health Authority) | Records it, checks it is 14 digits, displays it grouped `12-3456-7890-1234`, masks it to the last four digits, matches it in search, and refuses to put the same number on two charts | **No checksum.** No verification. No lookup. Never reports it as valid or verified |
| **ABHA address** (`name@suffix`) | Records it and checks the shape: a username of letters, digits, dot, dash and underscore starting and ending alphanumeric, then `@`, then a well-formed suffix | Does not restrict the suffix to a fixed list — the National Health Authority decides which exist and it changes. Does not verify the address exists |
| **ABDM** (Ayushman Bharat Digital Mission) | Names it, states plainly that this app is not connected to it and not certified, and lists what real participation requires | **No ABDM connection of any kind.** No consent artefacts, no HIP/HIU role, no gateway calls, no mock consent screen |
| **Section 43A, Information Technology Act, 2000** and the 2011 sensitive personal data rules — the Information Technology (Reasonable Security Practices and Procedures and Sensitive Personal Data or Information) Rules, 2011 (in force now); **Digital Personal Data Protection Act, 2023** with the DPDP Rules, 2025 (main duties from 13 May 2027 — [PIB backgrounder](https://pib.gov.in/PressReleasePage.aspx?PRID=2190655), checked 22 Dec 2026) | Keeps records on the device only, names exactly who can read the local store, keeps the clinic's own register of who a copy was given to, and records "patient told" as a three-state fact where *not recorded* is one of the states | Quotes no other section numbers, no penalties and no prescribed consent-notice wording, and generates no consent notice. It is **not** legal advice and **not** a compliance certificate — take your own advice |
| **Medical council registration number** | Prints it on records and copies exactly as the doctor types it | Does not know any council's number format and does not check it. **Check current requirements with your own council** |

Nothing else is claimed. There is no ICD-10 or SNOMED coding, no FHIR, no NDHM/ABDM data
format, and the JSON export is this app's own shape and says so.

### Why there is no ABHA checksum

ABHA numbers are widely said to carry a check digit. This project could not attribute the
exact algorithm **and its digit ordering** to a published specification, so it implements
none. A guessed checksum would reject numbers that are real, which in a clinic means
refusing to record a patient who is standing in front of you — strictly worse than
accepting a typo. The code says this at
[`lib/domain/abha.dart`](lib/domain/abha.dart), the UI says it on the screen where the
number is entered, and every exported copy says it too. If you can supply the algorithm with
a citation, it is a small change in one function.

### What real ABDM integration would additionally require

Not configuration — a different system. At minimum:

- registration with the **National Health Authority** as a Health Information Provider (and
  Health Information User, to receive), with issued client credentials;
- passing ABDM's own certification/sandbox process for the APIs in question;
- a **server** with an endpoint ABDM can reach for callbacks — which this app, having no
  network code, does not have and could not have while remaining offline-first;
- handling **consent artefacts** issued by a Consent Manager: requesting, receiving,
  validating, honouring scope and expiry, and refusing data outside them;
- a data format ABDM accepts, which this app's export is not.

Check the current requirements with the National Health Authority; they change.

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
git clone https://github.com/sreenivas-sadhu-prabhakara/abha-linked-solo-clinic-emr.git
cd abha-linked-solo-clinic-emr

flutter pub get
flutter run                 # on a connected phone or tablet

flutter test                # every record rule, unit-tested without a device
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

## Where the data is, and who can read it

One JSON document on the device, under the key `clinicbook.chart.v1`, written through
`shared_preferences` — Android `SharedPreferences`, iOS `NSUserDefaults`. Nothing else, and
nowhere else.

**Who can read it:**

- this app;
- anyone who can **unlock the device**;
- anyone with **physical access and developer tools** (ADB backup, a jailbroken/rooted
  device, a desktop backup of the device).

**Who cannot:** other installed apps — both platforms keep this storage private to the app.
And nobody over a network, because the app makes no network calls: there is a test in
[`test/domain_purity_test.dart`](test/domain_purity_test.dart) that fails the build if an
HTTP client, socket, share plugin or web font appears anywhere in `lib/`.

**The file is not encrypted by this app.** What protects it is your device's lock screen and
the device's own full-disk encryption. Set a strong screen lock. Do not keep patient records
on a shared or unlocked device. Adding app-level encryption without a real key-management
story would add a comforting label and no security, so this app does not pretend to it —
it is listed below as a known gap.

Deleting the app deletes the records. There is **no backup** — see the scope section.

## How the code is laid out

```
lib/
  domain/   pure Dart: every rule, no Flutter imports, unit-tested
  data/     local persistence and the one store the screens listen to
  ui/       screens and sheets
test/       table-driven unit tests per rule + widget tests of the append-only flow
docs/       the explainer site published with GitHub Pages
```

`lib/domain/` holds all the logic and imports no Flutter, no storage and no plugins, so it
runs and is tested without a device — a test enforces this.

| File | What it owns |
| --- | --- |
| `domain/abha.dart` | ABHA number and address shape, grouping and masking, reading an identity out of scanned text, and the standing "not verified" notice |
| `domain/patient.dart` | Demographics, the two ways of recording age, and search matching |
| `domain/prescription.dart` | One medicine line, the required dispensing fields, strength shape, and the dispensing fingerprint |
| `domain/records.dart` | `ClinicalRecord`, `VisitNote`, `Prescription`, and **`RecordLog`** — the append-only log, the amendment chain, and every reason an append is refused |
| `domain/chart.dart` | Patients + records + disclosure register together, search ordering, and the storage format |
| `domain/disclosure.dart` | The clinic's own register of who received a copy |
| `domain/share_bundle.dart` | The handed-over letter and the structured export, both carrying the provenance notice |
| `domain/dates.dart` | `Today` / `Yesterday` / `10 May 2026` / `10 May 2026, 14:05` labels |

### The append-only rules, precisely

Enforced in `RecordLog` and tested in [`test/records_test.dart`](test/records_test.dart):

- there is **no update and no delete** for a record, anywhere — a source-level test fails the
  build if one is added;
- every record carries **two times**: `recordedAt`, set from the clock when it is written and
  never afterwards changeable, and `encounterAt`, the visit date the doctor states, which may
  be in the past but **never in the future**;
- an amendment must name the record it supersedes and **must carry a reason**;
- an amendment **cannot be recorded before** the record it corrects;
- only the **current** version of a chain can be amended; amending a superseded version is
  refused;
- a record cannot amend itself, another patient's record, or a record of the other kind;
- the only erasure is deleting the **entire** chart from settings, which the doctor confirms
  and which is visibly all-or-nothing.

### Prescription integrity

The dispensing-relevant fields — **drug, strength, dose, duration** — are never parsed into a
number. `0.5 mg` is stored as the text `0.5 mg`; a binary `double` cannot hold every decimal
exactly and nothing in this app has any reason to do arithmetic on a dose. The shape is
*checked* with a regular expression; the text is *kept* as typed, with only outside
whitespace removed. Each line exposes a `dispensingFingerprint` of those four fields, and
[`test/prescription_test.dart`](test/prescription_test.dart) asserts it is unchanged across a
storage round trip — including `0.0625 mg`, `5 mg/5 ml`, `2.5 ml` and `1/2 tablet`.

If a stored medicine line will not read back as dispensable, it is dropped, **counted**, and
the record is shown and exported with a warning that it is incomplete and must not be
dispensed from. A silently shortened prescription is the one failure a pharmacist cannot
catch.

## Dependencies, and why each one is here

| Dependency | Why |
| --- | --- |
| `flutter` | The SDK. |
| `shared_preferences` | The smallest well-known local store that works on both platforms. The chart is a few hundred kilobytes of JSON; a database engine would be more moving parts for no gain. |
| `flutter_lints` | Lint rules, development only. |

No state management (one `ChangeNotifier` behind an `InheritedNotifier`), no date, i18n,
HTTP, analytics, crash-reporting, share or font package. **No fonts are loaded at runtime** —
the app uses the platform's own typeface, so it renders with the network off. The
`cupertino_icons` package that comes with a new Flutter project was removed; nothing uses it.

## Scope and accuracy — what it does NOT do

- **No ABDM connection, no consent flow, no ABHA verification, no checksum.** Covered above.
  If you need to actually exchange records over ABDM, this is not that product and cannot be
  configured into it.
- **No editing or deleting a clinical record.** By design. If your workflow needs records to
  be quietly corrected, do not use this.
- **No backup and no sync.** The chart is on one device. It cannot be opened on a second
  device, two people cannot use it at once, and if the device is lost, wiped or reset the
  records go with it. The manual copy-out is the only backup, and you have to remember to
  take it.
- **No encryption at rest by this app.** Device lock and device encryption are the
  protection. Listed as a gap, not hidden.
- **No clinical decision support.** No drug database, no dose checking, no interaction or
  allergy warnings, no duplicate-therapy checks, no code lists. What you type is what is
  stored, and the app will not warn you about any of it.
- **No ICD-10, SNOMED or FHIR.** Diagnosis is free text. The structured export is this app's
  own shape.
- **No camera or scanner of its own.** Use your phone's own QR scanner and paste the text;
  the app picks out a 14-digit number and a `name@suffix` address for you to check. It does
  not decode any official ABHA QR payload format.
- **No billing, appointments, labs, imaging, stock, referral letters by post, SMS, second
  user or roles.** One doctor, one device.
- **No legal advice.** The main duties of the Digital Personal Data Protection Act, 2023 (notice, consent, security, breach reporting, patients' rights) start 18 months after the DPDP Rules, 2025 were published, given as 13 May 2027; until then section 43A of the Information Technology Act, 2000 and the 2011 rules on sensitive personal data, which cover medical records, are the law that applies. This app does not tell you what either requires of
  you, quotes no other sections, and is not a compliance certificate.
- **English-only interface.**
- **Not a medical device** and not a substitute for the doctor's own judgement. The records
  are only as good as what is typed into them.

MIT licensed. Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) —
open-source software for micro and small businesses in India and the Philippines.
