import 'package:flutter/material.dart';

import '../domain/abha.dart';
import '../domain/dates.dart';
import '../domain/patient.dart';
import '../domain/records.dart';
import 'abha_sheet.dart';
import 'app_scope.dart';
import 'patient_sheet.dart';
import 'prescription_sheet.dart';
import 'record_screen.dart';
import 'share_screen.dart';
import 'theme.dart';
import 'visit_note_sheet.dart';

/// One patient's chart: who they are, what ABHA details were recorded, and
/// their record timeline — the versions that stand, each marked when it is an
/// amendment.
class PatientScreen extends StatelessWidget {
  const PatientScreen({required this.patientId, super.key});

  final String patientId;

  @override
  Widget build(BuildContext context) {
    final store = ChartScope.of(context);
    final patient = store.chart.patientById(patientId);
    if (patient == null) {
      // The only way here is deleting the whole store from another screen.
      return Scaffold(
        appBar: AppBar(title: const Text('Patient')),
        body: const Center(child: Text('This chart is no longer on the device.')),
      );
    }

    final today = DateTime.now();
    final current = store.chart.records.currentFor(patientId);
    final disclosures = store.chart.disclosuresFor(patientId);

    return Scaffold(
      appBar: AppBar(
        title: Text(patient.name),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Correct patient details',
            onPressed: () => openPatientSheet(context, existing: patient),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            _Demographics(patient: patient, today: today),
            const SizedBox(height: 16),
            _AbhaCard(patient: patient),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        openVisitNoteSheet(context, patientId: patientId),
                    icon: const Icon(Icons.note_add_outlined),
                    label: const Text('Visit note'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        openPrescriptionSheet(context, patientId: patientId),
                    icon: const Icon(Icons.medication_outlined),
                    label: const Text('Prescription'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: current.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ShareScreen(patientId: patientId),
                      ),
                    ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Prepare a copy to hand over'),
            ),
            const SizedBox(height: 24),
            Text(
              'Records',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              current.isEmpty
                  ? 'Nothing written yet.'
                  : 'The version of each record that stands. Open one to see '
                        'every earlier version.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            ...current.map(
              (version) => _RecordTile(version: version, today: today),
            ),
            if (disclosures.isNotEmpty) ...<Widget>[
              const SizedBox(height: 24),
              Text(
                'Copies handed over',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Written down by this clinic after the fact. Not an ABDM '
                'consent record — the app sent nothing.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              ...disclosures.map(
                (d) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(d.recipient),
                    subtitle: Text(
                      '${d.channel.label} · ${d.recordIds.length} record'
                      '${d.recordIds.length == 1 ? '' : 's'} · '
                      '${stampLabel(d.recordedAt)}\n'
                      '${d.purpose.isEmpty ? 'Purpose not recorded' : d.purpose}'
                      ' · Patient told: ${d.patientToldLabel}',
                    ),
                    isThreeLine: true,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Demographics extends StatelessWidget {
  const _Demographics({required this.patient, required this.today});

  final Patient patient;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <({String label, String value})>[
      (label: 'Sex', value: patient.sex.label),
      (
        label: 'Age',
        value: patient.age.isExact
            ? '${patient.age.labelAt(today)} (date of birth known)'
            : patient.age.isKnown
            ? '${patient.age.labelAt(today)} (stated, not a date of birth)'
            : 'Not recorded',
      ),
      if (patient.phone.isNotEmpty) (label: 'Phone', value: patient.phone),
      if (patient.address.isNotEmpty)
        (label: 'Address', value: patient.address),
      (label: 'Registered', value: fullDate(patient.registeredAt)),
      if (patient.notes.isNotEmpty) (label: 'Note', value: patient.notes),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows
            .map(
              (row) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 96,
                      child: Text(
                        row.label,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.value,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _AbhaCard extends StatelessWidget {
  const _AbhaCard({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final link = patient.abha;
    if (link == null || link.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const NoticeBox(
            icon: Icons.badge_outlined,
            title: 'No ABHA recorded',
            text: 'The chart works without one. You can record the number from '
                'the patient\'s card at any time.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openAbhaSheet(context, patient: patient),
            icon: const Icon(Icons.add_card_outlined),
            label: const Text('Record an ABHA number'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        NoticeBox(
          tone: NoticeTone.warn,
          icon: Icons.badge_outlined,
          title: 'ABHA recorded — not verified',
          text: <String>[
            if (link.number != null) 'Number: ${link.number!.formatted}',
            if (link.address != null) 'Address: ${link.address!.value}',
            '${link.source.label}, ${fullDate(link.recordedAt)}',
            AbhaLink.notVerifiedNotice,
          ].join('\n'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => openAbhaSheet(context, patient: patient),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Change the ABHA details'),
        ),
      ],
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.version, required this.today});

  final RecordVersion version;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final record = version.record;
    final isAmended = !version.isOnlyVersion;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 8,
        ),
        leading: Icon(
          record.kind == RecordKind.prescription
              ? Icons.medication_outlined
              : Icons.sticky_note_2_outlined,
          color: scheme.onSurfaceVariant,
        ),
        title: Row(
          children: <Widget>[
            Text(
              record.kind.label,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(width: 8),
            if (isAmended)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.flag(scheme).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Amended',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.flag(scheme),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 4),
            Text(record.summary),
            const SizedBox(height: 4),
            Text(
              '${dayLabel(record.encounterAt, today: today)}'
              ' · ${version.versionLabel}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RecordScreen(recordId: record.id),
          ),
        ),
      ),
    );
  }
}
