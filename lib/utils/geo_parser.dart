/// Lee coordenadas de un texto pegado por el usuario: enlaces de Google Maps
/// (`.../@21.15,-100.93,17z`, `?q=21.15,-100.93`, `ll=`, `destination=`) o
/// coordenadas sueltas (`21.1569, -100.9321`). Devuelve null si no encuentra
/// un par válido.
///
/// Los enlaces cortos (maps.app.goo.gl/…) no traen las coordenadas en el texto:
/// hay que abrirlos y copiar las coordenadas del pin.
class GeoParser {
  const GeoParser._();

  static final RegExp _pair = RegExp(r'(-?\d{1,2}\.\d{3,})\s*,\s*(-?\d{1,3}\.\d{3,})');

  /// [lat, lng] o null.
  static List<double>? parse(String text) {
    final String t = Uri.decodeFull(text.trim().replaceAll('%2C', ','));
    for (final RegExpMatch m in _pair.allMatches(t)) {
      final double? lat = double.tryParse(m.group(1)!);
      final double? lng = double.tryParse(m.group(2)!);
      if (lat == null || lng == null) continue;
      if (lat.abs() > 90 || lng.abs() > 180) continue;
      return <double>[lat, lng];
    }
    return null;
  }

  /// true si parece un enlace corto de Google Maps (sin coordenadas visibles).
  static bool isShortLink(String text) =>
      text.contains('goo.gl') || text.contains('maps.app');
}
