import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/records.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Write a visit note, or amend one.
///
/// When [amending] is given, this sheet is pre-filled with that note's text
/// and **requires a reason**. It then writes a *new* record that supersedes
/// the old one; the old one stays in the chart and stays readable. The sheet
/// says that in as many words, because a doctor who thinks they are editing
/// and is actually appending will word the correction differently.
Future<VisitNote?> openVisitNoteSheet(
  BuildContext context, {
  required String patientId,
  VisitNote? amending,
}) {
  return showModalBottomSheet<VisitNote>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => VisitNoteSheet(patientId: patientId, amending: amending),
  );
}

class VisitNoteSheet extends StatefulWidget {
  const VisitNoteSheet({required this.patientId, this.amending, super.key});

  final String patientId;
  final VisitNote? amending;

  @override
  State<VisitNoteSheet> createState() => _VisitNoteSheetState();
}

class _VisitNoteSheetState extends State<VisitNoteSheet> {
  late final TextEditingController _complaint;
  late final TextEditingController _findings;
  late final TextEditingController _diagnosis;
  late final TextEditingController _advice;
  late final TextEditingController _followUp;
  final TextEditingController _reason = TextEditingController();
  late DateTime _encounterAt;

  bool get _isAmendment => widget.amending != null;

  @override
  void initState() {
    super.initState();
    final n = widget.amending;
    _complaint = TextEditingController(text: n?.complaint ?? '');
    _findings = TextEditingController(text: n?.findings ?? '');
    _diagnosis = TextEditingController(text: n?.diagnosis ?? '');
    _advice = TextEditingController(text: n?.advice ?? '');
    _followUp = TextEditingController(text: n?.followUp ?? '');
    _encounterAt = n?.encounterAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _complaint.dispose();
    _findings.dispose();
    _diagnosis.dispose();
    _advice.dispose();
    _followUp.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _hasContent =>
      _complaint.text.trim().isNotEmpty ||
      _findings.text.trim().isNotEmpty ||
      _diagnosis.text.trim().isNotEmpty;

  bool get _canSave =>
      _hasContent && (!_isAmendment || _reason.text.trim().isNotEmpty);

  Future<void> _pickEncounterDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _encounterAt,
      firstDate: DateTime(now.year - 5),
      // Never a future date: a visit that has not happened cannot be written
      // up. The picker enforces it and the store clamps it again.
      lastDate: now,
      helpText: 'Date of the visit',
    );
    if (picked != null) {
      setState(
        () => _encounterAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _encounterAt.hour,
          _encounterAt.minute,
        ),
      );
    }
  }

  Future<void> _save() async {
    final store = ChartScope.read(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final note = await store.writeVisitNote(
      patientId: widget.patientId,
      encounterAt: _encounterAt,
      complaint: _complaint.text,
      findings: _findings.text,
      diagnosis: _diagnosis.text,
      advice: _advice.text,
      followUp: _followUp.text,
      amends: widget.amending?.id,
      amendmentReason: _reason.text,
    );
    if (note == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'The chart would not accept that note. Nothing was '
            'written.',
          ),
        ),
      );
      return;
    }
    navigator.pop(note);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _isAmendment ? 'Amend a visit note' : 'New visit note',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (_isAmendment)
              const NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.history_edu_outlined,
                title: 'This does not change the old note',
                text:
                    'Saving writes a new, amended note that supersedes the '
                    'original. The original stays in the chart, stays '
                    'readable, and stays in any copy you hand over. That is '
                    'deliberate: a record is evidence of what was known at '
                    'the time.',
              )
            else
              const NoticeBox(
                icon: Icons.lock_outline,
                text:
                    'Once saved, a visit note cannot be edited or deleted. '
                    'A correction is a new amended note that references this '
                    'one. Read it over before you save.',
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _pickEncounterDate,
              icon: const Icon(Icons.event_outlined),
              label: Text('Visit date: ${fullDate(_encounterAt)}'),
            ),
            const SizedBox(height: 4),
            Text(
              'Written ${stampLabel(now)} — set from this device\'s clock and '
              'not editable.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _complaint,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Complaint',
                hintText: 'fever 3 days, cough at night',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _findings,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Findings / vitals',
                hintText: 'T 38.4, BP 124/80, chest clear',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _diagnosis,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Diagnosis / assessment',
                helperText:
                    'Free text. This app has no code list and does not '
                    'map to ICD-10 or SNOMED.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _advice,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Advice'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _followUp,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Follow-up',
                hintText: 'review in 5 days',
              ),
            ),
            if (_isAmendment) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _reason,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Why is this being amended?',
                  helperText: 'Required, and shown on both versions forever.',
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (!_hasContent)
              Text(
                'A note needs at least a complaint, findings or a diagnosis.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppTheme.flag(Theme.of(context).colorScheme),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(
                _isAmendment ? 'Save amended note' : 'Save to the chart',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
