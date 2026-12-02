/// Date helpers. The API sends calendar dates as `yyyy-MM-dd` and instants as ISO-8601 UTC.
const _months = [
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

/// `yyyy-MM-dd` for the API (no time zone involved).
String apiDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses `yyyy-MM-dd` into a local calendar date at midnight, or returns null.
DateTime? tryParseApiDate(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  final date = DateTime(y, m, d);
  // DateTime silently rolls 2026-02-31 over to March; reject that.
  return date.year == y && date.month == m && date.day == d ? date : null;
}

/// "02 Dec 2026"
String displayDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]} ${date.year}';

/// "02 Dec 2026, 14:05" in the viewer's local time.
String displayDateTime(DateTime instant) {
  final local = instant.toLocal();
  return '${displayDate(local)}, '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// "Expired 3 days ago", "Expires today", "Expires in 9 days".
String describeDaysRemaining(int days) {
  if (days < 0) {
    final ago = -days;
    return 'Expired $ago ${ago == 1 ? 'day' : 'days'} ago';
  }
  if (days == 0) return 'Expires today';
  return 'Expires in $days ${days == 1 ? 'day' : 'days'}';
}
