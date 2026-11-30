import '../models/models.dart';
import '../utils/uuid.dart';

/// Datos en memoria de la sesión activa (caché). La fuente de verdad es
/// Supabase: [RemoteStore] llena estas listas al iniciar sesión y guarda cada
/// cambio que hace [AppState]. Arranca VACÍO: no hay datos de demostración.
class Repository {
  Repository();

  final List<Client> clients = <Client>[];
  final List<Pet> pets = <Pet>[];
  final List<Doctor> doctors = <Doctor>[];
  final List<Service> services = <Service>[];
  final List<Driver> drivers = <Driver>[];
  final List<Appointment> appointments = <Appointment>[];
  final List<Surgery> surgeries = <Surgery>[];

  /// Horarios apartados por Recepción (pacientes sin cita / mostrador).
  final List<TimeBlock> blocks = <TimeBlock>[];
  final List<HomeRequest> homeRequests = <HomeRequest>[];

  /// Cuentas de Recepción y Administración (los clientes y choferes viven en
  /// [clients] y [drivers]; todos juntos forman [users], la tabla `perfiles`).
  final List<AppUser> staff = <AppUser>[];

  /// Avisos dentro de la app (campana del cliente).
  final List<AppNotification> notifications = <AppNotification>[];

  List<AppUser> get users => <AppUser>[...clients, ...drivers, ...staff];

  AppUser? userByEmail(String email) {
    final String e = email.trim().toLowerCase();
    for (final AppUser u in users) {
      if (u.email.toLowerCase() == e) return u;
    }
    return null;
  }

  AppUser? userById(String id) {
    for (final AppUser u in users) {
      if (u.id == id) return u;
    }
    return null;
  }

  // Datos reales de la Clínica Veterinaria Innis (valores iniciales; al iniciar
  // sesión se reemplazan por la fila de la tabla `clinica`).
  //   Llamar / Urgencias -> tel:4186904279
  //   WhatsApp           -> https://wa.me/524181518499
  ClinicInfo clinic = ClinicInfo(
    phone: '(418) 690 4279',
    whatsapp: '+52 418 151 8499',
    email: 'innisvet@gmail.com',
    address: kClinicAddress,
  );

  // ---------- Folios de cita ----------
  //
  // El folio es un entero autoincremental del servidor (identity de PostgreSQL).
  // La app reserva un bloque con la función `reservar_folios` y los va usando
  // al agendar, para conocer el número de inmediato (y mostrarlo al cliente).
  final List<int> _folioPool = <int>[];

  bool get hasFolio => _folioPool.isNotEmpty;
  int get folioStock => _folioPool.length;

  void addFolios(Iterable<int> folios) {
    for (final int f in folios) {
      if (!_folioPool.contains(f)) _folioPool.add(f);
    }
    _folioPool.sort();
  }

  /// Siguiente folio reservado. Antes de llamarlo hay que revisar [hasFolio].
  int nextApptId() {
    if (_folioPool.isEmpty) throw StateError('No hay folios reservados');
    return _folioPool.removeAt(0);
  }

  /// Id nuevo (UUID v4). El prefijo se conserva solo por compatibilidad.
  String newId([String prefix = '']) => newUuid();

  Service serviceById(String id) => services.firstWhere((Service s) => s.id == id);

  Client? clientById(String id) {
    for (final Client c in clients) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Vacía todo (al cerrar sesión o antes de volver a cargar del servidor).
  void clear() {
    clients.clear();
    pets.clear();
    doctors.clear();
    services.clear();
    drivers.clear();
    appointments.clear();
    surgeries.clear();
    blocks.clear();
    homeRequests.clear();
    staff.clear();
    notifications.clear();
  }
}
