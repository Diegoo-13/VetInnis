// Utilidades de fechas y horas (sin dependencias externas).

const List<String> kMonthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const List<String> kWeekdayShort = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
const List<String> kDayNames = [
  'domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado',
];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

/// 0 = domingo ... 6 = sábado.
int dow0(DateTime d) => d.weekday % 7;

/// Horario real de la Clínica Veterinaria Innis: abierta TODOS los días
/// (lunes a domingo) de 8:00 am a 9:00 pm.
const int kClinicOpenH = 8;
const int kClinicCloseH = 21;
const String kClinicHoursLabel = 'Lunes a Domingo · 8:00 am – 9:00 pm';

/// La clínica abre todos los días: ya no hay días cerrados. Se conserva la
/// función para que el resto del código (calendario, agenda) siga igual.
bool isClinicClosed(DateTime d) => false;

DateTime nextOpenDay(DateTime from) {
  DateTime d = dateOnly(from);
  while (isClinicClosed(d)) {
    d = addDays(d, 1);
  }
  return d;
}

String pad2(int n) => n.toString().padLeft(2, '0');

String capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// 570 -> "9:30 am"
String minutesLabel(int m) {
  final int h = m ~/ 60;
  final int mm = m % 60;
  final int h12 = (h % 12 == 0) ? 12 : h % 12;
  return '$h12:${pad2(mm)} ${h >= 12 ? 'pm' : 'am'}';
}

/// 9 -> "9:00 am"
String hourLabel(int h) => minutesLabel(h * 60);

int minutesOfDay(DateTime d) => d.hour * 60 + d.minute;

DateTime atMinutes(DateTime day, int minutes) =>
    DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

String timeLabel(DateTime d) => minutesLabel(minutesOfDay(d));

/// "Mié 17 sep"
String formatDateShort(DateTime d) =>
    '${kWeekdayShort[dow0(d)]} ${d.day} ${kMonthNames[d.month - 1].substring(0, 3)}';

/// "Miércoles 17 de septiembre"
String formatDateLong(DateTime d) =>
    '${capitalize(kDayNames[dow0(d)])} ${d.day} de ${kMonthNames[d.month - 1]}';

/// "Noviembre 2026": encabezado para agrupar el historial por mes y año.
String monthYearLabel(DateTime d) => '${capitalize(kMonthNames[d.month - 1])} ${d.year}';

/// Precio con separador de miles: 4840 -> "\$4,840", 350 -> "\$350".
String money(int n) {
  final bool neg = n < 0;
  final String digits = n.abs().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '${neg ? '-' : ''}\$${out.toString()}';
}

bool overlaps(DateTime a1, DateTime a2, DateTime b1, DateTime b2) =>
    a1.isBefore(b2) && b1.isBefore(a2);

/// Horarios de 30 min en los que la clínica agenda (8:00 am - 8:30 pm; cierra a
/// las 9:00 pm).
List<int> clinicSlotMinutes() {
  final List<int> out = <int>[];
  for (int m = kClinicOpenH * 60; m < kClinicCloseH * 60; m += 30) {
    out.add(m);
  }
  return out;
}

/// Horarios disponibles para solicitar un servicio a domicilio.
final List<int> kHomeServiceTimes = <int>[
  for (int m = 9 * 60; m <= 20 * 60; m += 30) m,
];

// ======================= TELÉFONOS =======================

/// Solo los últimos 10 dígitos de un teléfono ("+52 418 151 8499" -> "4181518499").
/// Sirve para precargar los campos que aceptan exactamente 10 dígitos.
String phoneDigits10(String phone) {
  final String d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}

/// "4186904279" -> "(418) 690 4279" (formato visible del botón Llamar).
String phoneDisplay(String phone) {
  final String d = phoneDigits10(phone);
  if (d.length != 10) return phone.trim();
  return '(${d.substring(0, 3)}) ${d.substring(3, 6)} ${d.substring(6)}';
}

/// "4181518499" -> "+52 418 151 8499" (formato visible del botón WhatsApp).
String whatsappDisplay(String phone) {
  final String d = phoneDigits10(phone);
  if (d.length != 10) return phone.trim();
  return '+52 ${d.substring(0, 3)} ${d.substring(3, 6)} ${d.substring(6)}';
}
