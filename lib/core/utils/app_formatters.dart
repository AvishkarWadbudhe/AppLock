class AppFormatters {
  const AppFormatters._();

  static const List<String> _months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String time(DateTime date) {
    final int hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final String minute = date.minute.toString().padLeft(2, '0');
    final String period = date.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  static String clock(DateTime date) {
    final int hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final String minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String clockWithPeriod(DateTime date) {
    final String period = date.hour >= 12 ? 'PM' : 'AM';
    return '${clock(date)} $period';
  }

  static String minutesOfDay(int minutes) {
    final int hour24 = (minutes ~/ 60) % 24;
    final int minute = minutes % 60;
    final int hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final String period = hour24 >= 12 ? 'PM' : 'AM';
    return '$hour:${minute.toString().padLeft(2, '0')} $period';
  }

  static String dateLong(DateTime date) {
    return '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} '
        '${date.day}';
  }

  static String monthDay(DateTime date) {
    return '${_months[date.month - 1]} ${date.day}';
  }

  static String dayLabel(DateTime date) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime target = DateTime(date.year, date.month, date.day);
    final int diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return dateLong(date);
  }

  static String relative(DateTime date) {
    final Duration diff = DateTime.now().difference(date);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return monthDay(date);
  }

  static String greeting([DateTime? now]) {
    final int hour = (now ?? DateTime.now()).hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  static String weekdayShort(int isoDay) {
    return <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'][isoDay - 1];
  }

  static String weekdayName(int isoDay) {
    return _weekdays[isoDay - 1];
  }

  static String delayLabel(int seconds) {
    if (seconds == 0) return 'Immediately';
    if (seconds < 60) return '$seconds seconds';
    if (seconds == 60) return '1 minute';
    if (seconds % 60 == 0) return '${seconds ~/ 60} minutes';
    return '$seconds seconds';
  }
}
