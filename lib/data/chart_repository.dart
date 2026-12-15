import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/chart.dart';

/// Reads and writes the whole chart to the device's own storage.
///
/// One JSON document under one key, through `shared_preferences` — Android's
/// `SharedPreferences`, iOS's `NSUserDefaults`. Both are **private to this
/// app**: another installed app cannot read them. Neither is **encrypted by
/// this app**, so what actually protects the records is the device's own lock
/// screen and full-device encryption. The README says this in as many words,
/// because a doctor choosing where to keep patient records deserves to know
/// exactly what the protection is.
///
/// There is no server and no sync. Nothing in this class, or anywhere in this
/// app, opens a socket.
class ChartRepository {
  ChartRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over storage at all. The app still runs
  /// and still shows the chart from this session; it just cannot keep it, and
  /// says so on every screen.
  ChartRepository.unavailable() : _prefs = null;

  /// The storage key. Versioned, so a format change can migrate rather than
  /// guess.
  static const String storageKey = 'clinicbook.chart.v1';

  /// shortcut: the whole chart is one JSON string in shared_preferences, which
  /// is fine for the few thousand records a solo clinic writes but rewrites
  /// everything on every save. Move to a file or a local database if a clinic
  /// ever reports the save getting slow.
  final SharedPreferences? _prefs;

  /// Whether this device gave the app somewhere to keep the chart.
  bool get isPersistent => _prefs != null;

  /// Opens the stored chart, with a count of anything that would not read
  /// back.
  ///
  /// A missing or empty document is an empty chart. A *corrupt* one is an
  /// empty chart plus a flag: the app will not silently present an empty
  /// casebook as though the clinic had no patients.
  ({Chart chart, int droppedPatients, int droppedRecords, bool unreadable})
  load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return (
        chart: Chart.empty,
        droppedPatients: 0,
        droppedRecords: 0,
        unreadable: false,
      );
    }
    try {
      final read = Chart.fromJson(jsonDecode(raw) as Object?);
      return (
        chart: read.chart,
        droppedPatients: read.droppedPatients,
        droppedRecords: read.droppedRecords,
        unreadable: false,
      );
    } on FormatException {
      return (
        chart: Chart.empty,
        droppedPatients: 0,
        droppedRecords: 0,
        unreadable: true,
      );
    }
  }

  /// Writes the chart. Returns false if the platform refused to store it.
  Future<bool> save(Chart chart) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(chart.toJson()));
  }

  /// Forgets everything. Used by "delete all data" in settings, which is the
  /// only erasure this app offers and which the doctor confirms first.
  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
