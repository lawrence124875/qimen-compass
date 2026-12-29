import 'dart:convert';

/// 一筆要放進行事曆的時段。
class CalendarEntry {
  const CalendarEntry({required this.title, required this.body, required this.startUtc, required this.endUtc});

  final String title, body;
  final DateTime startUtc, endUtc;
}

/// 產生 .ics（RFC 5545）：分享給家人，或手機沒有可用的行事曆 App 時使用。純函式。
/// 時間一律用 UTC，對方在別的時區也會是同一時刻；[remindMinutes] 為 null 時不附提醒。
String buildIcs(CalendarEntry e, {int? remindMinutes, required DateTime now}) {
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//LC Lab//Qimen Compass//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'BEGIN:VEVENT',
    'UID:${e.startUtc.millisecondsSinceEpoch}-${now.microsecondsSinceEpoch}@qimen-compass',
    'DTSTAMP:${_utc(now)}',
    'DTSTART:${_utc(e.startUtc)}',
    'DTEND:${_utc(e.endUtc)}',
    'SUMMARY:${_escape(e.title)}',
    'DESCRIPTION:${_escape(e.body)}',
    if (remindMinutes != null) ...[
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:${_escape(e.title)}',
      'TRIGGER:-PT${remindMinutes}M',
      'END:VALARM',
    ],
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return '${lines.map(_fold).join('\r\n')}\r\n';
}

String _utc(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

String _escape(String s) =>
    s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\r\n', '\n').replaceAll('\n', '\\n');

/// 每行最多 75 個位元組，超過就折行（下一行以空白開頭），不切斷一個字。
String _fold(String line) {
  final out = StringBuffer();
  var used = 0;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final n = utf8.encode(ch).length;
    if (used + n > 75) {
      out.write('\r\n ');
      used = 1;
    }
    out.write(ch);
    used += n;
  }
  return out.toString();
}
