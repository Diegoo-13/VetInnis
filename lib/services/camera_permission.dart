import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../widgets/common.dart';

/// Pide EXPLÍCITAMENTE el permiso de cámara (Permission.camera) antes de abrir
/// image_picker. Devuelve true si se puede usar la cámara.
///
///  - Concedido: true.
///  - Denegado: muestra un aviso claro y devuelve false.
///  - Denegado para siempre: ofrece abrir los Ajustes de la app.
/// En web y escritorio no aplica (devuelve true y image_picker decide).
Future<bool> ensureCameraPermission(BuildContext context) async {
  final bool mobile =
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  if (!mobile) return true;

  PermissionStatus status = await Permission.camera.status;
  if (status.isGranted || status.isLimited) return true;

  if (!status.isPermanentlyDenied) {
    status = await Permission.camera.request();
    if (status.isGranted || status.isLimited) return true;
  }

  if (!context.mounted) return false;
  if (status.isPermanentlyDenied || status.isRestricted) {
    final bool? open = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Permiso de cámara desactivado'),
        content: const Text(
          'VetInnis necesita la cámara para tomar la foto. Actívala en Ajustes > Permisos > Cámara.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ahora no')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Abrir ajustes')),
        ],
      ),
    );
    if (open == true) await openAppSettings();
    return false;
  }

  toast(context, 'Sin permiso de cámara no se puede tomar la foto. Puedes elegir una de la galería.');
  return false;
}


/// Al ABRIR la app (Android / iOS) pide de una vez los permisos que usa:
/// notificaciones (avisos de citas), cámara (fotos) y ubicación ("Usar mi
/// ubicación" a domicilio). Si el usuario los niega, la app sigue funcionando
/// y se vuelven a pedir justo cuando se necesitan.
Future<void> requestStartupPermissions() async {
  final bool mobile =
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  if (!mobile) return;
  try {
    await <Permission>[
      Permission.notification,
      Permission.camera,
      Permission.locationWhenInUse,
    ].request();
  } catch (_) {
    // Sin permisos la app funciona igual; se piden de nuevo al usar cada función.
  }
}
