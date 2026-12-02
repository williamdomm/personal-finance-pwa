String _pad(int n) => n.toString().padLeft(2, '0');

/// `YYYY-MM-DD` of a local date.
String isoDay(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// Today as `YYYY-MM-DD`.
String todayIso() => isoDay(DateTime.now());

/// Current month as `YYYY-MM`.
String thisMonth() => todayIso().substring(0, 7);

/// Local timestamp `YYYY-MM-DD HH:MM:SS` (v1 `createdAt` format).
String stamp([DateTime? at]) {
  final d = at ?? DateTime.now();
  return '${isoDay(d)} ${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}';
}

/// `YYYY-MM` shifted by [delta] months.
String shiftMonth(String month, int delta) {
  final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
  final d = DateTime(y, m + delta);
  return '${d.year}-${_pad(d.month)}';
}

/// Parses `YYYY-MM-DD` as a local date.
DateTime parseDay(String s) => DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));

int daysInMonth(String month) {
  final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
  return DateTime(y, m + 1, 0).day;
}

/// Index (0 = Monday) of the first day of [month].
int firstWeekdayIndex(String month) => (parseDay('$month-01').weekday - 1) % 7;

final _dayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
bool isIsoDay(String s) => _dayRe.hasMatch(s);
