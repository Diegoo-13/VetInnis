import 'package:url_launcher/url_launcher.dart';

import 'formatters.dart';

// =============================================================================
// Contacto con url_launcher (llamada, WhatsApp, correo, mapas).
//
// REGLA DE PRIVACIDAD: solo Recepción llama o escribe a clientes y choferes.
// Cliente y Chofer solo pueden "Llamar a Recepción" (teléfono de la clínica).
// Esta clase no decide quién puede usarla: las pantallas de Recepción reciben
// los teléfonos desde AppState, que solo los entrega al rol Recepción.
// =============================================================================

class ContactLauncher {
  const ContactLauncher._();

  /// Deja solo los dígitos: "477 123-4567" -> "4771234567".
  static String digits(String phone) => phone.replaceAll(RegExp(r'[^0-9]'), '');

  /// Número en formato internacional para WhatsApp. Si tiene 10 dígitos se
  /// asume México (52).
  static String whatsappNumber(String phone) {
    final String d = digits(phone);
    return d.length == 10 ? '52$d' : d;
  }

  static Uri phoneUri(String phone) => Uri(scheme: 'tel', path: digits(phone));

  static Uri whatsappUri(String phone, String message) {
    return Uri.https('wa.me', '/${whatsappNumber(phone)}', <String, String>{'text': message});
  }

  static Uri emailUri(String email, {String subject = '', String body = ''}) {
    return Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: <String, String>{
        if (subject.isNotEmpty) 'subject': subject,
        if (body.isNotEmpty) 'body': body,
      },
    );
  }

  /// Devuelve false si el teléfono/URL no se pudo abrir (la pantalla avisa).
  static Future<bool> _open(Uri uri, {LaunchMode mode = LaunchMode.platformDefault}) async {
    try {
      return await launchUrl(uri, mode: mode);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> call(String phone) {
    if (digits(phone).isEmpty) return Future<bool>.value(false);
    return _open(phoneUri(phone));
  }

  static Future<bool> whatsapp(String phone, String message) {
    if (digits(phone).isEmpty) return Future<bool>.value(false);
    return _open(whatsappUri(phone, message), mode: LaunchMode.externalApplication);
  }

  static Future<bool> email(String address, {String subject = '', String body = ''}) {
    if (address.trim().isEmpty) return Future<bool>.value(false);
    return _open(emailUri(address, subject: subject, body: body));
  }

  /// Abre Google Maps o Waze (el chofer elige). Es solo navegación: no hay GPS
  /// en vivo dentro de la app.
  static Future<bool> openUrl(String url) {
    return _open(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

/// Mensajes prellenados de WhatsApp. Se mantienen aquí para que sean fáciles de
/// ajustar y para que ningún mensaje al cliente revele datos del chofer (ni al
/// chofer, datos del cliente más allá de lo necesario).
class ContactMessages {
  const ContactMessages._();

  static String apptReminder({
    required String clientFirstName,
    required DateTime when,
    required String pets,
  }) {
    return 'Hola $clientFirstName, te escribimos de la Clínica Veterinaria Innis para '
        'recordarte la cita de $pets el ${formatDateLong(when)} a las ${timeLabel(when)}. '
        '¿Nos confirmas tu asistencia?';
  }

  static String apptConfirmed({
    required String clientFirstName,
    required DateTime when,
    required String pets,
  }) {
    return 'Hola $clientFirstName, tu cita de $pets quedó confirmada para el '
        '${formatDateLong(when)} a las ${timeLabel(when)}. ¡Te esperamos!';
  }

  static String apptRescheduled({
    required String clientFirstName,
    required DateTime when,
    required String pets,
  }) {
    return 'Hola $clientFirstName, la cita de $pets se reprogramó para el '
        '${formatDateLong(when)} a las ${timeLabel(when)}. Si no te acomoda, avísanos.';
  }

  /// Aviso de Recepción al cliente sobre su servicio a domicilio. No incluye el
  /// teléfono del chofer.
  static String homeServiceToClient({
    required String clientFirstName,
    required String pet,
    required String statusText,
    required DateTime date,
    required int timeMinutes,
  }) {
    return 'Hola $clientFirstName, sobre el servicio a domicilio de $pet '
        '(${formatDateShort(date)} · ${minutesLabel(timeMinutes)}): $statusText';
  }

  /// Instrucciones de Recepción al chofer. Solo nombre de pila del cliente,
  /// nunca su teléfono.
  static String homeServiceToDriver({
    required String driverFirstName,
    required String pet,
    required String clientFirstName,
    required String address,
    required DateTime date,
    required int timeMinutes,
    required String mapsUrl,
  }) {
    return 'Hola $driverFirstName, tienes un servicio a domicilio: $pet (cliente: $clientFirstName) '
        'el ${formatDateShort(date)} a las ${minutesLabel(timeMinutes)}. '
        'Dirección: $address. Mapa: $mapsUrl';
  }

  static String generalToClient(String clientFirstName) =>
      'Hola $clientFirstName, te escribimos de la Clínica Veterinaria Innis.';

  static String generalToDriver(String driverFirstName) =>
      'Hola $driverFirstName, te escribe Recepción de la Clínica Veterinaria Innis.';

  /// Mensaje de Cliente/Chofer hacia Recepción.
  static String toReception(String who) =>
      'Hola, soy $who y necesito apoyo de Recepción de VetInnis.';
}
