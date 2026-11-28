import 'package:geolocator/geolocator.dart';

import '../models/models.dart';

/// Punto geográfico (latitud / longitud).
class GeoPoint {
  const GeoPoint(this.lat, this.lng);
  final double lat;
  final double lng;

  String get label => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

/// Servicio de ubicación del botón "Usar mi ubicación actual".
/// Las pantallas solo conocen esta interfaz; main.dart decide la implementación.
abstract class LocationService {
  /// Devuelve la posición actual o null si no hay permiso / GPS apagado.
  Future<GeoPoint?> currentPosition();
}

/// GPS real con `geolocator`. Pide permiso en tiempo de ejecución y usa la
/// máxima precisión ([LocationAccuracy.best]) para que la distancia/tiempo desde
/// la clínica y la ruta de Google Maps coincidan con el domicilio exacto.
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<GeoPoint?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return GeoPoint(pos.latitude, pos.longitude);
    } catch (_) {
      // Sin señal, tiempo agotado o plataforma sin GPS: la pantalla pide la dirección.
      return null;
    }
  }
}

/// Ubicación simulada (pruebas y escritorio, donde no hay GPS).
class MockLocationService implements LocationService {
  const MockLocationService();

  @override
  Future<GeoPoint?> currentPosition() async {
    await Future<void>.delayed(const Duration(milliseconds: 700)); // simula buscar GPS
    return const GeoPoint(kMockLatitude, kMockLongitude);
  }
}
