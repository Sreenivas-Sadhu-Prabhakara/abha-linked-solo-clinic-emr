import 'package:flutter/material.dart';

import '../data/chart_store.dart';
import '../domain/chart.dart';
import '../domain/dates.dart';
import 'app_scope.dart';
import 'patient_screen.dart';
import 'patient_sheet.dart';
import 'settings_screen.dart';
import 'theme.dart';

/// The patient list: search, who was seen when, and the standing statement
/// that this app is not connected to ABDM.
///
/// That statement is on the first screen on purpose. It is the single most
/// important sentence in the app, and burying it in an about page would be the
/// same as not saying it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ChartScope.of(context);
    final chart = store.chart;
    final today = DateTime.now();
    final results = chart.search(_search.text);
    final seenToday = chart.recordsOn(today).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ClinicBook'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPatientSheet(context),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('New patient'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: <Widget>[
            const _AbdmBanner(),
            if (!store.isPersistent) ...<Widget>[
              const SizedBox(height: 12),
              const NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.sd_card_alert_outlined,
                title: 'Nothing is being saved',
                text: 'This device would not give the app any storage. You can '
                    'work in this session, but when the app closes the records '
                    'are gone. Do not use it for real patients until this is '
                    'fixed.',
              ),
            ],
            if (store.saveError != null) ...<Widget>[
              const SizedBox(height: 12),
              NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.error_outline,
                title: 'Last change not saved',
                text: store.saveError!,
              ),
            ],
            if (store.hasLoadWarning) ...<Widget>[
              const SizedBox(height: 12),
              _LoadWarning(store: store),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: _Stat(
                    label: 'Patients',
                    value: '${chart.patients.length}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(label: 'Records today', value: '$seenToday'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Stat(
                    label: 'ABHA recorded',
                    value: '${chart.patientsWithAbha}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search name, phone or ABHA number',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear search',
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (chart.patients.isEmpty)
              const _Empty()
            else if (results.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No patient matches that.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              )
            else
              ...results.map(
                (summary) => _PatientTile(summary: summary, today: today),
              ),
          ],
        ),
      ),
    );
  }
}

/// The standing statement about ABDM. Shown on the first screen, repeated
/// wherever an ABHA number appears, and written into every export.
class _AbdmBanner extends StatelessWidget {
  const _AbdmBanner();

  @override
  Widget build(BuildContext context) {
    return const NoticeBox(
      tone: NoticeTone.warn,
      icon: Icons.cloud_off_outlined,
      title: 'Not connected to ABDM',
      text: 'This app records a patient\'s ABHA number and address locally and '
          'prepares records you can hand over yourself. It is not an '
          'ABDM-certified application, it is not a registered Health '
          'Information Provider, and it cannot send or fetch anything over '
          'ABDM. No record leaves this device unless you copy it out.',
    );
  }
}

class _LoadWarning extends StatelessWidget {
  const _LoadWarning({required this.store});

  final ChartStore store;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (store.droppedPatients > 0) '${store.droppedPatients} patient record',
      if (store.droppedRecords > 0) '${store.droppedRecords} clinical record',
    ];
    final text = store.storeUnreadable
        ? 'The stored chart on this device could not be read at all. The app '
              'has started empty. Do NOT add new records until you have '
              'checked whether a backup exists — saving now will overwrite '
              'what is there.'
        : '${parts.join(' and ')} could not be read back and '
              '${parts.length > 1 ? 'are' : 'is'} not shown. The rest of the '
              'chart opened normally.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        NoticeBox(
          tone: NoticeTone.warn,
          icon: Icons.warning_amber_outlined,
          title: 'Part of the chart would not open',
          text: text,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: store.acknowledgeLoadWarning,
            child: const Text('I have read this'),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'No patients yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Register the first patient with "New patient". You can add their '
            'ABHA number now or later — the chart works without one.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

class _PatientTile extends StatelessWidget {
  const _PatientTile({required this.summary, required this.today});

  final PatientSummary summary;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final patient = summary.patient;
    final subtitle = StringBuffer()
      ..write(patient.sex.label)
      ..write(' · ')
      ..write(patient.age.labelAt(today));
    if (summary.lastSeen != null) {
      subtitle.write(' · last seen ');
      subtitle.write(dayLabel(summary.lastSeen!, today: today));
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 6,
        ),
        title: Text(
          patient.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 4),
            Text(subtitle.toString()),
            if (patient.hasAbha && patient.abha!.number != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'ABHA ${patient.abha!.number!.formatted} · not verified',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.flag(scheme),
                  ),
                ),
              ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              '${summary.recordCount}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              summary.recordCount == 1 ? 'record' : 'records',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PatientScreen(patientId: patient.id),
          ),
        ),
      ),
    );
  }
}
