import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'logic/app_scope.dart';
import 'logic/app_state.dart';
import 'models/models.dart';
import 'screens/force_password_screen.dart';
import 'screens/login_screen.dart';
import 'screens/role_shell.dart';
import 'screens/splash_screen.dart';
import 'services/camera_permission.dart';
import 'services/location_service.dart';
import 'services/notification_service.dart';
import 'theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VetInnisApp());
}

/// GPS real en teléfono y web; simulado en escritorio (sin GPS).
bool get _hasGps =>
    kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

class VetInnisApp extends StatefulWidget {
  const VetInnisApp({super.key});

  @override
  State<VetInnisApp> createState() => _VetInnisAppState();
}

class _VetInnisAppState extends State<VetInnisApp> with WidgetsBindingObserver {
  late final AppState _state = AppState(
    locationService: _hasGps ? const GeolocatorLocationService() : const MockLocationService(),
    notificationService:
        LocalNotificationService.supported ? LocalNotificationService() : const SilentNotificationService(),
  );

  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Al abrir la app: prepara las notificaciones y pide los permisos de
    // notificaciones, cámara y ubicación (Android 13+ / iOS).
    _state.notifications.init();
    WidgetsBinding.instance.addPostFrameCallback((_) => requestStartupPermissions());
    // Inicia Supabase y valida la sesión guardada (la pantalla de carga muestra el avance).
    _state.bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // Al volver a la app: guarda lo pendiente al salir y recarga al regresar.
    if (lifecycle == AppLifecycleState.resumed) {
      _state.refreshNow();
    } else if (lifecycle == AppLifecycleState.paused) {
      _state.remote.flush();
    }
  }

  void _retryBoot() {
    setState(() => _splashDone = false);
    _state.bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: MaterialApp(
        title: 'VetInnis',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Español: el DatePicker (fecha de nacimiento, citas) sale en español.
        locale: const Locale('es', 'MX'),
        supportedLocales: const <Locale>[Locale('es', 'MX'), Locale('es')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // En escritorio / web la app se ve como una columna tipo teléfono.
        builder: (BuildContext context, Widget? child) {
          return Container(
            color: const Color(0xFFEEF1F8),
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        home: _Root(splashDone: _splashDone, onSplashDone: () => setState(() => _splashDone = true), onRetry: _retryBoot),
      ),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root({required this.splashDone, required this.onSplashDone, required this.onRetry});

  final bool splashDone;
  final VoidCallback onSplashDone;
  final VoidCallback onRetry;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);

    // Pantalla de carga 0 % -> 100 % mientras Supabase inicia y se valida la sesión.
    if (state.bootError != null) {
      return SplashScreen(progress: state.bootProgress, error: state.bootError, onRetry: widget.onRetry);
    }
    if (!state.booted || !widget.splashDone) {
      return SplashScreen(progress: state.bootProgress, onFinished: widget.onSplashDone);
    }

    // Mensajes pendientes (p. ej. errores al guardar): se muestran una sola vez.
    final String? msg = state.takeMessage();
    if (msg != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toast(context, msg);
      });
    }

    final Role? role = state.role;
    if (role == null) return const LoginScreen();
    // Cuenta creada por el Administrador: debe cambiar la contraseña provisional.
    if (state.currentUser?.mustChangePassword == true) return const ForcePasswordScreen();
    // Ruteo por rol: cada cuenta entra a su propio panel.
    return RoleShell(key: ValueKey<Role>(role), role: role);
  }
}
