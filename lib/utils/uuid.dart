import 'dart:math';

final Random _rng = Random.secure();

/// UUID v4 (aleatorio). Los ids de mascotas, detalles de cita, cirugías,
/// horarios apartados, avisos y solicitudes se generan en la app con este
/// formato, que es el `uuid` de PostgreSQL: así se pueden guardar en Supabase
/// sin pedir el id al servidor.
String newUuid() {
  final List<int> b = List<int>.generate(16, (_) => _rng.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // versión 4
  b[8] = (b[8] & 0x3f) | 0x80; // variante RFC 4122
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-'
      '${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}
