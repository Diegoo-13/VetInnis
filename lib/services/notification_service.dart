import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notificaciones nativas del sistema (barra de Android / centro de iOS).
/// AppState solo conoce esta interfaz; el historial sigue en la campanita.
abstract class NotificationService {
  /// Prepara el plugin y pide permiso al usuario (Android 13+ / iOS).
  Future<void> init();

  /// Muestra una notificación en la barra del sistema.
  Future<void> show({required String title, required String body});
}

/// Implementación con `flutter_local_notifications`.
class LocalNotificationService implements NotificationService {
  LocalNotificationService();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 1;

  static const String _channelId = 'vetinnis_avisos';
  static const String _channelName = 'Avisos de VetInnis';

  /// Solo Android e iOS tienen notificaciones nativas en este proyecto.
  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      const InitializationSettings settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings);
      // Android 13+ (API 33): diálogo del sistema "Permitir notificaciones".
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      _ready = true;
    } catch (e) {
      debugPrint('Notificaciones no disponibles: $e');
    }
  }

  @override
  Future<void> show({required String title, required String body}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        _nextId++,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Recordatorios de citas y cambios de estado',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('No se pudo mostrar la notificación: $e');
    }
  }
}

/// Sin notificaciones nativas (pruebas, web y escritorio): solo la campanita.
class SilentNotificationService implements NotificationService {
  const SilentNotificationService();

  @override
  Future<void> init() async {}

  @override
  Future<void> show({required String title, required String body}) async {}
}
