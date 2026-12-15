import 'package:flutter/material.dart';

import '../domain/abha.dart';
import '../domain/patient.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Record a patient's ABHA number and address against their chart.
///
/// Read the wording carefully before changing it. This screen **links an
/// identifier**; it does not verify one, and it is not a step in an ABDM flow.
/// The number is checked for shape — 14 digits — and nothing else:
///
/// * no checksum, because this project could not attribute the exact algorithm
///   to a published specification and a guessed one would reject real numbers;
/// * no lookup, because the app has no network code and is not a registered
///   Health Information Provider.
///
/// So the sheet never says "verified", offers no "verify" button, and shows
/// the same caveat the chart and every export show.
Future<void> openAbhaSheet(
  BuildContext context, {
  required Patient patient,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AbhaSheet(patient: patient),
  );
}

class AbhaSheet extends StatefulWidget {
  const AbhaSheet({required this.patient, super.key});

  final Patient patient;

  @override
  State<AbhaSheet> createState() => _AbhaSheetState();
}

class _AbhaSheetState extends State<AbhaSheet> {
  late final TextEditingController _number;
  late final TextEditingController _address;
  final TextEditingController _scanned = TextEditingController();
  late AbhaSource _source;
  String? _clash;

  @override
  void initState() {
    super.initState();
    final link = widget.patient.abha;
    _number = TextEditingController(text: link?.number?.formatted ?? '');
    _address = TextEditingController(text: link?.address?.value ?? '');
    _source = link?.source ?? AbhaSource.typedFromCard;
  }

  @override
  void dispose() {
    _number.dispose();
    _address.dispose();
    _scanned.dispose();
    super.dispose();
  }

  AbhaProblem? get _numberProblem => _number.text.trim().isEmpty
      ? null
      : AbhaNumber.problemWith(_number.text);

  AbhaProblem? get _addressProblem => _address.text.trim().isEmpty
      ? null
      : AbhaAddress.problemWith(_address.text);

  bool get _hasSomething =>
      _number.text.trim().isNotEmpty || _address.text.trim().isNotEmpty;

  bool get _canSave =>
      _hasSomething && _numberProblem == null && _addressProblem == null;

  /// Reads whatever a scanner or a copy-paste produced and fills the fields,
  /// for the doctor to check. Nothing is recorded from a scan alone.
  void _readScanned() {
    final found = readScannedIdentity(_scanned.text);
    setState(() {
      if (found.number != null) _number.text = found.number!.formatted;
      if (found.address != null) _address.text = found.address!.value;
      if (found.number != null || found.address != null) {
        _source = AbhaSource.scanned;
      }
    });
    if (found.number == null && found.address == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No 14-digit ABHA number or name@suffix address in that text.',
          ),
        ),
      );
    }
  }

  Future<void> _save() async {
    final store = ChartScope.read(context);
    final navigator = Navigator.of(context);
    final clash = await store.linkAbha(
      patientId: widget.patient.id,
      number: AbhaNumber.parse(_number.text),
      address: AbhaAddress.parse(_address.text),
      source: _source,
    );
    if (clash != null) {
      setState(() => _clash = clash.name);
      return;
    }
    navigator.pop();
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
              'Record ABHA for ${widget.patient.name}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const NoticeBox(
              tone: NoticeTone.warn,
              icon: Icons.verified_outlined,
              title: 'Recorded, not verified',
              text: 'This app checks that the number is 14 digits and that the '
                  'address looks like name@suffix. It applies no checksum and '
                  'it cannot ask ABDM whether the number exists or belongs to '
                  'this patient. Check the card yourself.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _number,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() => _clash = null),
              decoration: InputDecoration(
                labelText: 'ABHA number',
                hintText: '12-3456-7890-1234',
                helperText: '14 digits. Dashes and spaces are fine.',
                errorText: _numberProblem?.message,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'ABHA address (optional)',
                hintText: 'name@abdm',
                errorText: _addressProblem?.message,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Where it came from',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Stored with the number. None of these means checked against '
              'ABDM — they say what you did.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            ...AbhaSource.values.map(
              (s) => RadioListTile<AbhaSource>(
                contentPadding: EdgeInsets.zero,
                value: s,
                // ignore: deprecated_member_use
                groupValue: _source,
                // ignore: deprecated_member_use
                onChanged: (v) => setState(() => _source = v ?? _source),
                title: Text(s.label),
              ),
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Paste a scanned card or QR code'),
              subtitle: Text(
                'The app has no camera code of its own: use your phone\'s own '
                'scanner, paste what it produced here, and check what is '
                'picked out.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              children: <Widget>[
                TextField(
                  controller: _scanned,
                  maxLines: 3,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Scanned text',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _readScanned,
                  icon: const Icon(Icons.content_paste_search),
                  label: const Text('Pick out the ABHA details'),
                ),
                const SizedBox(height: 8),
              ],
            ),
            if (_clash != null) ...<Widget>[
              const SizedBox(height: 12),
              NoticeBox(
                tone: NoticeTone.warn,
                icon: Icons.people_alt_outlined,
                title: 'That ABHA number is already on another chart',
                text: '$_clash already has this ABHA number. Two charts on one '
                    'ABHA number usually means the same person was registered '
                    'twice, which splits their history. Nothing was changed. '
                    'Check which chart is the right one first.',
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: const Text('Record on this chart'),
            ),
            if (widget.patient.hasAbha) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  final store = ChartScope.read(context);
                  final navigator = Navigator.of(context);
                  await store.unlinkAbha(widget.patient.id);
                  navigator.pop();
                },
                child: const Text('Remove the ABHA details'),
              ),
            ],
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
