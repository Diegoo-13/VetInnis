// =============================================================================
// Interruptor único para alternar entre datos de demostración (en memoria,
// sin internet) y Supabase real.
//
// Mientras no se conecten las credenciales de Supabase, se deja en `true`
// para seguir haciendo demos sin conexión. Para conectar Supabase:
//
//   1. pubspec.yaml: agrega `supabase_flutter: ^2.8.0` y ejecuta
//      `flutter pub get` (requiere internet; no se incluye en este .zip).
//   2. Inicializa Supabase en main.dart con la URL y la anon key del proyecto
//      (NUNCA la service_role key: ver lib/services/google_auth_service.dart).
//   3. Cambia [useMockData] a `false`.
//   4. Reemplaza `Repository.seed` (lib/data/repository.dart) por una capa
//      que lea/escriba en Supabase, y `MockGoogleAuthGateway` por
//      `SupabaseGoogleAuthGateway` (ver lib/services/google_auth_service.dart,
//      que ya trae la implementación comentada lista para copiar).
//
// Con [useMockData] en `false` y sin una capa de Supabase todavía conectada,
// el Repository arranca vacío (sin datos de ejemplo) en vez de fallar: así
// se puede ir construyendo la integración por partes.
// =============================================================================
const bool useMockData = true;
