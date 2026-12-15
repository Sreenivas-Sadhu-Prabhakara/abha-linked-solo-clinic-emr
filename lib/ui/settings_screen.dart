import 'package:flutter/material.dart';

import '../data/chart_repository.dart';
import '../domain/chart.dart';
import 'app_scope.dart';
import 'theme.dart';

/// The clinic's own details, where the data lives, and — at length — what this
/// app does not do.
///
/// The limits are on a screen inside the app and not only in the README,
/// because the person who needs to read them is the doctor using it, who will
/// never open the README.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _doctor;
  late final TextEditingController _clinic;
  late final TextEditingController _registration;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _doctor = TextEditingController();
    _clinic = TextEditingController();
    _registration = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final profile = ChartScope.of(context).chart.profile;
    _doctor.text = profile.doctorName;
    _clinic.text = profile.clinicName;
    _registration.text = profile.registrationNumber;
    _loaded = true;
  }

  @override
  void dispose() {
    _doctor.dispose();
    _clinic.dispose();
    _registration.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final store = ChartScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    await store.setProfile(
      ClinicProfile(
        doctorName: _doctor.text.trim(),
        clinicName: _clinic.text.trim(),
        registrationNumber: _registration.text.trim(),
      ),
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Clinic details saved.')),
    );
  }

  Future<void> _confirmDeleteEverything() async {
    final store = ChartScope.read(context);
    final navigator = Navigator.of(context);
    final count = store.chart.patients.length;
    final records = store.chart.records.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete every record on this device?'),
        content: Text(
          'This erases $count patient${count == 1 ? '' : 's'} and $records '
          'clinical record${records == 1 ? '' : 's'}, including every '
          'amendment. There is no backup and no undo. The records are not '
          'stored anywhere else.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep them'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await store.deleteEverything();
      navigator.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ChartScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Text(
              'Clinic details',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Written onto every record from now on, and printed on any copy '
              'you hand over.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _doctor,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Doctor\'s name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _clinic,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Clinic name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _registration,
              decoration: const InputDecoration(
                labelText: 'Medical council registration number',
                helperText:
                    'Printed exactly as you type it. This app does not '
                    'know any council\'s format and does not check it — check '
                    'current requirements with your own council.',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saveProfile,
              child: const Text('Save clinic details'),
            ),

            const SizedBox(height: 32),
            Text(
              'Where the records are',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            NoticeBox(
              icon: Icons.phone_android_outlined,
              text:
                  'One file on this device, under the key '
                  '"${ChartRepository.storageKey}". Nowhere else. No account, '
                  'no server, no sync, no analytics, and the app makes no '
                  'network calls of any kind.\n\n'
                  'Who can read it: this app, and anyone who can unlock this '
                  'device or who has physical access with developer tools. '
                  'Other installed apps cannot. The file is NOT encrypted by '
                  'this app — what protects it is your device lock and your '
                  'device\'s own encryption. Set a strong screen lock, and do '
                  'not keep patient records on a shared or unlocked device.',
            ),
            if (!store.isPersistent) ...<Widget>[
              const SizedBox(height: 12),
              const NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.sd_card_alert_outlined,
                title: 'This device is not storing anything',
                text:
                    'Records entered in this session will be gone when the '
                    'app closes.',
              ),
            ],

            const SizedBox(height: 32),
            Text(
              'ABDM and ABHA',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const NoticeBox(
              tone: NoticeTone.warn,
              icon: Icons.cloud_off_outlined,
              title: 'Not connected and not certified',
              text:
                  'This app records an ABHA number and ABHA address against '
                  'a patient and prepares records you can hand over yourself. '
                  'It is not an ABDM-certified application and not a '
                  'registered Health Information Provider, so it cannot link '
                  'an ABHA account, request or honour a consent artefact, or '
                  'exchange anything over the Ayushman Bharat Digital '
                  'Mission.\n\n'
                  'An ABHA number recorded here has had its shape checked — 14 '
                  'digits — and nothing more. No checksum is applied, because '
                  'this project could not attribute the exact algorithm to a '
                  'published source and a guessed one would reject real '
                  'numbers. An ABHA number here is never verified.',
            ),
            const SizedBox(height: 12),
            const NoticeBox(
              icon: Icons.checklist_outlined,
              title: 'What real ABDM integration would need',
              text:
                  'Registration with the National Health Authority as a '
                  'Health Information Provider, issued client credentials, '
                  'passing ABDM\'s own certification for the APIs in '
                  'question, a callback endpoint ABDM can reach, handling '
                  'consent artefacts issued by a Consent Manager, and a '
                  'server in the middle. None of that is in this app, and '
                  'none of it can be added by configuration — check the '
                  'current requirements with the National Health Authority.',
            ),

            const SizedBox(height: 32),
            Text(
              'What this app does not do',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ...<String>[
              'No ABDM connection, no consent flow, no ABHA verification. See '
                  'above.',
              'No editing or deleting of a visit note or a prescription. A '
                  'correction is a new amended record and both versions stay '
                  'forever. The only erasure is deleting the whole chart, '
                  'below.',
              'No backup and no sync. The chart is on this device only. If '
                  'the device is lost, wiped or reset, the records go with '
                  'it. Copy records out and keep them somewhere safe.',
              'No clinical decision support. No drug database, no dose '
                  'checking, no interaction or allergy warnings, no code '
                  'lists (ICD-10, SNOMED). What you type is what is stored.',
              'No billing, no appointments, no labs, no imaging, no stock, no '
                  'second user and no roles — one doctor, one device.',
              'No legal advice. The Digital Personal Data Protection Act, '
                  '2023 is real and applies to a clinic handling patients\' '
                  'personal data, but this app does not tell you what it '
                  'requires of you, does not generate a consent notice, and '
                  'is not a compliance certificate. Take your own advice.',
            ].map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('•  '),
                    Expanded(
                      child: Text(
                        line,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _confirmDeleteEverything,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.flag(Theme.of(context).colorScheme),
              ),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete every record on this device'),
            ),
            const SizedBox(height: 24),
            Text(
              'ClinicBook · part of Open MSME · MIT licensed. Offline by '
              'design: no network code, no analytics, no account.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
