/// Formato local simple (es-AR): 12345 -> "12.345", 5.625 -> "5,63".
String formatSteps(int steps) {
  final digits = steps.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return steps < 0 ? '-$buffer' : buffer.toString();
}

String formatKm(double km) => km.toStringAsFixed(2).replaceAll('.', ',');

String formatDayMonth(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month';
}

String formatTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

const List<String> _weekdays = [
  '',
  'Lun',
  'Mar',
  'Mié',
  'Jue',
  'Vie',
  'Sáb',
  'Dom',
];

/// Etiqueta corta según cuántos días hace: Hoy, Ayer o día de semana.
String dayLabel(DateTime date, int daysAgo) {
  if (daysAgo == 0) return 'Hoy';
  if (daysAgo == 1) return 'Ayer';
  return _weekdays[date.weekday];
}
