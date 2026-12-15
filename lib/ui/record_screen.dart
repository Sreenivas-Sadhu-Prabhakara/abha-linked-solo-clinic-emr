import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/records.dart';
import 'app_scope.dart';
import 'prescription_sheet.dart';
import 'theme.dart';
import 'visit_note_sheet.dart';

/// One record and its whole amendment chain, oldest version first.
///
/// This screen is the reason the append-only rule is worth anything: it shows
/// that a correction happened, when, why, and what the record said before.
/// Every version is on the same page — no tab to click, no history to go
/// looking for.
class RecordScreen extends StatelessWidget {
  const RecordScreen({required this.recordId, super.key});

  final String recordId;

  @override
  Widget build(BuildContext context) {
    final store = ChartScope.of(context);
    final log = store.chart.records;
    final chain = log.chainOf(recordId);
    if (chain.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Record')),
        body: const Center(child: Text('This record is no longer on the device.')),
      );
    }

    final latest = chain.last;
    final patient = store.chart.patientById(latest.patientId);

    return Scaffold(
      appBar: AppBar(title: Text(latest.kind.label)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            if (patient != null)
              Text(
                patient.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            const SizedBox(height: 4),
            Text(
              chain.length == 1
                  ? 'One version. Nothing has been amended.'
                  : '${chain.length} versions, oldest first. Every one is kept '
                        'and every one is shown.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            ...chain.asMap().entries.map(
              (e) => _VersionCard(
                record: e.value,
                version: e.key + 1,
                versionCount: chain.length,
                isCurrent: e.key == chain.length - 1,
              ),
            ),
            const SizedBox(height: 8),
            const NoticeBox(
              icon: Icons.lock_outline,
              text: 'Records in this app cannot be edited or deleted. '
                  '"Amend" writes a new version that supersedes the current '
                  'one; this page then shows both.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _amend(context, latest),
              icon: const Icon(Icons.history_edu_outlined),
              label: const Text('Amend the current version'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _amend(BuildContext context, ClinicalRecord latest) async {
    switch (latest) {
      case VisitNote note:
        await openVisitNoteSheet(
          context,
          patientId: note.patientId,
          amending: note,
        );
      case Prescription rx:
        await openPrescriptionSheet(
          context,
          patientId: rx.patientId,
          amending: rx,
        );
      case _:
        break;
    }
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.record,
    required this.version,
    required this.versionCount,
    required this.isCurrent,
  });

  final ClinicalRecord record;
  final int version;
  final int versionCount;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = isCurrent ? AppTheme.current(scheme) : AppTheme.flag(scheme);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: ink, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isCurrent ? Icons.check_circle_outline : Icons.history,
                size: 18,
                color: ink,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  versionCount == 1
                      ? 'Version 1 of 1'
                      : 'Version $version of $versionCount · '
                            '${isCurrent ? 'CURRENT' : 'SUPERSEDED'}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Field(
            label: 'Visit date',
            value: fullDate(record.encounterAt),
          ),
          _Field(
            label: 'Written',
            value: stampLabel(record.recordedAt),
          ),
          if (record.authorName.trim().isNotEmpty)
            _Field(label: 'By', value: record.authorName.trim()),
          if (record.isAmendment) ...<Widget>[
            const SizedBox(height: 8),
            NoticeBox(
              tone: NoticeTone.warn,
              icon: Icons.edit_note,
              title: 'Amendment',
              text: 'Corrects the version above.\n'
                  'Reason: ${record.amendmentReason}',
            ),
          ],
          const SizedBox(height: 10),
          switch (record) {
            VisitNote note => _NoteBody(note: note),
            Prescription rx => _RxBody(rx: rx),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }
}

class _NoteBody extends StatelessWidget {
  const _NoteBody({required this.note});

  final VisitNote note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (note.complaint.isNotEmpty)
          _Field(label: 'Complaint', value: note.complaint),
        if (note.findings.isNotEmpty)
          _Field(label: 'Findings', value: note.findings),
        if (note.diagnosis.isNotEmpty)
          _Field(label: 'Diagnosis', value: note.diagnosis),
        if (note.advice.isNotEmpty)
          _Field(label: 'Advice', value: note.advice),
        if (note.followUp.isNotEmpty)
          _Field(label: 'Follow-up', value: note.followUp),
      ],
    );
  }
}

class _RxBody extends StatelessWidget {
  const _RxBody({required this.rx});

  final Prescription rx;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ...rx.drugs.asMap().entries.map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '${e.key + 1}. ${e.value.asLine}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
        if (rx.notes.isNotEmpty) _Field(label: 'Notes', value: rx.notes),
        if (!rx.isComplete) ...<Widget>[
          const SizedBox(height: 8),
          NoticeBox(
            tone: NoticeTone.warn,
            icon: Icons.report_outlined,
            title: 'This prescription is incomplete',
            text: '${rx.unreadableDrugLines} medicine line'
                '${rx.unreadableDrugLines == 1 ? '' : 's'} in the stored '
                'record could not be read back and '
                '${rx.unreadableDrugLines == 1 ? 'is' : 'are'} not shown. Do '
                'not dispense from this version — write an amended '
                'prescription.',
          ),
        ],
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}
