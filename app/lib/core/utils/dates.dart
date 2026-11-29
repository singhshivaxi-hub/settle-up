import 'package:intl/intl.dart';

abstract final class Dates {
  static final _day = DateFormat('d MMM');
  static final _dayYear = DateFormat('d MMM yyyy');
  static final _month = DateFormat('MMMM yyyy');
  static final _monthShort = DateFormat('MMM');
  static final _time = DateFormat('h:mm a');

  static DateTime parse(dynamic v) => v is DateTime ? v : DateTime.parse(v as String).toLocal();
  static DateTime? tryParse(dynamic v) => v == null ? null : parse(v);

  static String day(DateTime d) => d.year == DateTime.now().year ? _day.format(d) : _dayYear.format(d);
  static String full(DateTime d) => _dayYear.format(d);
  static String month(DateTime d) => _month.format(d);
  static String monthShort(DateTime d) => _monthShort.format(d);
  static String dayTime(DateTime d) => '${day(d)}, ${_time.format(d)}';

  /// "just now", "5m", "3h", "yesterday", "4 Mar"
  static String relative(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return day(d);
  }
}
