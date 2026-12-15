import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/prescription.dart';
import '../domain/records.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Write a prescription, or amend one.
///
/// Each medicine is a row of five required fields. Four of them — drug,
/// strength, dose, duration — are what a pharmacist dispenses on, and the
/// sheet will not let a row be added without them: a line reading
/// "Amoxicillin 500 mg" and nothing else is one the pharmacist has to guess
/// at. Nothing typed here is rounded or reformatted; `0.5 mg` is stored as
/// `0.5 mg`.
Future<Prescription?> openPrescriptionSheet(
  BuildContext context, {
  required String patientId,
  Prescription? amending,
}) {
  return showModalBottomSheet<Prescription>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => PrescriptionSheet(patientId: patientId, amending: amending),
  );
}

class PrescriptionSheet extends StatefulWidget {
  const PrescriptionSheet({required this.patientId, this.amending, super.key});

  final String patientId;
  final Prescription? amending;

  @override
  State<PrescriptionSheet> createState() => _PrescriptionSheetState();
}

class _PrescriptionSheetState extends State<PrescriptionSheet> {
  final List<PrescribedDrug> _drugs = <PrescribedDrug>[];
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _reason = TextEditingController();
  late DateTime _encounterAt;

  bool get _isAmendment => widget.amending != null;

  @override
  void initState() {
    super.initState();
    final rx = widget.amending;
    _drugs.addAll(rx?.drugs ?? const <PrescribedDrug>[]);
    _notes.text = rx?.notes ?? '';
    _encounterAt = rx?.encounterAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _notes.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _drugs.isNotEmpty && (!_isAmendment || _reason.text.trim().isNotEmpty);

  Future<void> _pickEncounterDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _encounterAt,
      firstDate: DateTime(now.year - 5),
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

  Future<void> _addDrug() async {
    final drug = await showModalBottomSheet<PrescribedDrug>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _DrugSheet(),
    );
    if (drug != null) setState(() => _drugs.add(drug));
  }

  Future<void> _save() async {
    final store = ChartScope.read(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final rx = await store.writePrescription(
      patientId: widget.patientId,
      encounterAt: _encounterAt,
      drugs: _drugs,
      notes: _notes.text,
      amends: widget.amending?.id,
      amendmentReason: _reason.text,
    );
    if (rx == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'The chart would not accept that prescription. '
            'Nothing was written.',
          ),
        ),
      );
      return;
    }
    navigator.pop(rx);
  }

  @override
  Widget build(BuildContext context) {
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
              _isAmendment ? 'Amend a prescription' : 'New prescription',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (_isAmendment)
              const NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.history_edu_outlined,
                title: 'The original prescription stays',
                text:
                    'Saving writes a new, amended prescription that '
                    'supersedes this one. Anyone the original was already '
                    'given to is holding the superseded version — tell them.',
              )
            else
              const NoticeBox(
                icon: Icons.lock_outline,
                text:
                    'Once saved, a prescription cannot be edited or '
                    'deleted. A correction is a new amended prescription that '
                    'references this one.',
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _pickEncounterDate,
              icon: const Icon(Icons.event_outlined),
              label: Text('Visit date: ${fullDate(_encounterAt)}'),
            ),
            const SizedBox(height: 16),
            Text('Medicines', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_drugs.isEmpty)
              Text(
                'No medicines yet. A prescription needs at least one.',
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else
              ..._drugs.asMap().entries.map(
                (e) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(e.value.drug),
                    subtitle: Text(
                      '${e.value.strength} · ${e.value.dose} · '
                      '${e.value.frequency} · ${e.value.duration}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Remove this medicine from the draft',
                      onPressed: () => setState(() => _drugs.removeAt(e.key)),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _addDrug,
              icon: const Icon(Icons.add),
              label: const Text('Add a medicine'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'review if fever persists beyond 3 days',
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
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(
                _isAmendment
                    ? 'Save amended prescription'
                    : 'Save to the chart',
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

/// One medicine. Every dispensing-relevant field is required, and the sheet
/// says which one is missing rather than quietly dropping it.
class _DrugSheet extends StatefulWidget {
  const _DrugSheet();

  @override
  State<_DrugSheet> createState() => _DrugSheetState();
}

class _DrugSheetState extends State<_DrugSheet> {
  final TextEditingController _drug = TextEditingController();
  final TextEditingController _strength = TextEditingController();
  final TextEditingController _form = TextEditingController();
  final TextEditingController _dose = TextEditingController();
  final TextEditingController _frequency = TextEditingController();
  final TextEditingController _duration = TextEditingController();
  final TextEditingController _route = TextEditingController();
  final TextEditingController _instructions = TextEditingController();

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _drug,
      _strength,
      _form,
      _dose,
      _frequency,
      _duration,
      _route,
      _instructions,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  DrugProblem? get _problem => PrescribedDrug.problemWith(
    drug: _drug.text,
    strength: _strength.text,
    dose: _dose.text,
    frequency: _frequency.text,
    duration: _duration.text,
  );

  void _add() {
    Navigator.of(context).pop(
      PrescribedDrug(
        drug: _drug.text,
        strength: _strength.text,
        dose: _dose.text,
        frequency: _frequency.text,
        duration: _duration.text,
        form: _form.text,
        route: _route.text,
        instructions: _instructions.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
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
              'Add a medicine',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Drug, strength, dose and duration are what the pharmacist acts '
              'on, so all four are required and all four are stored exactly '
              'as typed.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _drug,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Medicine',
                hintText: 'Amoxicillin',
                helperText:
                    'No drug database: the name is stored as typed and '
                    'is never corrected.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _strength,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Strength',
                hintText: '500 mg',
                errorText: problem == DrugProblem.strengthShape
                    ? DrugProblem.strengthShape.message
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _form,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Form (optional)',
                hintText: 'tablet, syrup, drops',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _dose,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Dose',
                hintText: '1 tablet, 5 ml',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _frequency,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Frequency',
                hintText: 'twice a day, 1-0-1, at night',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _duration,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Duration',
                hintText: '5 days',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _route,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Route (optional)',
                hintText: 'oral, topical',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _instructions,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Instructions (optional)',
                hintText: 'after food',
              ),
            ),
            const SizedBox(height: 12),
            if (problem != null)
              Text(
                problem.message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppTheme.flag(Theme.of(context).colorScheme),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: problem == null ? _add : null,
              child: const Text('Add to the prescription'),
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
