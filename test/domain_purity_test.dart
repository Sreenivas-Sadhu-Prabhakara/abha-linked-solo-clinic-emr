import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source-level guards for the three promises this app cannot keep by typing
/// alone: the domain runs without a device, nothing reaches the network, and
/// no code path removes a clinical record.
void main() {
  final domain = Directory('lib/domain');

  List<File> dartFilesIn(Directory dir) => dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('the domain directory exists and holds the rules', () {
    expect(domain.existsSync(), isTrue);
    expect(dartFilesIn(domain).length, greaterThanOrEqualTo(6));
  });

  test('no file in lib/domain imports Flutter or anything platform-bound', () {
    const banned = <String>[
      'package:flutter/',
      'package:flutter_test/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
    ];

    final offences = <String>[];
    for (final file in dartFilesIn(domain)) {
      for (final line in file.readAsStringSync().split('\n')) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('import ') && !trimmed.startsWith('export ')) {
          continue;
        }
        for (final needle in banned) {
          if (trimmed.contains(needle)) offences.add('${file.path}: $trimmed');
        }
      }
    }

    expect(offences, isEmpty);
  });

  test('no file anywhere in lib makes a network call', () {
    // Patient records never leave the device. This is the privacy boundary,
    // so it is checked in the source and not only promised in the README.
    const banned = <String>[
      'package:http/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
      'package:dio/',
      'package:share_plus/',
      'launchUrl',
    ];

    final offences = <String>[];
    for (final file in dartFilesIn(Directory('lib'))) {
      final source = file.readAsStringSync();
      for (final needle in banned) {
        if (source.contains(needle)) offences.add('${file.path}: $needle');
      }
    }

    expect(offences, isEmpty);
  });

  test('no font is fetched at runtime', () {
    // The app uses the platform's own typeface. A downloaded font would be a
    // network call on first paint and would break the offline promise.
    final offences = <String>[];
    for (final file in <File>[
      ...dartFilesIn(Directory('lib')),
      File('pubspec.yaml'),
    ]) {
      final source = file.readAsStringSync();
      for (final needle in <String>[
        'google_fonts',
        'fonts.googleapis.com',
        'fonts.gstatic.com',
      ]) {
        if (source.contains(needle)) offences.add('${file.path}: $needle');
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in the domain can remove a clinical record', () {
    // The append-only guarantee is structural: there is no delete and no
    // in-place update for a record anywhere in lib/domain. If someone adds
    // one, this fails before the behaviour tests do.
    const bannedMembers = <String>[
      'withoutRecord',
      'removeRecord',
      'deleteRecord',
      'replaceRecord',
      'updateRecord',
      'editRecord',
    ];

    final offences = <String>[];
    for (final file in dartFilesIn(domain)) {
      final source = file.readAsStringSync();
      for (final member in bannedMembers) {
        // The word appears in prose in the comments explaining why it is
        // absent, so only a declaration or a call counts.
        if (RegExp('$member\\s*\\(').hasMatch(source)) {
          offences.add('${file.path}: $member(');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('no screen claims an ABHA number is verified', () {
    // "Verified" is the one word this app may never say about an ABHA number:
    // it checks 14 digits and nothing else. The UI is scanned for it so a
    // future screen cannot quietly reintroduce the claim.
    final offences = <String>[];
    for (final file in dartFilesIn(Directory('lib/ui'))) {
      for (final line in file.readAsStringSync().split('\n')) {
        final lower = line.toLowerCase();
        if (!lower.contains('verified') && !lower.contains('verify')) continue;
        // Allowed: a denial, the shared notice, and the Material icon name.
        const denials = <String>[
          'not verified',
          'not_verified',
          'never verified',
          'cannot',
          'notverifiednotice',
          'verified_outlined',
        ];
        if (denials.any(lower.contains) ||
            lower.trimLeft().startsWith('///') ||
            lower.trimLeft().startsWith('//')) {
          continue;
        }
        offences.add('${file.path}: ${line.trim()}');
      }
    }
    expect(offences, isEmpty);
  });
}
