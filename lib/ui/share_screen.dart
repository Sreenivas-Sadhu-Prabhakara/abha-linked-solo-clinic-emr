import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/dates.dart';
import '../domain/disclosure.dart';
import '../domain/share_bundle.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Prepare a copy of a patient's records to hand over, and write down that you
/// did.
///
/// **This screen sends nothing.** It is not an ABDM consent flow, has no
/// "request consent" or "share over ABDM" action, and produces no consent
/// artefact. It writes text to the clipboard; a person does the rest.
/// Afterwards the clinic can add a line to its own register saying who got the
/// copy — see `lib/domain/disclosure.dart`.
class ShareScreen extends StatefulWidget {
  const ShareScreen({required this.patientId, super.key});

  final String patientId;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  final Set<String> _selected = <String>{};
  bool _includeSuperseded = true;
  bool _asJson = false;
  bool _initialised = false;

  @override
  Widget build(BuildContext context) {
    final store = ChartScope.of(context);
    final chart = store.chart;
    final patient = chart.patientById(widget.patientId);
    if (patient == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Prepare a copy')),
        body: const Center(
          child: Text('This chart is no longer on the device.'),
        ),
      );
    }

    final current = chart.records.currentFor(widget.patientId);
    if (!_initialised) {
      // Start with everything ticked: a referral with half the history is the
      // more likely mistake.
      _selected.addAll(current.map((v) => v.record.id));
      _initialised = true;
    }

    final selection = BundleSelection(
      patientId: widget.patientId,
      recordIds: current
          .map((v) => v.record.id)
          .where(_selected.contains)
          .toList(),
      includeSupersededVersions: _includeSuperseded,
    );
    final bundle = ShareBundle(chart);
    final now = DateTime.now();
    final text = _asJson
        ? const JsonEncoder.withIndent(
            '  ',
          ).convert(bundle.bundleJson(selection, preparedAt: now))
        : bundle.bundleText(selection, preparedAt: now);

    return Scaffold(
      appBar: AppBar(title: Text('Copy for ${patient.name}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            const NoticeBox(
              tone: NoticeTone.warn,
              icon: Icons.cloud_off_outlined,
              title: 'Nothing is sent from here',
              text:
                  'This builds text you can copy, print or read out. It is '
                  'not an ABDM transfer, there is no consent request, and no '
                  'consent artefact is created. If the patient is handing '
                  'these records to another doctor, you are the one handing '
                  'them over.',
            ),
            const SizedBox(height: 20),
            Text(
              'Which records',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ...current.map(
              (v) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _selected.contains(v.record.id),
                onChanged: (on) => setState(() {
                  if (on ?? false) {
                    _selected.add(v.record.id);
                  } else {
                    _selected.remove(v.record.id);
                  }
                }),
                title: Text(
                  '${v.record.kind.label} · '
                  '${fullDate(v.record.encounterAt)}',
                ),
                subtitle: Text('${v.record.summary}\n${v.versionLabel}'),
                isThreeLine: true,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeSuperseded,
              onChanged: (v) => setState(() => _includeSuperseded = v),
              title: const Text('Include superseded versions'),
              subtitle: Text(
                _includeSuperseded
                    ? 'The receiving doctor sees what the record said before '
                          'each correction, and why.'
                    : 'Only the current text goes in. The copy still says a '
                          'version was superseded — the fact is never hidden, '
                          'only the old wording.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _asJson,
              onChanged: (v) => setState(() => _asJson = v),
              title: const Text('Structured data instead of a letter'),
              subtitle: Text(
                'JSON in this app\'s own shape. Not FHIR and not an ABDM '
                'health information artefact.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 16),
            Text('Preview', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                text.isEmpty ? 'Tick at least one record.' : text,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: text.isEmpty
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: text));
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Copied to this device\'s clipboard. Nothing was '
                            'sent anywhere.',
                          ),
                        ),
                      );
                    },
              icon: const Icon(Icons.copy_all_outlined),
              label: const Text('Copy to clipboard'),
            ),
            const SizedBox(height: 24),
            _DisclosureForm(
              patientId: widget.patientId,
              recordIds: selection.recordIds,
            ),
          ],
        ),
      ),
    );
  }
}

/// Write one line in the clinic's own register of who received a copy.
///
/// Filled in by the doctor, after the fact, about something the doctor did.
/// Deliberately plain: no "Approve", no "Grant consent", no patient-facing
/// screen, nothing that could be mistaken for an ABDM consent approval.
class _DisclosureForm extends StatefulWidget {
  const _DisclosureForm({required this.patientId, required this.recordIds});

  final String patientId;
  final List<String> recordIds;

  @override
  State<_DisclosureForm> createState() => _DisclosureFormState();
}

class _DisclosureFormState extends State<_DisclosureForm> {
  final TextEditingController _recipient = TextEditingController();
  final TextEditingController _purpose = TextEditingController();
  DisclosureChannel _channel = DisclosureChannel.printed;
  bool _patientTold = false;

  @override
  void dispose() {
    _recipient.dispose();
    _purpose.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    final store = ChartScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final entry = await store.recordDisclosure(
      patientId: widget.patientId,
      recipient: _recipient.text,
      channel: _channel,
      recordIds: widget.recordIds,
      purpose: _purpose.text,
      patientToldOn: _patientTold ? DateTime.now() : null,
    );
    if (entry == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Nothing was written to the register.')),
      );
      return;
    }
    _recipient.clear();
    _purpose.clear();
    setState(() => _patientTold = false);
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Written in this clinic\'s register. Still nothing '
          'sent.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Note down who you gave it to',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'Optional, and entirely for the clinic\'s own records. Under the '
          'Digital Personal Data Protection Act, 2023 a clinic is accountable '
          'for the personal data it handles, and "who did we give this to" is '
          'the first question in any complaint. This is your notebook answer '
          'to it — not a legal filing and not an ABDM consent artefact.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _recipient,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Who received it',
            hintText: 'the patient / Dr Rao, City Hospital',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<DisclosureChannel>(
          initialValue: _channel,
          // The longest channel label is wider than a phone: let it use the
          // whole field rather than overflow the row.
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'How'),
          items: DisclosureChannel.values
              .map(
                (c) => DropdownMenuItem<DisclosureChannel>(
                  value: c,
                  child: Text(c.label),
                ),
              )
              .toList(),
          onChanged: (c) => setState(() => _channel = c ?? _channel),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _purpose,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Why (optional)',
            hintText: 'referral, patient asked for a copy',
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _patientTold,
          onChanged: (v) => setState(() => _patientTold = v ?? false),
          title: const Text('I told the patient this was being shared'),
          subtitle: Text(
            'Left unticked, the register says "not recorded". The app will '
            'never fill this in for you and never calls it consent.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _recipient.text.trim().isEmpty || widget.recordIds.isEmpty
              ? null
              : _record,
          icon: const Icon(Icons.history_outlined),
          label: const Text('Add to the register'),
        ),
      ],
    );
  }
}
