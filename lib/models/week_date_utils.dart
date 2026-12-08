import 'package:intl/intl.dart';

class WeekDateUtils {
  const WeekDateUtils._();

  static final RegExp _isoPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static DateTime mondayOf(DateTime date) {
    final localDay = DateTime(date.year, date.month, date.day);
    final daysFromMonday = localDay.weekday - DateTime.monday;
    return DateTime(
      localDay.year,
      localDay.month,
      localDay.day - daysFromMonday,
    );
  }

  static String toIsoDate(DateTime date) {
    final monday = mondayOf(date);
    final y = monday.year.toString().padLeft(4, '0');
    final m = monday.month.toString().padLeft(2, '0');
    final d = monday.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime parseIsoMonday(String isoDate) {
    final match = _isoPattern.firstMatch(isoDate);
    if (match == null) {
      throw FormatException('Expected YYYY-MM-DD date, got "$isoDate"');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      throw FormatException('Invalid calendar date "$isoDate"');
    }
    return mondayOf(candidate);
  }

  static String normalizeIsoMonday(String isoDate) {
    return toIsoDate(parseIsoMonday(isoDate));
  }

  static String shiftWeeks(String weekStartIso, int deltaWeeks) {
    final monday = parseIsoMonday(weekStartIso);
    return toIsoDate(
      DateTime(monday.year, monday.month, monday.day + (deltaWeeks * 7)),
    );
  }

  static String formatWeekRange(String weekStartIso) {
    final start = parseIsoMonday(weekStartIso);
    final end = DateTime(start.year, start.month, start.day + 6);
    final formatter = DateFormat('MMM d');
    if (start.year != end.year) {
      final fullFormatter = DateFormat('MMM d, y');
      return '${fullFormatter.format(start)} – ${fullFormatter.format(end)}';
    }
    return '${formatter.format(start)} – ${formatter.format(end)}';
  }
}
