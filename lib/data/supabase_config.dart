const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://zuwywdjwjcscegkyfgxa.supabase.co',
);

/// Llave pública `anon` (segura para ir en la app: la protegen las políticas RLS).
const String kSupabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inp1d3l3ZGp3amNzY2Vna3lmZ3hhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU5Nzk4MjAsImV4cCI6MjExMTU1NTgyMH0.YOukLg3GAcDqOb75M7In851Q_nPlKfhqHJbVBSuCxys',
);

/// Esquema de la app para volver del inicio de sesión con Google (Android/iOS).
/// Debe coincidir con el intent-filter de AndroidManifest.xml y con la lista
/// "Redirect URLs" de Supabase.
const String kAuthRedirectUrl = 'io.vetinnis://login-callback';

/// Buckets de Supabase Storage (los crea vetcare_ddl.sql).
const String kBucketPerfiles = 'perfiles';
const String kBucketMascotas = 'mascotas';
const String kBucketMedicos = 'medicos';

/// ¿Ya se pegaron las credenciales reales?
bool get isSupabaseConfigured =>
    kSupabaseUrl.startsWith('https://') &&
    !kSupabaseUrl.contains('TU-PROYECTO') &&
    !kSupabaseAnonKey.startsWith('TU_');