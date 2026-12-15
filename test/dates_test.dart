import 'package:clinicbook/domain/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 5, 10, 14, 5);

  group('dayLabel', () {
    test('names today and yesterday', () {
      expect(dayLabel(DateTime(2026, 5, 10, 9), today: today), 'Today');
      expect(dayLabel(DateTime(2026, 5, 9, 23), today: today), 'Yesterday');
    });

    test('drops the year inside this year, keeps it before', () {
      expect(dayLabel(DateTime(2026, 1, 3), today: today), '3 Jan');
      expect(dayLabel(DateTime(2024, 12, 31), today: today), '31 Dec 2024');
    });

    test('crosses a month and a year boundary', () {
      expect(
        dayLabel(DateTime(2025, 12, 31), today: DateTime(2026, 1, 1)),
        'Yesterday',
      );
    });
  });

  test('fullDate is always the whole date', () {
    expect(fullDate(DateTime(2026, 5, 10)), '10 May 2026');
    expect(fullDate(DateTime(2026, 1, 1)), '1 Jan 2026');
  });

  test('isoDate pads to a sortable form', () {
    expect(isoDate(DateTime(2026, 1, 3)), '2026-01-03');
  });

  test('clockTime is 24-hour and padded', () {
    expect(clockTime(DateTime(2026, 5, 10, 9, 5)), '09:05');
    expect(clockTime(DateTime(2026, 5, 10, 14, 30)), '14:30');
    expect(clockTime(DateTime(2026, 5, 10, 0, 0)), '00:00');
  });

  test('stampLabel joins the two, for when a record was written', () {
    expect(stampLabel(DateTime(2026, 5, 10, 14, 5)), '10 May 2026, 14:05');
  });

  test('sameDay ignores the clock', () {
    expect(
      sameDay(DateTime(2026, 5, 10, 0, 1), DateTime(2026, 5, 10, 23, 59)),
      isTrue,
    );
    expect(sameDay(DateTime(2026, 5, 10), DateTime(2026, 5, 11)), isFalse);
  });

  test('startOfDay drops the clock', () {
    expect(startOfDay(DateTime(2026, 5, 10, 14, 5)), DateTime(2026, 5, 10));
  });
}
