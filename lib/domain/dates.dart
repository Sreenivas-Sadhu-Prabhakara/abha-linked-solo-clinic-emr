/// Date and time labels for the chart.
///
/// A clinical timeline is read by date far more than by clock time, and the
/// reader needs to know *which* date they are looking at: a record carries
/// both the day of the visit and the moment it was written down. These helpers
/// are deliberately plain and have no locale machinery behind them — one
/// English format, so a record printed in one place reads the same in another.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Whether [a] and [b] fall on the same calendar day.
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `Today`, `Yesterday`, `10 Jan` inside this year, `10 Jan 2024` before it.
String dayLabel(DateTime when, {required DateTime today}) {
  if (sameDay(when, today)) return 'Today';
  final yesterday = today.subtract(const Duration(days: 1));
  if (sameDay(when, yesterday)) return 'Yesterday';
  final month = _months[when.month - 1];
  if (when.year == today.year) return '${when.day} $month';
  return '${when.day} $month ${when.year}';
}

/// `10 Jan 2026` — always the full date, for anything printed or exported,
/// where "Today" is meaningless the day after.
String fullDate(DateTime when) =>
    '${when.day} ${_months[when.month - 1]} ${when.year}';

/// `2026-01-10`, for file names and machine-readable fields.
String isoDate(DateTime when) =>
    '${when.year.toString().padLeft(4, '0')}-'
    '${when.month.toString().padLeft(2, '0')}-'
    '${when.day.toString().padLeft(2, '0')}';

/// `14:05`, 24-hour, because a clinic log should not be ambiguous about am.
String clockTime(DateTime when) =>
    '${when.hour.toString().padLeft(2, '0')}:'
    '${when.minute.toString().padLeft(2, '0')}';

/// `10 Jan 2026, 14:05` — used wherever the exact moment a record was written
/// matters, which is everywhere an amendment is shown.
String stampLabel(DateTime when) => '${fullDate(when)}, ${clockTime(when)}';

/// Midnight at the start of [when]'s day, for comparing a stated visit date
/// against today without the clock time getting in the way.
DateTime startOfDay(DateTime when) =>
    DateTime(when.year, when.month, when.day);
