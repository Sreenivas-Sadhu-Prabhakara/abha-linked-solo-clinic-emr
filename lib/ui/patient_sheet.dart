import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/patient.dart';
import 'app_scope.dart';

/// Register a patient, or correct their demographics.
///
/// Demographics are the one part of the chart that is editable in place: a
/// misspelt name is an administrative error, not a clinical finding. The sheet
/// says so, so nobody expects to be able to fix a visit note the same way.
Future<Patient?> openPatientSheet(BuildContext context, {Patient? existing}) {
  return showModalBottomSheet<Patient>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => PatientSheet(existing: existing),
  );
}

class PatientSheet extends StatefulWidget {
  const PatientSheet({this.existing, super.key});

  final Patient? existing;

  @override
  State<PatientSheet> createState() => _PatientSheetState();
}

class _PatientSheetState extends State<PatientSheet> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _notes;
  late final TextEditingController _years;
  late Sex _sex;
  DateTime? _dateOfBirth;

  /// Which of the two ways of recording age is in use. A clinic that does not
  /// know the date of birth should record "about 40", not a made-up
  /// 1 January — a fake date of birth later drives a dose.
  bool _exactDob = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _name = TextEditingController(text: p?.name ?? '');
    _phone = TextEditingController(text: p?.phone ?? '');
    _address = TextEditingController(text: p?.address ?? '');
    _notes = TextEditingController(text: p?.notes ?? '');
    _sex = p?.sex ?? Sex.preferNot;
    _exactDob = p?.age.isExact ?? false;
    _dateOfBirth = p?.age.dateOfBirth;
    _years = TextEditingController(text: p?.age.statedYears?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _notes.dispose();
    _years.dispose();
    super.dispose();
  }

  String? get _ageProblem {
    if (_exactDob) return null;
    final text = _years.text.trim();
    if (text.isEmpty) return null;
    final years = int.tryParse(text);
    if (years == null) return 'Whole years only.';
    if (years < 0 || years > maxStatedAgeYears) {
      return 'Between 0 and $maxStatedAgeYears.';
    }
    return null;
  }

  bool get _canSave => _name.text.trim().isNotEmpty && _ageProblem == null;

  Age get _age {
    if (_exactDob) {
      final dob = _dateOfBirth;
      return dob == null ? Age.unknown : Age.fromDateOfBirth(dob);
    }
    final years = int.tryParse(_years.text.trim());
    if (years == null) return Age.unknown;
    return Age.stated(years, on: DateTime.now());
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 30, now.month, now.day),
      firstDate: DateTime(now.year - maxStatedAgeYears),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    final store = ChartScope.read(context);
    final navigator = Navigator.of(context);
    final existing = widget.existing;
    if (existing == null) {
      final patient = await store.registerPatient(
        name: _name.text,
        sex: _sex,
        age: _age,
        phone: _phone.text,
        address: _address.text,
        notes: _notes.text,
      );
      navigator.pop(patient);
      return;
    }
    final updated = existing.copyWith(
      name: _name.text.trim(),
      sex: _sex,
      age: _age,
      phone: _phone.text.trim(),
      address: _address.text.trim(),
      notes: _notes.text.trim(),
    );
    await store.updatePatient(updated);
    navigator.pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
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
              isNew ? 'New patient' : 'Correct patient details',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              isNew
                  ? 'Demographics only. Visit notes and prescriptions are '
                        'added from the patient\'s page.'
                  : 'Demographics can be corrected in place. Visit notes and '
                        'prescriptions cannot — those are amended, and both '
                        'versions stay.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: Sex.values
                  .map(
                    (s) => ChoiceChip(
                      label: Text(s.label),
                      selected: _sex == s,
                      onSelected: (_) => setState(() => _sex = s),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _exactDob,
              onChanged: (v) => setState(() => _exactDob = v),
              title: const Text('Exact date of birth known'),
              subtitle: Text(
                _exactDob
                    ? 'Age is worked out from the date.'
                    : 'Record the age the patient states. Shown with a ~ so '
                          'nobody mistakes it for a date of birth.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (_exactDob)
              OutlinedButton.icon(
                onPressed: _pickDob,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _dateOfBirth == null
                      ? 'Pick date of birth'
                      : 'Born ${_dateOfBirth!.day}/${_dateOfBirth!.month}/'
                            '${_dateOfBirth!.year}',
                ),
              )
            else
              TextField(
                controller: _years,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                ],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Age in years (stated)',
                  errorText: _ageProblem,
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                helperText:
                    'Kept on this device. The app never dials or '
                    'messages.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Administrative note (optional)',
                helperText:
                    'Not a clinical finding — those go in a visit '
                    'note.',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(isNew ? 'Register patient' : 'Save details'),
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
