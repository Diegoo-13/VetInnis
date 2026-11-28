/// Cuenta que devuelve el proveedor de Google (solo lo necesario).
class GoogleAccount {
  const GoogleAccount({required this.email, required this.name});
  final String email;
  final String name;
}

/// "Continuar con Google". AppState solo conoce esta interfaz.
///
/// SEGURIDAD (OWASP M1/M3):
///  - La app NUNCA manda un rol. El rol `cliente` lo asigna el servidor con el
///    trigger `handle_new_user` (ver vetcare_ddl.sql), así nadie puede
///    autoasignarse `recepcion`, `chofer` ni `admin`.
///  - Solo se usa la llave pública `anon`; la `service_role` jamás va en Flutter.
abstract class GoogleAuthGateway {
  /// true = prototipo: la pantalla simula la cuenta elegida.
  bool get isSimulated;

  /// Abre el flujo OAuth y devuelve la cuenta, o null si el usuario canceló.
  Future<GoogleAccount?> signIn();
}

/// Prototipo sin backend: la pantalla de acceso muestra un selector simulado.
class MockGoogleAuthGateway implements GoogleAuthGateway {
  const MockGoogleAuthGateway();

  @override
  bool get isSimulated => true;

  @override
  Future<GoogleAccount?> signIn() async => null;
}

// -----------------------------------------------------------------------------
// Integración con Supabase OAuth (cuando se agregue `supabase_flutter`):
//
// 1. pubspec.yaml:  supabase_flutter: ^2.8.0
// 2. Supabase > Authentication > Providers > Google: activar y pegar el
//    Client ID / Secret de Google Cloud. Redirect: io.vetinnis://login-callback
// 3. AndroidManifest: intent-filter con android:scheme="io.vetinnis"
//    android:host="login-callback".
// 4. Implementación:
//
// class SupabaseGoogleAuthGateway implements GoogleAuthGateway {
//   @override
//   bool get isSimulated => false;
//
//   @override
//   Future<GoogleAccount?> signIn() async {
//     final SupabaseClient sb = Supabase.instance.client;
//     final bool ok = await sb.auth.signInWithOAuth(
//       OAuthProvider.google,
//       redirectTo: 'io.vetinnis://login-callback',
//     );
//     if (!ok) return null;
//     final AuthState st = await sb.auth.onAuthStateChange
//         .firstWhere((AuthState s) => s.event == AuthChangeEvent.signedIn);
//     final User? u = st.session?.user;
//     if (u == null || u.email == null) return null;
//     return GoogleAccount(email: u.email!, name: (u.userMetadata?['full_name'] ?? '') as String);
//   }
// }
//
// 5. main.dart:  AppState(googleAuth: SupabaseGoogleAuthGateway())
// -----------------------------------------------------------------------------
