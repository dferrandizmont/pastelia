/// Calendar date without time or time zone. All the arithmetic goes through
/// UTC epoch days, so a daylight-saving change can never move a day.
///
/// The review rules count days, not moments: «seven days from the first
/// open» means seven different days, whatever the hour was.
final class CivilDate implements Comparable<CivilDate> {
  const CivilDate(this.year, this.month, this.day);

  /// The local fields of [dt]; the time of the day is dropped.
  factory CivilDate.fromDateTime(DateTime dt) =>
      CivilDate(dt.year, dt.month, dt.day);

  /// The date of the epoch day [epochDay] (days since 1970-01-01).
  factory CivilDate.fromEpochDay(int epochDay) {
    final moment = DateTime.fromMillisecondsSinceEpoch(
      epochDay * Duration.millisecondsPerDay,
      isUtc: true,
    );
    return CivilDate(moment.year, moment.month, moment.day);
  }

  /// Reads `yyyy-MM-dd`; throws [FormatException] on anything else.
  factory CivilDate.parse(String iso) {
    final match = _pattern.firstMatch(iso);
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      if (month >= 1 && month <= 12 && day >= 1 && day <= _daysIn(year, month)) {
        return CivilDate(year, month, day);
      }
    }
    throw FormatException('Invalid civil date', iso);
  }

  static final _pattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  final int year;
  final int month;
  final int day;

  /// Days since 1970-01-01, in UTC.
  int get epochDay =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// The date [days] away: negative goes to the past.
  CivilDate addDays(int days) => CivilDate.fromEpochDay(epochDay + days);

  /// `this - other` in days (positive when this is later).
  int differenceInDays(CivilDate other) => epochDay - other.epochDay;

  bool isBefore(CivilDate other) => compareTo(other) < 0;

  bool isAfter(CivilDate other) => compareTo(other) > 0;

  /// `yyyy-MM-dd`.
  String toIso() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  static int _daysIn(int year, int month) =>
      DateTime.utc(year, month + 1, 0).day;

  @override
  int compareTo(CivilDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is CivilDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}
