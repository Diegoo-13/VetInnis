import 'dart:async';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supa;

import '../data/remote_store.dart';
import '../data/repository.dart';
import '../data/supabase_config.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';

/// Consultorios de la clínica (son 4).
const List<String> kRooms = [
  'Consultorio 1', 'Consultorio 2', 'Consultorio 3', 'Consultorio 4',
];

/// Textos fijos de la app (los usan varias pantallas).
const String kReminderNotice = 'Recepción te avisará mediante la aplicación o notificaciones.';
const String kPaymentNotice = 'El pago de los servicios se realiza exclusivamente en la sucursal física.';

/// Filtro de la agenda de Recepción: Todas | En Clínica | A Domicilio | En sala.
/// "En sala" = mascotas que ya hicieron check-in y están en la clínica.
enum ApptMode { todas, enClinica, aDomicilio, enSala }

extension ApptModeLabel on ApptMode {
  String get label {
    if (this == ApptMode.enClinica) return 'En Clínica';
    if (this == ApptMode.aDomicilio) return 'A Domicilio';
    if (this == ApptMode.enSala) return 'En sala';
    return 'Todas';
  }
}

/// Datos de la recolección a domicilio que el cliente captura al agendar.
class HomePickup {
  HomePickup({
    required this.address,
    this.lat,
    this.lng,
    this.returnHome = true,
    this.companionName = '',
    this.carrier,
    this.notes = '',
  });

  final String address;
  final double? lat;
  final double? lng;

  /// ¿Requiere regreso a domicilio?
  final bool returnHome;

  /// ¿Quién acompaña / recibe? Vacío = "No requiere".
  final String companionName;

  /// Tamaño de transportadora (null = aún no elige; es obligatorio).
  final CarrierSize? carrier;

  /// "Notas al chofer".
  final String notes;
}

/// Primer horario libre encontrado (la fecha y la hora; el médico y el
/// consultorio los asigna Recepción después).
class SlotSuggestion {
  SlotSuggestion(this.date, this.minutes);
  final DateTime date;
  final int minutes;
}

/// Una mascota de la cita con los servicios que se le harán.
class BookingItem {
  BookingItem({required this.petId, required this.serviceIds});
  final String petId;
  final List<String> serviceIds;
}

class BookingResult {
  BookingResult({this.error, this.appointment, this.assigned = false, this.conflict = false});
  final String? error;
  final Appointment? appointment;

  /// Recepción: ya tiene médico y consultorio en todos los servicios.
  final bool assigned;
  final bool conflict;
}

class SurgeryResult {
  SurgeryResult({this.error, this.cancelled = 0});
  final String? error;

  /// Citas canceladas porque el médico tenía cita en ese rango.
  final int cancelled;
}

class PatientResult {
  PatientResult({this.error, this.client, this.pet});
  final String? error;
  final Client? client;
  final Pet? pet;
}

/// Resultado de la búsqueda universal de Recepción.
class SearchResults {
  SearchResults({required this.clients, required this.appointments});
  final List<Client> clients;
  final List<Appointment> appointments;
  bool get isEmpty => clients.isEmpty && appointments.isEmpty;
}

/// Capa de lógica de negocio (hace de "fachada" para la presentación).
/// Todas las pantallas leen y modifican datos solo a través de esta clase.
class AppState extends ChangeNotifier {
  AppState({
    Repository? repository,
    LocationService? locationService,
    NotificationService? notificationService,
  })  : repo = repository ?? Repository(),
        locationService = locationService ?? const MockLocationService(),
        notifications = notificationService ?? const SilentNotificationService() {
    remote = RemoteStore(repo)
      ..onError = _onRemoteError
      ..onDataChanged = _onRemoteDataChanged;
  }

  final Repository repo;
  final LocationService locationService;

  /// Conexión con Supabase (Auth + PostgreSQL + Storage).
  late final RemoteStore remote;

  /// Notificaciones nativas del sistema (barra de Android).
  final NotificationService notifications;

  Role? role;
  String? currentUserId;
  String currentClientId = '';
  String currentDriverId = '';
  bool _digestSeen = false; // avisos calculados (próximas citas) ya vistos

  // ---------- Arranque (pantalla de carga con porcentaje) ----------

  /// Avance 0..1 de la pantalla de carga inicial.
  final ValueNotifier<double> bootProgress = ValueNotifier<double>(0);

  /// true cuando terminó de iniciar Supabase y validar la sesión guardada.
  bool booted = false;

  /// Error fatal de arranque (p. ej. falta configurar Supabase).
  String? bootError;

  /// Mensaje pendiente para mostrar en la pantalla de acceso o en un aviso.
  String? pendingMessage;

  /// Se activa al abrir el enlace de recuperación de contraseña.
  bool _opening = false;
  bool _closing = false;
  StreamSubscription<supa.AuthState>? _authSub;
  Timer? _refreshTimer;

  void _onRemoteError(String message) {
    pendingMessage = message;
    notifyListeners();
  }

  void _onRemoteDataChanged() => notifyListeners();

  /// Quien muestra el mensaje lo consume (una sola vez).
  String? takeMessage() {
    final String? m = pendingMessage;
    pendingMessage = null;
    return m;
  }

  /// Inicia Supabase y valida la sesión guardada. Se llama una vez desde main.
  Future<void> bootstrap() async {
    booted = false;
    bootError = null;
    bootProgress.value = 0.05;
    try {
      if (!isSupabaseConfigured) {
        bootError = 'Falta configurar Supabase (URL y llave pública en lib/data/supabase_config.dart).';
      } else {
        await RemoteStore.init();
        bootProgress.value = 0.4;
        _authSub ??= remote.authChanges.listen(_onAuthEvent);
        if (remote.session != null) {
          bootProgress.value = 0.6;
          _opening = true;
          try {
            final String? err = await _openSession();
            if (err != null) pendingMessage = err;
          } finally {
            _opening = false;
          }
        }
      }
    } catch (e) {
      bootError = remote.friendlyError(e);
    }
    bootProgress.value = 1;
    booted = true;
    notifyListeners();
  }

  /// Eventos de Supabase Auth: Google (vuelve por el enlace io.vetinnis://) y
  /// sesiones revocadas.
  Future<void> _onAuthEvent(supa.AuthState st) async {
    if (!booted) return;
    if (st.event == supa.AuthChangeEvent.signedIn && currentUserId == null && !_opening) {
      _opening = true;
      try {
        final String? err = await _openSession();
        if (err != null) pendingMessage = err;
      } finally {
        _opening = false;
      }
      notifyListeners();
    } else if (st.event == supa.AuthChangeEvent.signedOut && currentUserId != null && !_closing) {
      _clearLocal();
      notifyListeners();
    }
  }

  /// Cada cambio de datos agenda el guardado en Supabase (ver RemoteStore).
  @override
  void notifyListeners() {
    super.notifyListeners();
    if (role != null) remote.markDirty();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _authSub?.cancel();
    bootProgress.dispose();
    super.dispose();
  }

  DateTime get today => dateOnly(DateTime.now());
  DateTime get firstOpenDate => nextOpenDay(today);
  DateTime get reminderDay => nextOpenDay(addDays(today, 1));

  // ======================= AUTENTICACIÓN (Supabase Auth) =======================
  //
  // No hay selector de rol: el servidor (tabla `perfiles`) dice qué rol tiene la
  // cuenta y la app abre el panel que le corresponde (ver _Root en main.dart).
  // Las contraseñas las guarda Supabase Auth (bcrypt); la app nunca las almacena.

  /// La cuenta con la sesión iniciada (cualquier rol).
  AppUser? get currentUser => currentUserId == null ? null : repo.userById(currentUserId!);

  AppUser? userById(String id) => repo.userById(id);

  /// Correo y contraseña. Devuelve un mensaje de error o null si fue correcto.
  Future<String?> login(String email, String pass) async {
    if (email.trim().isEmpty || pass.isEmpty) return 'Completa tu correo y contraseña';
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    _opening = true;
    try {
      final String? err = await remote.signIn(email, pass);
      if (err != null) return err;
      return await _openSession();
    } finally {
      _opening = false;
    }
  }

  /// Registro de clientes. No hay opciones de rol: TODA cuenta nueva es Cliente
  /// (lo asigna el servidor con el trigger handle_new_user).
  Future<String?> register(String name, String email, String phone, String pass, String pass2) async {
    if (name.trim().isEmpty || email.trim().isEmpty || phone.trim().isEmpty || pass.isEmpty || pass2.isEmpty) {
      return 'Completa todos los campos para crear tu cuenta';
    }
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    if (!Validators.isPhone(phone)) return 'Escribe tu teléfono a 10 dígitos';
    final String? passErr = Validators.passwordError(pass);
    if (passErr != null) return passErr;
    if (pass != pass2) return 'Las contraseñas no coinciden';
    _opening = true;
    try {
      final SignUpResult res = await remote.signUp(name: name, email: email, phone: phone, password: pass);
      if (res.error != null) return res.error;
      if (res.needsEmailConfirmation) {
        return 'Cuenta creada. Revisa tu correo y confirma tu cuenta para poder entrar.';
      }
      return await _openSession();
    } finally {
      _opening = false;
    }
  }

  /// "Continuar con Google". Abre el navegador; al volver, [_onAuthEvent] abre la
  /// sesión. El rol lo decide el servidor (cliente para cuentas nuevas).
  Future<String?> signInWithGoogle() => remote.signInWithGoogle();

  /// Carga el perfil y los datos del rol. Si algo falla cierra la sesión.
  Future<String?> _openSession() async {
    final String? uid = remote.currentUid;
    if (uid == null) return 'No se pudo iniciar sesión. Inténtalo de nuevo.';
    try {
      final Map<String, dynamic>? prof = await remote.fetchMyProfile();
      if (prof == null) {
        await _abort();
        return 'Tu cuenta aún no está lista. Intenta de nuevo en un momento o comunícate con la clínica.';
      }
      if (prof['activo'] == false) {
        await _abort();
        return 'Tu cuenta está desactivada. Comunícate con la administración de la clínica.';
      }
      final Role r = Role.values.firstWhere((Role x) => x.name == prof['rol'], orElse: () => Role.cliente);
      final String? err = await remote.loadAll(r, uid);
      if (err != null) {
        await _abort();
        return err;
      }
      final AppUser? u = repo.userById(uid);
      if (u == null) {
        await _abort();
        return 'No se encontró tu perfil. Comunícate con la clínica.';
      }
      _startSession(u);
      unawaited(_ensureFolios());
      _startAutoRefresh();
      return null;
    } catch (e) {
      await _abort();
      return remote.friendlyError(e);
    }
  }

  Future<void> _abort() async {
    _closing = true;
    try {
      await remote.signOut();
    } finally {
      _closing = false;
    }
    _clearLocal();
  }

  void _clearLocal() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    role = null;
    currentUserId = null;
    currentClientId = '';
    currentDriverId = '';
    repo.clear();
  }

  void _startSession(AppUser u) {
    currentUserId = u.id;
    role = u.role; // enrutamiento por rol
    if (u is Client) currentClientId = u.id;
    if (u is Driver) currentDriverId = u.id;
    _digestSeen = false;
    notifyListeners();
    _pushPendingNative();
  }

  /// Mantiene folios reservados para poder agendar (cliente y personal).
  Future<void> _ensureFolios() async {
    if (role == null || role == Role.chofer) return;
    if (repo.folioStock < 5) await remote.reserveFolios();
  }

  /// Vuelve a leer del servidor cada 45 s para ver los cambios de otras personas.
  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 45), (_) => refreshNow());
  }

  /// Recarga ahora (al volver a abrir la app o con "jalar para actualizar").
  Future<void> refreshNow() async {
    if (role == null) return;
    await remote.refreshIfIdle();
    unawaited(_ensureFolios());
  }

  Future<void> logout() async {
    _closing = true;
    try {
      _refreshTimer?.cancel();
      await remote.flush();
      await remote.signOut();
    } finally {
      _closing = false;
    }
    _clearLocal();
    notifyListeners();
  }

  // ---------- Olvidé mi contraseña (correo con código de 6 dígitos) ----------

  /// Paso 1: Supabase envía el correo con la plantilla de INNIS. Responde igual
  /// exista o no la cuenta (no revela qué correos están registrados).
  Future<String?> requestPasswordReset(String email) async {
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    final String? err = await remote.sendPasswordReset(email);
    // Un fallo de red sí se avisa; "no existe la cuenta" nunca se distingue.
    return err;
  }

  /// Paso 2: valida el código del correo y guarda la contraseña nueva.
  Future<String?> resetPasswordWithOtp({
    required String email,
    required String code,
    required String next,
    required String confirm,
  }) async {
    if (code.trim().length !< 8) return 'Escribe el código de 8 dígitos que llegó a tu correo';
    final String? passErr = Validators.passwordError(next);
    if (passErr != null) return passErr;
    if (next != confirm) return 'Las contraseñas no coinciden';
    return remote.resetPasswordWithCode(email: email, code: code, newPassword: next);
  }

  // ======================= BÚSQUEDAS =======================

  Client get currentClient => repo.clients.firstWhere((Client c) => c.id == currentClientId);
  Driver get currentDriver => repo.drivers.firstWhere((Driver d) => d.id == currentDriverId);

  /// Nombre de pila de quien tiene la sesión (para mensajes hacia Recepción).
  String get currentFirstName => currentUser?.firstName ?? 'Recepción';

  Client? clientById(String id) => repo.clientById(id);

  Pet? petById(String id) {
    for (final Pet p in repo.pets) {
      if (p.id == id) return p;
    }
    return null;
  }

  Doctor? doctorById(String? id) {
    if (id == null) return null;
    for (final Doctor d in repo.doctors) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Disponibilidad del médico en este momento: en cirugía (registrada o marcada
  /// a mano), descanso, fuera de turno o disponible.
  DoctorStatus doctorStatus(Doctor d, [DateTime? at]) {
    final DateTime now = at ?? DateTime.now();
    for (final Surgery sg in repo.surgeries) {
      if (sg.doctorId == d.id && !now.isBefore(sg.start) && now.isBefore(sg.end)) {
        return DoctorStatus.enCirugia;
      }
    }
    if (d.status == DoctorStatus.enCirugia) return DoctorStatus.enCirugia;
    final Shift? shift = d.shiftOn(now);
    if (shift == null) return DoctorStatus.descanso;
    final int m = minutesOfDay(now);
    if (!shift.inShift(m, m + 1)) return DoctorStatus.fueraDeTurno;
    if (shift.touchesBreak(m, m + 1)) return DoctorStatus.descanso; // hora de comida
    return DoctorStatus.disponible;
  }

  /// "Comida 2:00 pm – 3:00 pm" cuando el médico está en su hora de comida.
  String doctorStatusLabel(Doctor d, [DateTime? at]) {
    final DateTime now = at ?? DateTime.now();
    final DoctorStatus st = doctorStatus(d, now);
    final Shift? shift = d.shiftOn(now);
    if (st == DoctorStatus.descanso && shift != null) return 'Hora de comida';
    if (st == DoctorStatus.descanso) return d.hasGuardOn(now) ? 'Guardia de noche' : 'Descansa hoy';
    return st.label;
  }

  // ======================= MÉDICOS: HORARIOS Y GUARDIAS =======================

  /// Médicos con turno ese día (para el selector de Recepción).
  List<Doctor> doctorsWorkingOn(DateTime day) =>
    repo.doctors.where((Doctor d) => d.active && d.worksOn(day)).toList();

  Doctor? guardDoctorOn(DateTime day) {
    for (final Doctor d in repo.doctors) {
      if (d.active && d.hasGuardOn(day)) return d;
    }
    return null;
  }

  /// Guardia vigente AHORA: la de hoy si ya empezó, o la de ayer si aún no son
  /// las 8:00 am.
  Doctor? get guardDoctorNow {
    final DateTime now = DateTime.now();
    final int m = minutesOfDay(now);
    if (m < kGuardEndMinutes) return guardDoctorOn(addDays(now, -1));
    final Doctor? d = guardDoctorOn(now);
    if (d != null && m >= d.guards[now.weekday]!) return d;
    return null;
  }

  /// Motivo por el que [d] NO puede atender de [start] a [start]+[minutes]
  /// (descanso, fuera de turno, comida, cirugía u otra cita = EMPALME). null = libre.
  String? doctorProblemAt(Doctor d, DateTime start, int minutes, {int? ignoreApptId}) {
    final SlotState st = scheduleState(d, dateOnly(start), minutesOfDay(start), minutes);
    if (st == SlotState.rest) return '${d.name} descansa ese día.';
    if (st == SlotState.outOfHours) return '${d.name} atiende de ${d.hoursOn(start)}.';
    if (st == SlotState.lunch) return '${d.name} está en su hora de comida (${d.shiftOn(start)!.breakLabel}).';
    if (st == SlotState.surgery) return '${d.name} está en cirugía a esa hora.';
    if (st == SlotState.blocked) return '${d.name} tiene ese horario apartado por Recepción.';
    final DateTime end = start.add(Duration(minutes: minutes));
    if (d.status == DoctorStatus.enCirugia && sameDay(start, today) && end.isAfter(DateTime.now())) {
      return '${d.name} está marcado "En cirugía".';
    }
    for (final Appointment o in repo.appointments) {
      if (o.id == ignoreApptId || !o.isActive) continue;
      for (final AppointmentDetail od in o.details) {
        if (od.doctorId == d.id && overlaps(start, end, o.detailStart(od), o.detailEnd(od))) {
          return '${d.name} ya tiene otra cita (${folioText(o.id)}) a esa hora.';
        }
      }
    }
    return null;
  }

  /// Horarios (cada 30 min) en que [d] puede recibir una visita completa de
  /// [totalMinutes] ese día sin empalmes. Respeta turno, comida, cirugías y
  /// las demás citas del médico.
  List<int> doctorFreeSlots(Doctor d, DateTime day, int totalMinutes, {int? ignoreApptId}) {
    final int need = totalMinutes <= 0 ? 30 : totalMinutes;
    final List<int> out = <int>[];
    final Shift? shift = d.shiftOn(day);
    if (shift == null) return out;
    final DateTime now = DateTime.now();
    for (int m = shift.start; m + need <= shift.end; m += 30) {
      final DateTime start = atMinutes(day, m);
      if (!start.isAfter(now)) continue;
      if (doctorProblemAt(d, start, need, ignoreApptId: ignoreApptId) == null) out.add(m);
    }
    return out;
  }

  /// Citas activas del médico ese día (para mostrar su agenda al presentarlo).
  List<Appointment> doctorAppointmentsOn(Doctor d, DateTime day) {
    final List<Appointment> list = repo.appointments
        .where((Appointment a) =>
            a.isActive && sameDay(a.scheduledAt, day) && a.details.any((AppointmentDetail x) => x.doctorId == d.id))
        .toList();
    list.sort((Appointment a, Appointment b) => a.scheduledAt.compareTo(b.scheduledAt));
    return list;
  }

  /// Recepción/Admin marcan al médico "En cirugía" o "Disponible".
  String? setDoctorStatus(String id, DoctorStatus status) {
    final Doctor? d = doctorById(id);
    if (d == null) return 'Médico no encontrado';
    if (status != DoctorStatus.disponible && status != DoctorStatus.enCirugia) {
      return 'Solo puedes marcar Disponible o En cirugía';
    }
    d.status = status;
    notifyListeners();
    return null;
  }

  Service? serviceById(String id) {
    for (final Service s in repo.services) {
      if (s.id == id) return s;
    }
    return null;
  }

  Driver? driverById(String? id) {
    if (id == null) return null;
    for (final Driver d in repo.drivers) {
      if (d.id == id) return d;
    }
    return null;
  }

  Appointment? appointmentById(int id) {
    for (final Appointment a in repo.appointments) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Solicitud del chofer ligada a una cita a domicilio (null si es en clínica).
  HomeRequest? homeRequestOf(Appointment a) => homeRequestById(a.homeRequestId);

  HomeRequest? homeRequestById(String? id) {
    if (id == null) return null;
    for (final HomeRequest r in repo.homeRequests) {
      if (r.id == id) return r;
    }
    return null;
  }

  String petName(String id) => petById(id)?.name ?? 'Mascota';
  String doctorName(String? id) => doctorById(id)?.name ?? 'Sin asignar';
  String serviceLabel(String id) => serviceById(id)?.label ?? 'Servicio eliminado';
  String driverName(String? id) => driverById(id)?.name ?? 'Sin asignar';
  String vehicleOf(String? id) => driverById(id)?.vehicleLabel ?? '—';
  String clientName(String id) => clientById(id)?.name ?? 'Cliente';

  /// Dueño de una mascota.
  Client? ownerOf(Pet pet) => clientById(pet.ownerId);

  /// "Rocco y Mimi" / "Rocco, Mimi y Toby".
  String petsLabel(Appointment a) => _namesLabel(a.petIds.map(petName).toList());

  /// "Rocco y Mimi" a partir de ids de mascota.
  String petsLabelFor(List<String> petIds) => _namesLabel(petIds.map(petName).toList());

  String _namesLabel(List<String> names) {
    if (names.length <= 1) return names.isEmpty ? 'Mascota' : names.first;
    return '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
  }

  /// "Vacunación, Desparasitación".
  String servicesLabel(Appointment a) {
    final List<String> out = <String>[];
    for (final AppointmentDetail d in a.sortedDetails) {
      final String label = serviceLabel(d.serviceId);
      if (!out.contains(label)) out.add(label);
    }
    return out.join(', ');
  }

  List<Doctor> get doctors => repo.doctors;
  List<Service> get services => repo.services;
  List<Driver> get drivers => repo.drivers;
  ClinicInfo get clinic => repo.clinic;

  // ======================= PRIVACIDAD DE CONTACTOS =======================
  //
  // Cliente y Chofer NUNCA se contactan. Solo Recepción recibe los teléfonos de
  // ambos; para cualquier otro rol estos métodos devuelven null. Cliente y
  // Chofer solo usan [receptionPhone] ("Llamar a Recepción").

  bool get isReception => role == Role.recepcion;

  // ======================= JERARQUÍA DE ADMINISTRACIÓN =======================
  //
  //   admin -> control total: gestiona admin, recepcion y chofer, servicios,
  //            descuentos y datos de la clínica.
  //   REGLA: un admin NUNCA puede desactivar ni eliminar su propia cuenta
  //   (evita que se bloquee a sí mismo por error).

  bool get isAdminLevel => role?.isAdminLevel ?? false;

  /// ¿Esta cuenta es la de la sesión activa?
  bool isSelf(AppUser target) => target.id == currentUserId;

  /// ¿La sesión puede editar / desactivar / eliminar esta cuenta de empleado?
  /// (La propia se edita desde Perfil, nunca se desactiva ni se elimina.)
  bool canManageAccount(AppUser target) {
    if (!isAdminLevel || isSelf(target)) return false;
    return target.role != Role.cliente;
  }

  /// Roles que la sesión puede asignar al crear un empleado.
  List<Role> get creatableRoles {
    if (role == Role.admin) return const <Role>[Role.recepcion, Role.chofer, Role.admin];
    return const <Role>[];
  }

  String? clientPhoneForReception(String clientId) =>
      isReception ? clientById(clientId)?.phone : null;

  String? driverPhoneForReception(String? driverId) =>
      isReception ? driverById(driverId)?.phone : null;

  /// Teléfono de la clínica / Recepción (lo único que ven Cliente y Chofer).
  String get receptionPhone => clinic.phone;

  /// Lo único que el chofer puede leer de sus servicios a domicilio.
  List<DriverRouteView> get driverRouteViews {
    final List<DriverRouteView> out = <DriverRouteView>[];
    for (final HomeRequest r in repo.homeRequests) {
      if (r.driverId != currentDriverId || r.status == HomeStatus.cancelado) continue;
      final Pet? first = petById(r.petIds.first);
      out.add(DriverRouteView(
        requestId: r.id,
        folio: folioText(r.appointmentId),
        status: r.status,
        petName: _namesLabel(r.petIds.map(petName).toList()),
        petSpecies: first?.species ?? 'Perro',
        clientFirstName: clientById(r.clientId)?.firstName ?? '',
        address: r.addr,
        date: r.date,
        timeMinutes: r.timeMinutes,
        reason: r.reason,
        qty: r.qty,
        returnHome: r.returnHome,
        companionLabel: r.companionLabel,
        carrier: r.carrier,
        notes: r.notes,
        trip: r.trip,
        googleMapsUrl: r.googleMapsUrl,
        routeFromClinicUrl: r.routeFromClinicUrl,
        wazeUrl: r.wazeUrl,
        hasCoordinates: r.hasCoordinates,
        windowLabel: driverWindowLabel(r),
      ));
    }
    out.sort((DriverRouteView a, DriverRouteView b) {
      final DateTime x = atMinutes(a.date, a.timeMinutes);
      final DateTime y = atMinutes(b.date, b.timeMinutes);
      return x.compareTo(y);
    });
    return out;
  }

  /// Historial del chofer en sesión (pestaña Rutas): rutas asignadas que siguen
  /// abiertas y rutas completadas (más recientes primero).
  List<DriverRouteView> get driverAssignedRoutes =>
      driverRouteViews.where((DriverRouteView r) => r.status.isOpen).toList();

  List<DriverRouteView> get driverCompletedRoutes => driverRouteViews
      .where((DriverRouteView r) => r.status == HomeStatus.concluido)
      .toList()
      .reversed
      .toList();

  DriverRouteView? driverRouteView(String requestId) {
    for (final DriverRouteView v in driverRouteViews) {
      if (v.requestId == requestId) return v;
    }
    return null;
  }

  // ======================= PERFIL UNIVERSAL (todos los roles) =======================

  String? updateProfile({required String name, required String email, required String phone}) {
    final AppUser? u = currentUser;
    if (u == null) return 'Inicia sesión de nuevo';
    if (name.trim().isEmpty) return 'Escribe tu nombre';
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    final bool needsPhone = u.role == Role.cliente || u.role == Role.chofer;
    if (needsPhone && !Validators.isPhone(phone)) return 'Escribe tu teléfono a 10 dígitos';
    if (!needsPhone && phone.trim().isNotEmpty && !Validators.isPhone(phone)) {
      return 'El teléfono debe tener 10 dígitos';
    }
    // El correo es el de acceso (Supabase Auth): no se cambia desde aquí.
    if (email.trim().toLowerCase() != u.email.toLowerCase()) {
      return 'El correo de acceso no se puede cambiar desde la app';
    }
    u.name = name.trim();
    u.phone = phone.trim();
    notifyListeners();
    return null;
  }

  void setPhoto(Uint8List? bytes) {
    final AppUser? u = currentUser;
    if (u == null) return;
    u.photoBytes = bytes;
    notifyListeners();
  }

  /// Switch único "Recibir recordatorios" (solo Cliente).
  void setReceiveReminders(bool on) {
    if (role != Role.cliente) return;
    currentClient.receiveReminders = on;
    notifyListeners();
  }

  Future<String?> changePassword({required String current, required String next, required String confirm}) async {
    final AppUser? u = currentUser;
    if (u == null) return 'Inicia sesión de nuevo';
    if (current.isEmpty) return 'Escribe tu contraseña actual';
    final String? passErr = Validators.passwordError(next);
    if (passErr != null) return passErr;
    if (next != confirm) return 'Las contraseñas nuevas no coinciden';
    if (next == current) return 'La nueva contraseña debe ser distinta a la actual';
    final String? err = await remote.changePassword(current: current, next: next);
    if (err != null) return err;
    u.mustChangePassword = false;
    notifyListeners();
    return null;
  }

  /// Primer inicio de sesión de un empleado: cambia la contraseña provisional
  /// (no pide la actual porque acaba de entrar con ella).
  Future<String?> setFirstPassword({required String next, required String confirm}) async {
    final AppUser? u = currentUser;
    if (u == null) return 'Inicia sesión de nuevo';
    final String? passErr = Validators.passwordError(next);
    if (passErr != null) return passErr;
    if (next != confirm) return 'Las contraseñas no coinciden';
    final String? err = await remote.setNewPassword(next);
    if (err != null) return err;
    u.mustChangePassword = false;
    notifyListeners();
    await remote.flush();
    return null;
  }

  // ======================= MASCOTAS =======================

  List<Pet> get clientPets => repo.pets.where((Pet p) => p.ownerId == currentClientId).toList();

  List<Pet> petsOfClient(String clientId) =>
      repo.pets.where((Pet p) => p.ownerId == clientId).toList();

  /// Valida y registra una mascota del cliente en sesión; devuelve un error o null.
  String? addPet({
    required String name,
    required String species,
    required String breed,
    required String color,
    required DateTime? birthDate,
    Uint8List? photo,
  }) {
    final String? err = Pet.validate(
      name: name,
      species: species,
      breed: breed,
      color: color,
      birthDate: birthDate,
    );
    if (err != null) return err;
    final Pet pet = _createPet(
      ownerId: currentClientId,
      name: name,
      species: species,
      breed: breed,
      color: color,
      birthDate: birthDate!,
    );
    pet.photoBytes = photo;
    notifyListeners();
    return null;
  }

  /// Cambia o quita la foto de una mascota. El cliente solo puede cambiar las
  /// suyas; Recepción y Admin, cualquiera.
  String? setPetPhoto(String petId, Uint8List? bytes) {
    final Pet? p = petById(petId);
    if (p == null) return 'No se encontró la mascota';
    if (role == Role.cliente && p.ownerId != currentClientId) return 'Esta mascota no es tuya';
    if (role == Role.chofer) return 'No tienes permiso para cambiar esta foto';
    p.photoBytes = bytes;
    notifyListeners();
    return null;
  }

  Pet _createPet({
    required String ownerId,
    required String name,
    required String species,
    required String breed,
    required String color,
    required DateTime birthDate,
  }) {
    final Pet pet = Pet(
      id: repo.newId('pet'),
      name: name.trim(),
      species: species,
      category: categoryForSpecies(species),
      breed: breed.trim(),
      color: color.trim(),
      birthDate: dateOnly(birthDate),
      ownerId: ownerId,
    );
    repo.pets.add(pet);
    return pet;
  }

  /// Citas en las que participa una mascota (más recientes primero).
  List<Appointment> appointmentsOfPet(String petId) {
    final List<Appointment> list =
        repo.appointments.where((Appointment a) => a.petIds.contains(petId)).toList();
    list.sort((Appointment a, Appointment b) => b.scheduledAt.compareTo(a.scheduledAt));
    return list;
  }

  // ======================= DISPONIBILIDAD (lo que ve el cliente) =======================
  //
  // El cliente solo elige fecha y hora. Un horario está libre si, durante toda
  // la visita, hay más médicos de guardia y consultorios que citas simultáneas.
  // Cancelar o reprogramar una cita la saca de las "activas" y libera el espacio.

  /// Revisa solo la jornada del médico (descanso, horario por hora, cirugías).
  SlotState scheduleState(Doctor d, DateTime date, int minutes, int durationMin) {
    final Shift? shift = d.shiftOn(date);
    if (shift == null) return SlotState.rest;
    if (!shift.inShift(minutes, minutes + durationMin)) return SlotState.outOfHours;
    if (shift.touchesBreak(minutes, minutes + durationMin)) return SlotState.lunch;
    final DateTime start = atMinutes(date, minutes);
    final DateTime end = start.add(Duration(minutes: durationMin));
    for (final Surgery s in repo.surgeries) {
      if (s.doctorId == d.id && overlaps(start, end, s.start, s.end)) return SlotState.surgery;
    }
    for (final TimeBlock b in repo.blocks) {
      if (b.doctorId == d.id && overlaps(start, end, b.start, b.end)) return SlotState.blocked;
    }
    return SlotState.ok;
  }

  /// Citas activas que están atendiendo a alguien en ese instante (más los
  /// horarios apartados por Recepción sin médico: cada uno ocupa un lugar).
  int _busyAt(DateTime t, int? ignoreApptId) {
    int n = 0;
    for (final TimeBlock b in repo.blocks) {
      if (b.doctorId == null && !t.isBefore(b.start) && t.isBefore(b.end)) n++;
    }
    for (final Appointment o in repo.appointments) {
      if (o.id == ignoreApptId || !o.isActive) continue;
      for (final AppointmentDetail d in o.details) {
        if (!t.isBefore(o.detailStart(d)) && t.isBefore(o.detailEnd(d))) {
          n++;
          break;
        }
      }
    }
    return n;
  }

  /// ¿Cabe una visita de [totalMinutes] que empieza a las [minutes] de [date]?
  SlotState slotAvailability({
    required DateTime date,
    required int minutes,
    required int totalMinutes,
    int? ignoreApptId,
  }) {
    final DateTime start = atMinutes(date, minutes);
    if (!start.isAfter(DateTime.now())) return SlotState.past;
    const int step = 5;
    final List<Doctor> activeDoctors = repo.doctors.where((Doctor d) => d.active).toList();
    for (int off = 0; off < totalMinutes; off += step) {
      final int m = minutes + off;
      int onDuty = 0;
      int resting = 0;
      int surgery = 0;
      for (final Doctor d in activeDoctors) {
        final SlotState st = scheduleState(d, date, m, step);
        if (st == SlotState.ok) onDuty++;
        if (st == SlotState.rest) resting++;
        if (st == SlotState.surgery || st == SlotState.lunch || st == SlotState.blocked) surgery++;
      }
      if (onDuty == 0) {
        if (resting == activeDoctors.length) return SlotState.rest;
        if (surgery > 0 && resting + surgery == activeDoctors.length) return SlotState.surgery;
        return SlotState.outOfHours;
      }
      final int capacity = min(onDuty, kRooms.length);
      if (_busyAt(atMinutes(date, m), ignoreApptId) >= capacity) return SlotState.busy;
    }
    return SlotState.ok;
  }

  /// Primer horario libre a partir de [from].
  SlotSuggestion? nextAvailable({required int totalMinutes, DateTime? from, int? ignoreApptId}) {
    DateTime day = dateOnly(from ?? firstOpenDate);
    for (int i = 0; i < 21; i++) {
      if (!isClinicClosed(day) && !day.isBefore(today)) {
        for (final int m in clinicSlotMinutes()) {
          if (slotAvailability(date: day, minutes: m, totalMinutes: totalMinutes, ignoreApptId: ignoreApptId) ==
              SlotState.ok) {
            return SlotSuggestion(day, m);
          }
        }
      }
      day = addDays(day, 1);
    }
    return null;
  }

  // ======================= CITAS (MAESTRO - DETALLE) =======================

  List<Appointment> clientAppointments({required bool upcoming}) {
    autoConcludePast();
    final DateTime now = DateTime.now();
    final List<Appointment> list = repo.appointments
        .where((Appointment a) => a.clientId == currentClientId)
        .where((Appointment a) => upcoming == (a.isActive && a.end.isAfter(now)))
        .toList();
    list.sort((Appointment a, Appointment b) =>
        upcoming ? a.scheduledAt.compareTo(b.scheduledAt) : b.scheduledAt.compareTo(a.scheduledAt));
    return list;
  }

  Appointment? get nextClientAppointment {
    final List<Appointment> l = clientAppointments(upcoming: true);
    return l.isEmpty ? null : l.first;
  }

  /// Totales de una selección (antes de agendar): costo y minutos.
  int itemsPrice(List<BookingItem> items) {
    int total = 0;
    for (final BookingItem it in items) {
      for (final String sid in it.serviceIds) {
        total += serviceById(sid)?.finalPrice() ?? 0;
      }
    }
    return total;
  }

  int itemsMinutes(List<BookingItem> items) {
    int total = 0;
    for (final BookingItem it in items) {
      for (final String sid in it.serviceIds) {
        total += serviceById(sid)?.effectiveMinutes ?? 0;
      }
    }
    return total;
  }

  String? _validateItems(String clientId, List<BookingItem> items) {
    if (!repo.hasFolio) {
      unawaited(_ensureFolios());
      return 'Conectando con el servidor. Inténtalo de nuevo en unos segundos.';
    }
    if (items.isEmpty) return 'Elige al menos una mascota y un servicio';
    final Set<String> seen = <String>{};
    for (final BookingItem it in items) {
      final Pet? p = petById(it.petId);
      if (p == null) return 'Elige una mascota en cada bloque';
      if (p.ownerId != clientId) return '${p.name} no pertenece a este cliente';
      if (!seen.add(it.petId)) return '${p.name} está repetida en la cita';
      if (it.serviceIds.isEmpty) return 'Elige al menos un servicio para ${p.name}';
      for (final String sid in it.serviceIds) {
        if (serviceById(sid) == null) return 'Un servicio ya no existe. Vuelve a elegir.';
      }
    }
    return null;
  }

  /// Crea UNA cita (un solo folio) con un detalle por cada mascota + servicio.
  Appointment _buildAppointment(
    String clientId,
    List<BookingItem> items,
    DateTime start, {
    bool isNew = false,
    String? homeRequestId,
  }) {
    final int id = repo.nextApptId();
    final List<AppointmentDetail> details = <AppointmentDetail>[];
    int order = 0;
    for (final BookingItem it in items) {
      for (final String sid in it.serviceIds) {
        details.add(AppointmentDetail.fromService(
          id: repo.newId('d'),
          petId: it.petId,
          service: serviceById(sid)!,
          order: order,
        ));
        order++;
      }
    }
    return Appointment(
      id: id,
      clientId: clientId,
      scheduledAt: start,
      details: details,
      isNewPatient: isNew,
      homeRequestId: homeRequestId,
    );
  }

  /// Hora a la que el chofer debe pasar: llegada a la clínica menos el tiempo del
  /// viaje y 10 minutos de margen (redondeada a 5 minutos hacia abajo).
  DateTime _pickupTime(DateTime clinicStart, Trip trip) {
    final DateTime raw = clinicStart.subtract(Duration(minutes: trip.minutes + 10));
    final int rounded = raw.minute - (raw.minute % 5);
    return DateTime(raw.year, raw.month, raw.day, raw.hour, rounded);
  }

  /// CLIENTE agenda una cita. Queda Pendiente y SIN médico ni consultorio:
  /// Recepción los asigna después. Si trae [home], también se crea la solicitud
  /// del chofer ligada al mismo folio.
  BookingResult bookAppointment({
    required List<BookingItem> items,
    required DateTime date,
    required int minutes,
    HomePickup? home,
    String? preferredDoctorId,
  }) {
    final String? err = _validateItems(currentClientId, items);
    if (err != null) return BookingResult(error: err);
    final DateTime start = atMinutes(date, minutes);
    final Doctor? preferred = doctorById(preferredDoctorId);
    if (preferredDoctorId != null && (preferred == null || !preferred.active)) {
      return BookingResult(error: 'Ese médico ya no está disponible. Elige otro.');
    }
    if (preferred != null) {
      // Con médico elegido se revisa SU agenda (turno, comida, citas y bloqueos).
      if (!start.isAfter(DateTime.now())) return BookingResult(error: 'Ese horario ya pasó. Elige otro.');
      final String? problem = doctorProblemAt(preferred, start, itemsMinutes(items));
      if (problem != null) return BookingResult(error: '$problem Elige otro horario.');
    } else {
      final SlotState st = slotAvailability(date: date, minutes: minutes, totalMinutes: itemsMinutes(items));
      if (st != SlotState.ok) {
        return BookingResult(error: 'Ese horario no alcanza para toda la visita. Elige otro o quita servicios.');
      }
    }
    HomeRequest? request;
    if (home != null) {
      if (home.address.trim().isEmpty) {
        return BookingResult(error: 'Escribe tu dirección o usa tu ubicación actual');
      }
      if (home.carrier == null) {
        return BookingResult(error: 'Elige el tamaño de la transportadora');
      }
      final Trip trip = tripFor(home.lat, home.lng);
      final DateTime pickup = _pickupTime(start, trip);
      if (!pickup.isAfter(DateTime.now())) {
        return BookingResult(
          error: 'Para pasar por tus mascotas el chofer necesita más tiempo. Elige una hora más tarde.',
        );
      }
      request = HomeRequest(
        id: repo.newId('h'),
        appointmentId: 0, // se completa abajo con el folio real
        clientId: currentClientId,
        petIds: items.map((BookingItem i) => i.petId).toList(),
        addr: home.address.trim(),
        date: dateOnly(pickup),
        timeMinutes: minutesOfDay(pickup),
        notes: home.notes.trim(),
        reason: '',
        returnHome: home.returnHome,
        companionName: home.companionName.trim(),
        carrier: home.carrier!,
        trip: trip,
        lat: home.lat,
        lng: home.lng,
      );
    }
    final Appointment a = _buildAppointment(
      currentClientId,
      items,
      start,
      homeRequestId: request?.id,
    );
    a.channel = BookingChannel.digital;
    if (preferred != null) {
      a.preferredDoctorId = preferred.id;
      for (final AppointmentDetail det in a.details) {
        det.doctorId = preferred.id; // ya se revisó que esté libre
      }
    }
    repo.appointments.add(a);
    if (request != null) {
      repo.homeRequests.add(HomeRequest(
        id: request.id,
        appointmentId: a.id,
        clientId: request.clientId,
        petIds: request.petIds,
        addr: request.addr,
        date: request.date,
        timeMinutes: request.timeMinutes,
        notes: request.notes,
        reason: servicesLabel(a),
        returnHome: request.returnHome,
        companionName: request.companionName,
        carrier: request.carrier,
        trip: request.trip,
        lat: request.lat,
        lng: request.lng,
      ));
    }
    notifyListeners();
    return BookingResult(appointment: a);
  }

  // ---------- Reglas de cancelación / reprogramación ----------

  /// Motivo por el que el CLIENTE ya no puede cancelar ni reprogramar (null =
  /// sí puede). Una vez que el chofer va "En camino" o la mascota está en la
  /// "Sala de espera", solo Recepción puede mover la cita.
  String? clientLockReason(Appointment a) {
    if (!a.isActive) return 'Esta cita ya no se puede modificar';
    final HomeRequest? h = homeRequestOf(a);
    if (h != null && h.status.isOnTheRoad) {
      return 'El chofer ya va en camino. Para cambios, llama a Recepción.';
    }
    if (a.checkedIn) {
      return 'Tu mascota ya está en sala de espera. Para cambios, habla con Recepción.';
    }
    return null;
  }

  /// ¿Mostrar el botón "Cancelar cita" al cliente?
  bool canClientCancel(Appointment a) => clientLockReason(a) == null;

  /// Cancelar: la cita pasa a un estado final y libera horario, médico y
  /// consultorio. El cliente no puede cancelar si el chofer ya va en camino o la
  /// mascota ya está en sala de espera (Recepción sí).
  String? cancelAppointment(int id) {
    final Appointment? a = appointmentById(id);
    if (a == null) return 'No se encontró la cita';
    if (!a.canCancel) return 'Esta cita ya no se puede cancelar';
    if (role == Role.cliente) {
      final String? lock = clientLockReason(a);
      if (lock != null) return lock;
    }
    a.cancel();
    a.checkedIn = false;
    final HomeRequest? h = homeRequestOf(a);
    if (h != null && h.status.isOpen) h.status = HomeStatus.cancelado;
    _notifyApptChange(a, 'fue cancelada');
    notifyListeners();
    return null;
  }

  /// Reprogramar: mueve la cita a otra fecha/hora (estado Reprogramada). Se
  /// libera el horario anterior y Recepción vuelve a asignar médico y consultorio.
  /// En citas a domicilio también se recalcula la hora en que pasa el chofer.
  String? rescheduleAppointment(int id, DateTime date, int minutes) {
    final Appointment? a = appointmentById(id);
    if (a == null) return 'No se encontró la cita a reprogramar';
    if (!a.canReschedule) return 'Esta cita ya no se puede reprogramar';
    if (role == Role.cliente) {
      final String? lock = clientLockReason(a);
      if (lock != null) return lock;
    }
    final HomeRequest? h = homeRequestOf(a);
    if (h != null && h.status.isOnTheRoad) return 'El chofer ya va en camino: no se puede reprogramar.';
    final SlotState st = slotAvailability(
      date: date,
      minutes: minutes,
      totalMinutes: a.totalMinutes,
      ignoreApptId: a.id,
    );
    if (st != SlotState.ok) return 'Ese horario ya no está disponible. Elige otro.';
    final DateTime start = atMinutes(date, minutes);
    DateTime? pickup;
    if (h != null) {
      pickup = _pickupTime(start, h.trip);
      if (!pickup.isAfter(DateTime.now())) {
        return 'Para pasar por tus mascotas el chofer necesita más tiempo. Elige una hora más tarde.';
      }
    }
    a.reschedule(start);
    if (h != null && pickup != null) {
      h.date = dateOnly(pickup);
      h.timeMinutes = minutesOfDay(pickup);
    }
    _notifyApptChange(a, 'se reprogramó');
    notifyListeners();
    return null;
  }

  void setApptReminder(int id, bool on) {
    final Appointment? a = appointmentById(id);
    if (a == null) return;
    a.reminderOn = on;
    notifyListeners();
  }

  // ---------- Notificaciones dentro de la app (campana del cliente) ----------

  /// Guarda el aviso en la campana del cliente y, si ese cliente es quien tiene
  /// la sesión en este teléfono, lo muestra también en la barra de Android.
  /// Si no, se mostrará en cuanto el cliente inicie sesión ([_pushPendingNative]).
  void _notifyClient(String clientId, String title, String body, {int? apptId}) {
    if (clientById(clientId) == null) return;
    final AppNotification n = AppNotification(
      id: repo.newId('n'),
      clientId: clientId,
      apptId: apptId,
      createdAt: DateTime.now(),
      title: title,
      body: body,
    );
    repo.notifications.add(n);
    if (role == Role.cliente && currentClientId == clientId) _pushNative(n);
  }

  void _pushNative(AppNotification n) {
    if (n.pushed) return;
    n.pushed = true;
    notifications.show(title: n.title, body: n.body.replaceAll('\n', ' '));
  }

  /// Avisos del cliente que aún no salieron en la barra del sistema.
  void _pushPendingNative() {
    if (role != Role.cliente) return;
    for (final AppNotification n in clientInbox()) {
      if (!n.read && !n.pushed) _pushNative(n);
    }
  }

  /// Aviso de cambio de estado de una cita (solo si no lo hizo el propio cliente).
  void _notifyApptChange(Appointment a, String what) {
    if (role == Role.cliente) return;
    final Client? c = clientById(a.clientId);
    if (c == null || !c.receiveReminders) return;
    _notifyClient(
      a.clientId,
      'Tu cita ${folioText(a.id)} $what',
      '${petsLabel(a)} · ${formatDateLong(a.scheduledAt)} a las ${timeLabel(a.scheduledAt)}.',
      apptId: a.id,
    );
  }

  /// Avisos guardados del cliente en sesión (más recientes primero).
  List<AppNotification> clientInbox() {
    final List<AppNotification> list =
        repo.notifications.where((AppNotification n) => n.clientId == currentClientId).toList();
    list.sort((AppNotification a, AppNotification b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Avisos que ve el cliente en la campana: los que envía Recepción y los
  /// calculados (próximas citas y estado del chofer). Sin datos internos.
  List<String> clientNotifications() {
    final List<String> out = <String>[];
    for (final AppNotification n in clientInbox()) {
      out.add('${n.title}\n${n.body}');
    }
    final DateTime limit = DateTime.now().add(const Duration(hours: 48));
    for (final Appointment a in clientAppointments(upcoming: true)) {
      if (a.scheduledAt.isBefore(limit)) {
        out.add('${folioText(a.id)} ${sameDay(a.scheduledAt, today) ? 'hoy' : 'próxima'}: ${formatDateShort(a.scheduledAt)} · ${timeLabel(a.scheduledAt)}\n'
            '${petsLabel(a)} · ${servicesLabel(a)}');
      }
    }
    for (final HomeRequest r in repo.homeRequests) {
      if (r.clientId == currentClientId && r.status.isOpen) {
        out.add('Recolección a domicilio (${folioText(r.appointmentId)}): ${r.status.label}\n'
            '${_namesLabel(r.petIds.map(petName).toList())} · ${formatDateShort(r.date)} · ${minutesLabel(r.timeMinutes)}');
      }
    }
    return out;
  }

  bool get clientNotifUnread {
    if (role != Role.cliente) return false;
    if (clientInbox().any((AppNotification n) => !n.read)) return true;
    return !_digestSeen;
  }

  void markNotificationsRead() {
    bool changed = !_digestSeen;
    _digestSeen = true;
    for (final AppNotification n in clientInbox()) {
      if (!n.read) {
        n.read = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  // ======================= RECEPCIÓN: AGENDA Y BÚSQUEDA =======================

  bool _matchesMode(Appointment a, ApptMode mode) {
    if (mode == ApptMode.enClinica) return !a.isHome;
    if (mode == ApptMode.aDomicilio) return a.isHome;
    if (mode == ApptMode.enSala) return a.checkedIn && a.isActive;
    return true;
  }

  List<Appointment> agendaFor(DateTime day, {String? room, ApptMode mode = ApptMode.todas}) {
    autoConcludePast();
    final List<Appointment> list = repo.appointments.where((Appointment a) {
      if (!sameDay(a.scheduledAt, day)) return false;
      if (!_matchesMode(a, mode)) return false;
      if (room != null && !a.details.any((AppointmentDetail d) => d.room == room)) return false;
      return true;
    }).toList();
    list.sort((Appointment a, Appointment b) => a.scheduledAt.compareTo(b.scheduledAt));
    return list;
  }

  /// "Folio 0012", "F-12", "0012" o "12" -> 12 (null si no parece un folio).
  int? _parseFolio(String q) {
    final RegExpMatch? m = RegExp(r'^(?:folio\s*|f-?\s*|#\s*)?(\d{1,9})$').firstMatch(q.trim());
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  /// Búsqueda universal: FOLIO de la cita, nombre del cliente, teléfono, correo o
  /// nombre de la mascota. Devuelve clientes y citas (de cualquier fecha).
  SearchResults search(String query, {ApptMode mode = ApptMode.todas}) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return SearchResults(clients: <Client>[], appointments: <Appointment>[]);
    final String qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');

    bool clientMatches(Client c) {
      if (c.name.toLowerCase().contains(q) || c.email.toLowerCase().contains(q)) return true;
      if (qDigits.length >= 3 && c.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(qDigits)) return true;
      return petsOfClient(c.id).any((Pet p) => p.name.toLowerCase().contains(q));
    }

    final List<Client> clients = repo.clients.where(clientMatches).toList();
    final Set<String> ids = clients.map((Client c) => c.id).toSet();
    final List<Appointment> appts =
        repo.appointments.where((Appointment a) => ids.contains(a.clientId)).toList();
    final DateTime t0 = today;
    appts.sort((Appointment a, Appointment b) {
      final bool aFuture = !a.scheduledAt.isBefore(t0);
      final bool bFuture = !b.scheduledAt.isBefore(t0);
      if (aFuture != bFuture) return aFuture ? -1 : 1;
      return aFuture ? a.scheduledAt.compareTo(b.scheduledAt) : b.scheduledAt.compareTo(a.scheduledAt);
    });

    // Búsqueda por folio: la cita exacta va primero.
    final int? folio = _parseFolio(q);
    final Appointment? byFolio = folio == null ? null : appointmentById(folio);
    if (byFolio != null) {
      appts.removeWhere((Appointment a) => a.id == byFolio.id);
      appts.insert(0, byFolio);
      final Client? owner = clientById(byFolio.clientId);
      if (owner != null && !clients.any((Client c) => c.id == owner.id)) clients.insert(0, owner);
    }
    return SearchResults(
      clients: clients,
      appointments: appts.where((Appointment a) => _matchesMode(a, mode)).toList(),
    );
  }

  // ======================= RECEPCIÓN: PACIENTES NUEVOS =======================

  /// Alta de paciente nuevo: cliente (nombre, correo y teléfono obligatorios) y
  /// su mascota (nombre, especie, raza, color y fecha de nacimiento obligatorios).
  PatientResult registerNewPatient({
    required String clientName,
    required String email,
    required String phone,
    required String petName,
    required String species,
    required String breed,
    required String color,
    required DateTime? birthDate,
  }) {
    if (clientName.trim().isEmpty) return PatientResult(error: 'Escribe el nombre del cliente');
    if (!Validators.isEmail(email)) {
      return PatientResult(error: 'Escribe un correo válido del cliente (obligatorio)');
    }
    if (!Validators.isPhone(phone)) {
      return PatientResult(error: 'Escribe el teléfono del cliente a 10 dígitos');
    }
    if (repo.userByEmail(email) != null) {
      return PatientResult(error: 'Ese correo ya existe. Búscalo en "Paciente existente".');
    }
    final String? petErr = Pet.validate(
      name: petName,
      species: species,
      breed: breed,
      color: color,
      birthDate: birthDate,
    );
    if (petErr != null) return PatientResult(error: petErr);
    final Client c = Client(
      id: repo.newId('cli'),
      name: clientName.trim(),
      email: email.trim(),
      phone: phone.trim(),
    );
    repo.clients.add(c);
    final Pet p = _createPet(
      ownerId: c.id,
      name: petName,
      species: species,
      breed: breed,
      color: color,
      birthDate: birthDate!,
    );
    notifyListeners();
    return PatientResult(client: c, pet: p);
  }

  /// RECEPCIÓN registra una cita (teléfono o mostrador). No bloquea por falta de
  /// espacio: intenta asignar médico y consultorio automáticamente; si no puede,
  /// queda Pendiente para resolverla a mano.
  ///
  /// Flujo de Recepción: 1) canal (presencial / digital), 2) paciente y
  /// servicios, 3) MÉDICO (con su presentación), 4) horario libre de ese médico.
  /// Con [doctorId] la cita se bloquea si hay EMPALME (otra cita, comida,
  /// cirugía o fuera de su turno): así nunca se encima.
  BookingResult createAppointmentByReception({
    required String clientId,
    required List<BookingItem> items,
    required DateTime date,
    required int minutes,
    bool isNewPatient = false,
    String? doctorId,
    BookingChannel channel = BookingChannel.presencial,
  }) {
    final String? err = _validateItems(clientId, items);
    if (err != null) return BookingResult(error: err);
    final int needed = itemsMinutes(items);
    final DateTime start = atMinutes(date, minutes);
    if (!start.isAfter(DateTime.now())) return BookingResult(error: 'Ese horario ya pasó. Elige otro.');
    Doctor? doctor;
    if (doctorId != null) {
      doctor = doctorById(doctorId);
      if (doctor == null) return BookingResult(error: 'Elige un médico');
      final String? problem = doctorProblemAt(doctor, start, needed);
      if (problem != null) return BookingResult(error: '$problem Elige otro horario.');
    } else if (minutes < kClinicOpenH * 60 || minutes + needed > kClinicCloseH * 60) {
      return BookingResult(error: 'La visita debe quedar entre 8:00 am y 9:00 pm');
    }
    final Appointment a = _buildAppointment(clientId, items, start, isNew: isNewPatient);
    a.channel = channel;
    if (doctor != null) {
      for (final AppointmentDetail det in a.details) {
        det.doctorId = doctor.id;
      }
    }
    repo.appointments.add(a);
    final String? assignErr = _autoAssign(a);
    bool assigned = assignErr == null && a.isFullyAssigned;
    final bool conflict = hasConflict(a);
    if (assigned && !conflict) a.status = ApptStatus.confirmada;
    notifyListeners();
    return BookingResult(appointment: a, assigned: assigned, conflict: conflict);
  }

  // ======================= RECEPCIÓN: ASIGNACIÓN POR DETALLE =======================

  String? _doctorProblem(Doctor d, Appointment a, AppointmentDetail det) =>
      doctorProblemAt(d, a.detailStart(det), det.minutes, ignoreApptId: a.id);

  /// Médicos que Recepción puede elegir para este servicio: SOLO los que están
  /// "Disponible" en ese horario (se ocultan Fuera de turno, En cirugía y
  /// Descanso) y sin otra cita encimada.
  ///
  /// [_doctorProblem] revisa TODA la duración del servicio: descanso, fuera de
  /// turno, cirugía registrada o marcada a mano (hoy) y empalmes con otras citas.
  List<Doctor> availableDoctorsFor(Appointment a, AppointmentDetail det) {
  return repo.doctors.where((Doctor d) => d.active && _doctorProblem(d, a, det) == null).toList();
}

  String? _roomProblem(String room, Appointment a, AppointmentDetail det) {
    final DateTime s = a.detailStart(det);
    final DateTime e = a.detailEnd(det);
    for (final Appointment o in repo.appointments) {
      if (o.id == a.id || !o.isActive) continue;
      for (final AppointmentDetail od in o.details) {
        if (od.room == room && overlaps(s, e, o.detailStart(od), o.detailEnd(od))) {
          return '$room ya está ocupado a esa hora.';
        }
      }
    }
    return null;
  }

  /// Asigna médico y/o consultorio a UN detalle (así una mascota puede rotar de
  /// consultorio dentro de la misma visita). Se bloquea si hay empalme.
  String? assignDetail(int apptId, String detailId, {String? doctorId, String? room}) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return 'Esta cita ya no se puede modificar';
    AppointmentDetail? det;
    for (final AppointmentDetail d in a.details) {
      if (d.id == detailId) det = d;
    }
    if (det == null) return 'No se encontró el servicio de la cita';
    if (doctorId != null) {
      final Doctor? d = doctorById(doctorId);
      if (d == null) return 'Elige un médico';
      final String? problem = _doctorProblem(d, a, det);
      if (problem != null) return problem;
    }
    if (room != null) {
      final String? problem = _roomProblem(room, a, det);
      if (problem != null) return '$problem Elige otro consultorio.';
    }
    final bool changedFromPreferred = doctorId != null &&
        a.preferredDoctorId != null &&
        doctorId != a.preferredDoctorId &&
        det.doctorId != doctorId;
    if (doctorId != null) det.doctorId = doctorId;
    if (room != null) det.room = room;
    if (changedFromPreferred) {
      // El cliente pidió a un médico y Recepción le asignó otro: se le avisa.
      _notifyClient(
        a.clientId,
        'Cambio de médico · ${folioText(a.id)}',
        'Pediste con ${doctorName(a.preferredDoctorId)}, pero no tiene espacio a esa hora. '
            'Te atenderá ${doctorName(doctorId)}. Si prefieres esperar a tu médico, llama a Recepción.',
        apptId: a.id,
      );
    }
    notifyListeners();
    return null;
  }

  /// ¿Algún servicio quedó con un médico distinto al que pidió el cliente?
  bool doctorDiffersFromPreferred(Appointment a) =>
      a.preferredDoctorId != null &&
      a.details.any((AppointmentDetail d) => d.doctorId != null && d.doctorId != a.preferredDoctorId);

  /// Completa los médicos/consultorios que falten, detalle por detalle. Si algún
  /// servicio no puede asignarse no se cambia nada y devuelve el motivo.
  String? _autoAssign(Appointment a) {
    final Map<String, String> doctorPick = <String, String>{};
    final Map<String, String> roomPick = <String, String>{};
    for (final AppointmentDetail det in a.sortedDetails) {
      final Service? svc = serviceById(det.serviceId);
      final String label = '${petName(det.petId)} · ${svc?.label ?? 'servicio'} (${timeLabel(a.detailStart(det))})';
      if (det.doctorId == null) {
        Doctor? found;
        final List<Doctor> free = availableDoctorsFor(a, det);
        // Primero el médico que pidió el cliente, si está libre.
        for (final Doctor d in free) {
          if (d.id == a.preferredDoctorId) found = d;
        }
        if (found == null && free.isNotEmpty) found = free.first;
        if (found == null) return 'No hay médico libre para $label.';
        doctorPick[det.id] = found.id;
      }
      if (det.room == null) {
        final List<String> order = <String>[
          if (svc?.room != null) svc!.room!,
          ...kRooms,
        ];
        String? found;
        for (final String r in order) {
          if (_roomProblem(r, a, det) == null) {
            found = r;
            break;
          }
        }
        if (found == null) return 'No hay consultorio libre para $label.';
        roomPick[det.id] = found;
      }
    }
    for (final AppointmentDetail det in a.details) {
      det.doctorId ??= doctorPick[det.id];
      det.room ??= roomPick[det.id];
    }
    return null;
  }

  String? autoAssignAppointment(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return 'Esta cita ya no se puede modificar';
    final String? err = _autoAssign(a);
    notifyListeners();
    return err;
  }

  /// Quita médico y consultorio de todos los servicios (para empezar de nuevo).
  void clearAssignments(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return;
    for (final AppointmentDetail d in a.details) {
      d.doctorId = null;
      d.room = null;
    }
    if (a.status == ApptStatus.confirmada) a.status = ApptStatus.pendiente;
    notifyListeners();
  }

  /// Dos citas activas chocan si algún detalle comparte médico o consultorio en
  /// el mismo horario.
  List<String> conflictReasons(Appointment a) {
    final List<String> out = <String>[];
    if (!a.isActive) return out;
    for (final AppointmentDetail det in a.sortedDetails) {
      if (!det.isAssigned && det.doctorId == null && det.room == null) continue;
      final DateTime s = a.detailStart(det);
      final DateTime e = a.detailEnd(det);
      bool doctorClash = false;
      bool roomClash = false;
      for (final Appointment o in repo.appointments) {
        if (o.id == a.id || !o.isActive) continue;
        for (final AppointmentDetail od in o.details) {
          if (!overlaps(s, e, o.detailStart(od), o.detailEnd(od))) continue;
          if (det.doctorId != null && od.doctorId == det.doctorId) doctorClash = true;
          if (det.room != null && od.room == det.room) roomClash = true;
        }
      }
      final String who = '${petName(det.petId)} · ${serviceLabel(det.serviceId)}';
      if (det.doctorId != null && overlappingSurgeries(det.doctorId!, s, e).isNotEmpty) {
        out.add('$who: ${doctorName(det.doctorId)} está en cirugía en ese horario.');
      }
      if (doctorClash) out.add('$who: ${doctorName(det.doctorId)} ya tiene otra cita en ese horario.');
      if (roomClash) out.add('$who: ${det.room} ya tiene otra cita en ese horario.');
    }
    return out;
  }

  bool hasConflict(Appointment a) => conflictReasons(a).isNotEmpty;

  int conflictCountOn(DateTime day) =>
      repo.appointments.where((Appointment a) => sameDay(a.scheduledAt, day) && hasConflict(a)).length;

  /// Confirma la cita. Exige médico y consultorio en cada servicio y sin empalmes.
  String? confirmAppointment(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return 'Esta cita ya no se puede modificar';
    if (!a.isFullyAssigned) return 'Asigna médico y consultorio a cada servicio antes de confirmar.';
    if (hasConflict(a)) return 'Resuelve los conflictos de horario antes de confirmar.';
    a.status = ApptStatus.confirmada;
    _notifyApptChange(a, 'quedó confirmada');
    notifyListeners();
    return null;
  }

  void toggleCheckin(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return;
    a.checkedIn = !a.checkedIn;
    notifyListeners();
  }

  /// CONCLUSIÓN AUTOMÁTICA: toda cita CONFIRMADA cuya hora de término ya pasó
  /// queda "Concluida" sola (cuenta como ingreso cobrado). Si la cita se
  /// reprograma, su hora de término cambia y se recalcula sola. Las citas
  /// pendientes o reprogramadas sin confirmar NO se concluyen: Recepción decide.
  /// Se revisa cada vez que se abre la agenda, el dashboard o las citas del
  /// cliente (sin timers, así no se queda nada corriendo en segundo plano).
  int autoConcludePast([DateTime? at]) {
    final DateTime now = at ?? DateTime.now();
    int n = 0;
    for (final Appointment a in repo.appointments) {
      if (a.status != ApptStatus.confirmada || a.end.isAfter(now)) continue;
      a.status = ApptStatus.concluida;
      a.autoConcluded = true;
      a.checkedIn = false;
      a.proposedAt = null;
      n++;
    }
    return n;
  }

  String? concludeAppointment(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || a.isFinal) return 'Esta cita ya no se puede modificar';
    if (!a.isFullyAssigned) return 'Asigna médico y consultorio antes de concluir la cita.';
    a.status = ApptStatus.concluida;
    _notifyApptChange(a, 'concluyó. ¡Gracias por tu visita!');
    notifyListeners();
    return null;
  }

  // ======================= RECEPCIÓN: PROPONER OTRO HORARIO =======================
  //
  // El cliente pidió, por ejemplo, a las 4:00 y no hay espacio. Recepción le
  // PROPONE 4:30 o 5:00; el cliente lo acepta o lo rechaza desde su app.

  /// Horarios libres para proponer (con el médico que pidió el cliente, si hay).
  List<int> proposalSlots(Appointment a, DateTime day, {String? doctorId}) {
    final Doctor? d = doctorById(doctorId ?? a.preferredDoctorId);
    if (d != null) return doctorFreeSlots(d, day, a.totalMinutes, ignoreApptId: a.id);
    return <int>[
      for (final int m in clinicSlotMinutes())
        if (slotAvailability(date: day, minutes: m, totalMinutes: a.totalMinutes, ignoreApptId: a.id) ==
            SlotState.ok)
          m,
    ];
  }

  String? proposeNewTime(int apptId, DateTime day, int minutes, {String? doctorId}) {
    if (role != Role.recepcion && !isAdminLevel) return 'Solo Recepción puede proponer horarios';
    final Appointment? a = appointmentById(apptId);
    if (a == null || !a.isActive) return 'Esta cita ya no se puede modificar';
    final HomeRequest? h = homeRequestOf(a);
    if (h != null && h.status.isOnTheRoad) return 'El chofer ya va en camino: no se puede mover la cita.';
    if (!proposalSlots(a, day, doctorId: doctorId).contains(minutes)) {
      return 'Ese horario ya no está libre. Elige otro.';
    }
    a.proposedAt = atMinutes(day, minutes);
    a.proposedDoctorId = doctorId ?? a.preferredDoctorId;
    a.proposalAnswer = ProposalAnswer.pendiente;
    final String who = a.proposedDoctorId == null ? '' : ' con ${doctorName(a.proposedDoctorId)}';
    _notifyClient(
      a.clientId,
      'Te proponemos otro horario · ${folioText(a.id)}',
      'No tenemos espacio a las ${timeLabel(a.scheduledAt)}. ¿Te queda el ${formatDateLong(a.proposedAt!)} '
          'a las ${timeLabel(a.proposedAt!)}$who? Acéptalo o recházalo en "Mis citas".',
      apptId: a.id,
    );
    notifyListeners();
    return null;
  }

  /// El CLIENTE acepta: la cita se mueve al nuevo horario y, si ya tiene médico
  /// y consultorio libres, queda Confirmada.
  String? acceptProposal(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || !a.hasPendingProposal) return 'Ya no hay una propuesta para esta cita';
    final DateTime when = a.proposedAt!;
    final String? doctorId = a.proposedDoctorId;
    if (!proposalSlots(a, dateOnly(when), doctorId: doctorId).contains(minutesOfDay(when))) {
      a.proposedAt = null;
      a.proposalAnswer = ProposalAnswer.rechazada;
      notifyListeners();
      return 'Lo sentimos, ese horario se acaba de ocupar. Recepción te propondrá otro.';
    }
    final HomeRequest? h = homeRequestOf(a);
    if (h != null) {
      final DateTime pickup = _pickupTime(when, h.trip);
      if (!pickup.isAfter(DateTime.now())) return 'El chofer ya no alcanza a pasar por tu mascota a esa hora.';
      h.date = dateOnly(pickup);
      h.timeMinutes = minutesOfDay(pickup);
    }
    a.reschedule(when);
    if (doctorId != null) {
      for (final AppointmentDetail d in a.details) {
        d.doctorId = doctorId;
      }
    }
    _autoAssign(a);
    if (a.isFullyAssigned && !hasConflict(a)) a.status = ApptStatus.confirmada;
    a.proposalAnswer = ProposalAnswer.aceptada;
    notifyListeners();
    return null;
  }

  /// El CLIENTE rechaza: la cita se queda como estaba y Recepción ve el aviso
  /// "El cliente rechazó la propuesta" para llamarle u ofrecer otra.
  String? rejectProposal(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null || !a.hasPendingProposal) return 'Ya no hay una propuesta para esta cita';
    a.proposedAt = null;
    a.proposedDoctorId = null;
    a.proposalAnswer = ProposalAnswer.rechazada;
    notifyListeners();
    return null;
  }

  /// Citas con respuesta del cliente que Recepción debe atender.
  List<Appointment> get proposalAnswers => repo.appointments
      .where((Appointment a) => a.isActive && a.proposalAnswer == ProposalAnswer.rechazada)
      .toList();

  // ======================= RECEPCIÓN: APARTAR HORARIOS =======================

  List<TimeBlock> blocksOn(DateTime day) {
    final List<TimeBlock> list = repo.blocks.where((TimeBlock b) => sameDay(b.start, day)).toList();
    list.sort((TimeBlock a, TimeBlock b) => a.start.compareTo(b.start));
    return list;
  }

  /// Horarios "Desde" que el modal "Apartar horario" puede ofrecer ese día para
  /// [duration] minutos: SOLO dentro del turno real del médico elegido,
  /// excluyendo horas pasadas (si es hoy), su hora de comida, cirugías y citas
  /// ya ocupadas. Sin médico, se ofrecen los horarios de la clínica que aún
  /// tengan consultorio libre.
  List<int> blockStartOptions(DateTime day, String? doctorId, int duration) {
    final Doctor? d = doctorById(doctorId);
    if (d != null) return doctorFreeSlots(d, day, duration);
    final DateTime now = DateTime.now();
    return <int>[
      for (final int m in clinicSlotMinutes())
        if (atMinutes(day, m).isAfter(now) &&
            slotAvailability(date: day, minutes: m, totalMinutes: duration) == SlotState.ok)
          m,
    ];
  }

  /// Aparta un horario (paciente sin cita, mostrador, llamada en curso). Desde
  /// ese momento la app del cliente ya no lo ofrece. Con médico, no puede
  /// encimarse con sus citas, comida o cirugías.
  String? blockSlot(DateTime day, int startMin, int endMin, {String? doctorId, String reason = ''}) {
    if (role != Role.recepcion && !isAdminLevel) return 'Solo Recepción puede apartar horarios';
    if (endMin <= startMin) return 'La hora de fin debe ser posterior al inicio';
    final DateTime start = atMinutes(day, startMin);
    if (!atMinutes(day, endMin).isAfter(DateTime.now())) return 'Ese horario ya pasó';
    if (doctorId != null) {
      final Doctor? d = doctorById(doctorId);
      if (d == null) return 'Elige un médico';
      final String? problem = doctorProblemAt(d, start, endMin - startMin);
      if (problem != null) return problem;
    } else {
      for (int m = startMin; m < endMin; m += 5) {
        if (_busyAt(atMinutes(day, m), null) >= kRooms.length) {
          return 'A las ${minutesLabel(m)} ya están ocupados todos los consultorios.';
        }
      }
    }
    repo.blocks.add(TimeBlock(
      id: repo.newId('blk'),
      start: start,
      durationMin: endMin - startMin,
      doctorId: doctorId,
      reason: reason.trim().isEmpty ? 'Paciente sin cita' : reason.trim(),
    ));
    notifyListeners();
    return null;
  }

  void removeBlock(String id) {
    repo.blocks.removeWhere((TimeBlock b) => b.id == id);
    notifyListeners();
  }

  // ======================= CLIENTE: MÉDICOS =======================

  /// Aviso para el cliente sobre la disponibilidad del médico ese día:
  /// "El Dr. Néstor descansa ese día", "La Dra. Alma sale a comer de...".
  String doctorDayNote(Doctor d, DateTime day) {
    final Shift? sh = d.shiftOn(day);
    if (sh == null) {
      final List<String> works = <String>[
        for (final int w in kWeekdays)
          if (d.schedule.containsKey(w)) kWeekdayAbbr[w]!,
      ];
      return works.isEmpty
          ? '${d.name} solo cubre guardias nocturnas: no agenda citas.'
          : '${d.name} descansa ese día. Atiende: ${works.join(', ')}.';
    }
    final String lunch = sh.hasBreak ? ' Sale a comer de ${sh.breakLabel}.' : '';
    if (sameDay(day, today)) {
      final int m = minutesOfDay(DateTime.now());
      if (m >= sh.end) return '${d.name} ya terminó su turno de hoy (${sh.label}).';
      if (sh.touchesBreak(m, m + 1)) return '${d.name} salió a comer; regresa a las ${minutesLabel(sh.breakEnd!)}.';
    }
    return '${d.name} atiende de ${sh.label}.$lunch';
  }

  // ======================= RECEPCIÓN: CIRUGÍAS =======================

  List<Surgery> surgeriesOn(DateTime day) =>
      repo.surgeries.where((Surgery s) => sameDay(s.start, day)).toList();

  List<Appointment> surgeryAffected(String doctorId, DateTime day, int startMin, int durationMin) {
    final DateTime a = atMinutes(day, startMin);
    final DateTime b = a.add(Duration(minutes: durationMin));
    return repo.appointments.where((Appointment x) {
      if (!x.isActive) return false;
      return x.details.any((AppointmentDetail d) =>
          d.doctorId == doctorId && overlaps(a, b, x.detailStart(d), x.detailEnd(d)));
    }).toList();
  }

  /// Cirugías del médico que se traslapan con el rango [inicio, fin).
  List<Surgery> overlappingSurgeries(String doctorId, DateTime start, DateTime end, {String? ignoreId}) {
    return repo.surgeries
        .where((Surgery s) => s.id != ignoreId && s.doctorId == doctorId && overlaps(start, end, s.start, s.end))
        .toList();
  }

  /// Valida el rango de una cirugía. Devuelve el motivo o null si se puede.
  ///  - inicio < fin, dentro del horario de la clínica (8:00 am – 9:00 pm).
  ///  - NO puede traslaparse con otra cirugía del mismo médico.
  String? surgeryProblem(String? doctorId, DateTime day, int startMin, int endMin) {
    if (doctorId == null) return 'Elige un médico';
    final Doctor? d = doctorById(doctorId);
    if (d == null) return 'Elige un médico';
    if (endMin <= startMin) return 'La hora de fin debe ser posterior a la de inicio';
    if (startMin < kClinicOpenH * 60 || endMin > kClinicCloseH * 60) {
      return 'La cirugía debe quedar entre 8:00 am y 9:00 pm';
    }
    final DateTime start = atMinutes(day, startMin);
    final DateTime end = atMinutes(day, endMin);
    if (!end.isAfter(DateTime.now())) return 'Ese horario ya pasó';
    final List<Surgery> clash = overlappingSurgeries(doctorId, start, end);
    if (clash.isNotEmpty) {
      final Surgery c = clash.first;
      return '${d.name} ya tiene una cirugía de ${timeLabel(c.start)} a ${timeLabel(c.end)}.';
    }
    return null;
  }

  /// Bloquea al médico durante la cirugía (rango inicio–fin) y cancela las citas
  /// que tenía asignadas en ese rango. Devuelve un error o el número de citas
  /// canceladas.
  SurgeryResult registerSurgery(String doctorId, DateTime day, int startMin, int endMin) {
    final String? err = surgeryProblem(doctorId, day, startMin, endMin);
    if (err != null) return SurgeryResult(error: err);
    final int duration = endMin - startMin;
    final List<Appointment> hit = surgeryAffected(doctorId, day, startMin, duration);
    for (final Appointment a in hit) {
      a.cancel();
      a.checkedIn = false;
    }
    repo.surgeries.add(Surgery(
      id: repo.newId('sg'),
      doctorId: doctorId,
      start: atMinutes(day, startMin),
      durationMin: duration,
    ));
    notifyListeners();
    return SurgeryResult(cancelled: hit.length);
  }

  void removeSurgery(String id) {
    repo.surgeries.removeWhere((Surgery s) => s.id == id);
    notifyListeners();
  }

  // ======================= RECEPCIÓN: RECORDATORIOS =======================

  /// Citas del día con recordatorio activo. Respeta el switch "Recibir
  /// recordatorios" del cliente.
  List<Appointment> remindersFor(DateTime day) {
    final List<Appointment> list = repo.appointments.where((Appointment a) {
      if (!sameDay(a.scheduledAt, day) || !a.isActive || !a.reminderOn) return false;
      return clientById(a.clientId)?.receiveReminders ?? true;
    }).toList();
    list.sort((Appointment a, Appointment b) => a.scheduledAt.compareTo(b.scheduledAt));
    return list;
  }

  void markReminderSent(int apptId) {
    final Appointment? a = appointmentById(apptId);
    if (a == null) return;
    a.reminderSent = true;
    notifyListeners();
  }

  /// "Enviar recordatorios de hoy / de mañana": crea un aviso dentro de la app
  /// para cada cliente con cita ese día (si tiene activados los recordatorios) y
  /// marca la cita como avisada. Devuelve cuántos avisos nuevos se enviaron.
  int sendReminders(DateTime day) {
    int sent = 0;
    for (final Appointment a in remindersFor(day)) {
      if (a.reminderSent) continue;
      _notifyClient(
        a.clientId,
        'Recordatorio de cita · ${folioText(a.id)}',
        '${petsLabel(a)} · ${formatDateLong(a.scheduledAt)} a las ${timeLabel(a.scheduledAt)}.\n$kReminderNotice',
        apptId: a.id,
      );
      a.reminderSent = true;
      sent++;
    }
    if (sent > 0) notifyListeners();
    return sent;
  }

  // ======================= SERVICIO A DOMICILIO =======================

  /// Botón "Usar mi ubicación actual" (hoy simulada; luego geolocator).
  Future<GeoPoint?> locateMe() => locationService.currentPosition();

  /// Distancia y tiempo desde la clínica (Calz. Mariano Balleza #3-A) hasta las
  /// coordenadas del domicilio. Sin coordenadas devuelve un promedio marcado
  /// como aproximado.
  Trip tripFor(double? lat, double? lng) {
    if (lat == null || lng == null) return Trip.unknown;
    return Trip.fromClinicTo(lat, lng);
  }

  /// Recepción completa / corrige las coordenadas del domicilio (por ejemplo,
  /// pegando el enlace que el cliente mandó por WhatsApp). Recalcula el viaje.
  String? setHomeCoordinates(String reqId, double lat, double lng) {
    if (role != Role.recepcion && !isAdminLevel) return 'Solo Recepción puede cambiar la ubicación';
    final HomeRequest? r = homeRequestById(reqId);
    if (r == null) return 'No se encontró el servicio';
    r.lat = lat;
    r.lng = lng;
    r.trip = tripFor(lat, lng);
    notifyListeners();
    return null;
  }

  /// Clientes que coinciden con el nombre o el teléfono (buscador al agendar
  /// en Recepción). Con texto vacío no devuelve nada.
  List<Client> clientsMatching(String query, {int limit = 8}) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return <Client>[];
    final String qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return repo.clients
        .where((Client c) =>
            c.name.toLowerCase().contains(q) ||
            (qDigits.length >= 3 && c.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(qDigits)))
        .take(limit)
        .toList();
  }

  /// Servicios a domicilio del cliente en sesión (los abiertos primero).
  List<HomeRequest> clientHomeRequests() {
    final List<HomeRequest> list =
        repo.homeRequests.where((HomeRequest r) => r.clientId == currentClientId).toList();
    list.sort((HomeRequest a, HomeRequest b) {
      if (a.status.isOpen != b.status.isOpen) return a.status.isOpen ? -1 : 1;
      return b.appointmentId.compareTo(a.appointmentId);
    });
    return list;
  }

  int driverActiveCount(String driverId) => repo.homeRequests
      .where((HomeRequest r) => r.driverId == driverId && r.status.isOpen)
      .length;

  // ---------- Ventana real del chofer: IDA + SERVICIO + REGRESO ----------

  /// Minutos del servicio en la cita ligada (lo que tarda la atención).
  int homeServiceMinutes(HomeRequest r) => appointmentById(r.appointmentId)?.totalMinutes ?? 30;

  /// Minutos que el chofer queda ocupado: ida + servicio + regreso, mínimo 60.
  int driverWindowMinutes(HomeRequest r) {
    final int total = r.trip.minutes + homeServiceMinutes(r) + r.trip.minutes;
    return total < kMinDriverWindowMinutes ? kMinDriverWindowMinutes : total;
  }

  /// Salida de la clínica: hora de llegada al domicilio menos el tiempo de ida.
  DateTime driverWindowStart(HomeRequest r) =>
      atMinutes(r.date, r.timeMinutes).subtract(Duration(minutes: r.trip.minutes));

  DateTime driverWindowEnd(HomeRequest r) =>
      driverWindowStart(r).add(Duration(minutes: driverWindowMinutes(r)));

  /// "10:20 am – 11:40 am (ida 15 + servicio 30 + regreso 15 min)".
  String driverWindowLabel(HomeRequest r) {
    final int svc = homeServiceMinutes(r);
    return '${timeLabel(driverWindowStart(r))} – ${timeLabel(driverWindowEnd(r))} '
        '(ida ${r.trip.minutes} + servicio $svc + regreso ${r.trip.minutes} min'
        '${driverWindowMinutes(r) == kMinDriverWindowMinutes && r.trip.minutes * 2 + svc < kMinDriverWindowMinutes ? ', mínimo 60' : ''})';
  }

  /// Servicio del chofer que se EMPALMA con la ventana de [r] (o null si está libre).
  /// Una ruta que ya va en camino lo ocupa hasta que la concluya (aunque se
  /// haya pasado de su hora estimada).
  HomeRequest? driverClash(String driverId, HomeRequest r) {
    final DateTime s = driverWindowStart(r);
    final DateTime e = driverWindowEnd(r);
    final DateTime now = DateTime.now();
    for (final HomeRequest o in repo.homeRequests) {
      if (o.id == r.id || o.driverId != driverId || !o.status.isOpen) continue;
      DateTime oEnd = driverWindowEnd(o);
      if (o.status.isOnTheRoad && oEnd.isBefore(now)) oEnd = now.add(const Duration(minutes: 15));
      if (overlaps(s, e, driverWindowStart(o), oEnd)) return o;
    }
    return null;
  }

  /// Choferes LIBRES en la ventana de [r]: activos, con vehículo y sin otra
  /// ruta activa o empalmada. Es lo único que muestra el selector de Recepción.
  List<Driver> availableDriversFor(HomeRequest r) => repo.drivers
      .where((Driver d) => d.active && driverClash(d.id, r) == null)
      .toList();

  String driverAvailability(String driverId) {
    final int n = driverActiveCount(driverId);
    if (n == 0) return 'disponible ahora';
    return '$n ${n == 1 ? 'ruta' : 'rutas'} en curso';
  }

  String? assignDriver(String reqId, String driverId) {
    final HomeRequest? r = homeRequestById(reqId);
    final Driver? d = driverById(driverId);
    if (r == null || d == null) return 'Elige un chofer';
    if (r.status != HomeStatus.porAsignar && r.status != HomeStatus.asignado) {
      return 'El servicio ya está en curso o terminó: no se puede cambiar de chofer';
    }
    if (!d.active) return '${d.name} tiene la cuenta desactivada';
    final HomeRequest? clash = driverClash(d.id, r);
    if (clash != null) {
      return '${d.name} ya tiene una ruta en ese horario (${folioText(clash.appointmentId)}, '
          '${timeLabel(driverWindowStart(clash))} – ${timeLabel(driverWindowEnd(clash))}).';
    }
    r.driverId = d.id;
    r.status = HomeStatus.asignado;
    notifyListeners();
    return null;
  }

  /// BLOQUEO DE RUTAS: el chofer no puede salir "En camino" a un viaje nuevo
  /// mientras otro suyo siga abierto (en camino, en el domicilio o regresando)
  /// y no haya llegado a la clínica ("Concluido"). Devuelve el motivo o null.
  String? driverBlockReason(String reqId) {
    final HomeRequest? r = homeRequestById(reqId);
    if (r == null || r.status != HomeStatus.asignado) return null;
    for (final HomeRequest o in repo.homeRequests) {
      if (o.id == r.id || o.driverId != r.driverId) continue;
      if (o.status.isOnTheRoad) {
        return 'Primero concluye tu viaje actual (${_namesLabel(o.petIds.map(petName).toList())}) '
            'antes de salir a uno nuevo.';
      }
    }
    return null;
  }

  /// Asignado -> En camino -> Llegué al domicilio -> Regresando a clínica -> Concluido.
  /// Lo ven Recepción y el cliente porque todos leen la misma solicitud.
  /// Devuelve un mensaje si no se pudo avanzar.
  String? advanceHomeStatus(String reqId) {
    final HomeRequest? r = homeRequestById(reqId);
    if (r == null) return 'No se encontró el servicio';
    if (role == Role.chofer && r.driverId != currentDriverId) return 'Esta ruta no está asignada a ti';
    final HomeStatus? next = r.status.next;
    if (next == null) return 'Este servicio ya no admite más cambios';
    if (next == HomeStatus.enCamino) {
      final String? block = driverBlockReason(reqId);
      if (block != null) return block;
    }
    r.status = next;
    if (role == Role.chofer) unawaited(_driverAdvanceRemote(r.id));
    _notifyClient(
      r.clientId,
      'Recolección a domicilio · ${folioText(r.appointmentId)}',
      '${_namesLabel(r.petIds.map(petName).toList())}: ${next.label}',
      apptId: r.appointmentId,
    );
    if (next == HomeStatus.concluido) {
      // La mascota llegó a la clínica: queda en sala de espera.
      final Appointment? a = appointmentById(r.appointmentId);
      if (a != null && a.isActive) a.checkedIn = true;
    }
    notifyListeners();
    return null;
  }

  /// El chofer no escribe tablas: el servidor valida el paso, avisa al cliente y
  /// guarda el nuevo estado. Si lo rechaza, se vuelve a cargar la ruta real.
  Future<void> _driverAdvanceRemote(String reqId) async {
    final String? err = await remote.driverAdvance(reqId);
    if (err != null) {
      pendingMessage = err;
      await remote.refreshIfIdle();
    }
    notifyListeners();
  }

  /// Texto para avisar al cliente (Recepción) según el estado del servicio.
  String homeStatusMessage(HomeRequest r) {
    if (r.status == HomeStatus.porAsignar) return 'Recibimos tu solicitud y estamos asignando un chofer.';
    if (r.status == HomeStatus.asignado) return 'Ya tiene chofer asignado y saldrá a la hora acordada.';
    if (r.status == HomeStatus.enCamino) return 'El chofer va en camino a tu domicilio.';
    if (r.status == HomeStatus.enServicio) return 'El chofer ya llegó a tu domicilio.';
    if (r.status == HomeStatus.regresando) return 'Tu mascota viene de regreso a la clínica.';
    if (r.status == HomeStatus.cancelado) return 'El servicio a domicilio fue cancelado.';
    return 'El servicio concluyó. ¡Gracias por confiar en nosotros!';
  }

  // ======================= ADMINISTRADOR =======================

  DashboardMetrics metricsFor(DateTime day) {
    autoConcludePast();
    return _metricsFor(day);
  }

  DashboardMetrics _metricsFor(DateTime day) => DashboardMetrics.compute(
        day: day,
        appointments: repo.appointments,
        homeRequests: repo.homeRequests,
      );

  /// Valida el horario semanal: salida después de la entrada y la comida
  /// dentro del turno.
  String? _scheduleProblem(Map<int, Shift> schedule) {
    for (final MapEntry<int, Shift> e in schedule.entries) {
      final Shift sh = e.value;
      final String day = kWeekdayNames[e.key] ?? 'Día';
      if (sh.end <= sh.start) return '$day: la salida debe ser posterior a la entrada';
      if (sh.breakStart != null || sh.breakEnd != null) {
        if (!sh.hasBreak) return '$day: la comida debe terminar después de empezar';
        if (sh.breakStart! < sh.start || sh.breakEnd! > sh.end) return '$day: la comida debe quedar dentro del turno';
      }
    }
    return null;
  }

  String? saveDoctor({
    String? id,
    required String name,
    required String especialidad,
    required String cedula,
    String cedulaEspecialidad = '',
    required Map<int, Shift> schedule,
    required Map<int, int> guards,
    String bio = '',
    Uint8List? photo,
    DoctorStatus status = DoctorStatus.disponible,
  }) {
    if (!isAdminLevel) return 'Solo la administración puede editar médicos';
    if (name.trim().isEmpty || especialidad.trim().isEmpty) {
      return 'Completa nombre y especialidad';
    }
    if (schedule.isEmpty && guards.isEmpty) return 'Marca al menos un día de turno o de guardia';
    final String? schedErr = _scheduleProblem(schedule);
    if (schedErr != null) return schedErr;
    // La cédula es OPCIONAL: '' = pendiente de captura, nunca se inventa un
    // número. Cuando se captura, máximo 8 dígitos (el formulario ya lo limita).
    final String ced = cedula.trim();
    final String cedEsp = cedulaEspecialidad.trim();
    if (ced.length > 8 || cedEsp.length > 8) return 'La cédula admite máximo 8 dígitos';
    if (ced.isNotEmpty && repo.doctors.any((Doctor d) => d.id != id && d.cedula == ced)) {
      return 'Ya existe un médico con esa cédula';
    }
    Doctor target;
    if (id != null) {
      final Doctor? d = doctorById(id);
      if (d == null) return 'Médico no encontrado';
      d.name = name.trim();
      d.especialidad = especialidad.trim();
      d.cedula = ced;
      d.cedulaEspecialidad = cedEsp;
      d.bio = bio.trim();
      d.photoBytes = photo;
      d.schedule
        ..clear()
        ..addAll(schedule);
      d.guards
        ..clear()
        ..addAll(guards);
      d.status = status;
      target = d;
    } else {
      target = Doctor(
        id: repo.newId('doc'),
        name: name.trim(),
        especialidad: especialidad.trim(),
        cedula: ced,
        cedulaEspecialidad: cedEsp,
        bio: bio.trim(),
        photoBytes: photo,
        schedule: Map<int, Shift>.from(schedule),
        guards: Map<int, int>.from(guards),
        status: status,
      );
      repo.doctors.add(target);
    }
    // Un solo médico de guardia por noche: se quita esa noche a los demás.
    for (final int day in guards.keys) {
      for (final Doctor o in repo.doctors) {
        if (o.id != target.id) o.guards.remove(day);
      }
    }
    notifyListeners();
    return null;
  }

  /// Asigna (o quita) la guardia nocturna de un día. Solo hay un médico de
  /// guardia por noche: al asignarla se le quita al anterior.
  String? setDoctorGuard(String id, int weekday, {int? startMinutes}) {
    if (!isAdminLevel) return 'Solo la administración puede asignar la guardia';
    final Doctor? d = doctorById(id);
    if (d == null) return 'Médico no encontrado';
    if (startMinutes == null) {
      d.guards.remove(weekday);
    } else {
      for (final Doctor o in repo.doctors) {
        o.guards.remove(weekday);
      }
      d.guards[weekday] = startMinutes;
    }
    notifyListeners();
    return null;
  }

  String? setDoctorActive(String id, bool active) {
    if (!isAdminLevel) return 'Solo la administración puede modificar médicos';
    final Doctor? d = doctorById(id);
    if (d == null) return 'Médico no encontrado';
    if (!active) {
      final int activeCount = repo.doctors.where((Doctor x) => x.active).length;
      if (activeCount <= 1) return 'Debe quedar al menos un médico activo';
      final DateTime now = DateTime.now();
      final bool busy = repo.appointments.any((Appointment a) =>
          a.isActive && a.end.isAfter(now) && a.details.any((AppointmentDetail det) => det.doctorId == id));
      if (busy) return 'Tiene citas pendientes: reasígnalas desde Recepción antes de desactivarlo';
    }
    d.active = active;
    if (!active) d.status = DoctorStatus.disponible;
    notifyListeners();
    return null;
  }

  String? deleteDoctor(String id) {
    if (!isAdminLevel) return 'Solo la administración puede eliminar médicos';
    final Doctor? target = doctorById(id);
    if (target == null) return 'Médico no encontrado';
    final int activeCount = repo.doctors.where((Doctor x) => x.active && x.id != id).length;
    if (activeCount < 1) return 'Debe existir al menos un médico activo';
    final DateTime now = DateTime.now();
    final bool busy = repo.appointments.any((Appointment a) =>
        a.isActive && a.end.isAfter(now) && a.details.any((AppointmentDetail d) => d.doctorId == id));
    if (busy) return 'Tiene citas pendientes: reasígnalas desde Recepción antes de eliminarlo';
    repo.doctors.removeWhere((Doctor d) => d.id == id);
    repo.surgeries.removeWhere((Surgery s) => s.doctorId == id);
    repo.blocks.removeWhere((TimeBlock b) => b.doctorId == id);
    notifyListeners();
    return null;
  }

  /// Cuentas de empleados (Recepción, Administración y choferes).
  List<AppUser> get employees => <AppUser>[...repo.staff, ...repo.drivers];

  /// CREAR EMPLEADO (solo Administrador): nombre, correo, rol y contraseña
  /// provisional. El empleado debe cambiarla en su primer inicio de sesión.
  /// Un chofer nuevo queda sin vehículo: el Admin lo completa al editarlo.
  Future<String?> createEmployee({
    required String name,
    required String email,
    required Role roleOf,
    required String tempPassword,
    String phone = '',
  }) async {
    if (!isAdminLevel) return 'Solo la administración puede crear empleados';
    if (roleOf == Role.cliente) return 'Los clientes se registran solos desde la app';
    if (!creatableRoles.contains(roleOf)) return 'No tienes permiso para crear ese tipo de cuenta';
    if (name.trim().isEmpty) return 'Escribe el nombre del empleado';
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    if (repo.userByEmail(email) != null) return 'Ya existe una cuenta con ese correo';
    final String? passErr = Validators.passwordError(tempPassword);
    if (passErr != null) return passErr;
    // Función segura del servidor (no se usa la llave service_role en la app).
    await remote.flush();
    final String? err = await remote.createEmployee(
      name: name,
      email: email,
      role: roleOf,
      tempPassword: tempPassword,
      phone: phone,
    );
    if (err != null) return err;
    await refreshNow();
    return null;
  }

  /// Elimina una cuenta de Recepción/Administración (no la propia ni el último admin).
  Future<String?> deleteStaff(String id) async {
    final AppUser? u = repo.staff.where((AppUser x) => x.id == id).isEmpty
        ? null
        : repo.staff.firstWhere((AppUser x) => x.id == id);
    if (u == null) return 'Cuenta no encontrada';
    if (u.id == currentUserId) return 'No puedes eliminar tu propia cuenta';
    if (!canManageAccount(u)) return _noPermission(u);
    if (u.role.isAdminLevel && _activeAdmins() <= 1 && u.active) {
      return 'Debe existir al menos un administrador activo';
    }
    await remote.flush();
    final String? err = await remote.deleteEmployee(id);
    if (err != null) return err;
    await refreshNow();
    return null;
  }

  String _noPermission(AppUser u) => isSelf(u)
      ? 'No puedes desactivar ni eliminar tu propia cuenta (edita tus datos desde Perfil)'
      : 'No tienes permiso para modificar esta cuenta';

  int _activeAdmins() => repo.staff.where((AppUser x) => x.role.isAdminLevel && x.active).length;

  /// Edita nombre, correo y teléfono de una cuenta de Recepción / Administración.
  String? updateStaffAccount({
    required String id,
    required String name,
    required String email,
    required String phone,
  }) {
    final AppUser? u = repo.userById(id);
    if (u == null || u is Client) return 'Cuenta no encontrada';
    if (!canManageAccount(u)) return _noPermission(u);
    if (name.trim().isEmpty) return 'Escribe el nombre';
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    if (phone.trim().isNotEmpty && !Validators.isPhone(phone)) return 'El teléfono debe tener 10 dígitos';
    if (email.trim().toLowerCase() != u.email.toLowerCase()) {
      return 'El correo de acceso no se puede cambiar. Crea una cuenta nueva si cambió.';
    }
    u.name = name.trim();
    u.phone = phone.trim();
    notifyListeners();
    return null;
  }

  /// Activa o desactiva una cuenta de empleado (no puede iniciar sesión).
  String? setAccountActive(String id, bool active) {
    final AppUser? u = repo.userById(id);
    if (u == null || u is Client) return 'Cuenta no encontrada';
    if (!canManageAccount(u)) return _noPermission(u);
    if (!active && u.role.isAdminLevel && _activeAdmins() <= 1) {
      return 'Debe quedar al menos un administrador activo';
    }
    if (!active && u is Driver && driverActiveCount(u.id) > 0) {
      return 'Tiene rutas en curso: concluye o reasigna sus servicios primero';
    }
    u.active = active;
    notifyListeners();
    return null;
  }

  /// Edita los datos de un chofer ya existente (se crean con "Crear empleado").
  String? saveDriver({
    required String id,
    required String name,
    required String vehicle,
    required String plates,
    required String phone,
  }) {
    if (!isAdminLevel) return 'Solo la administración puede editar choferes';
    if (name.trim().isEmpty || vehicle.trim().isEmpty) return 'Completa nombre y vehículo del chofer';
    if (plates.trim().isEmpty) return 'Escribe las placas del vehículo';
    if (!Validators.isPhone(phone)) return 'Escribe el teléfono de contacto a 10 dígitos';
    final String pl = plates.trim().toUpperCase();
    if (repo.drivers.any((Driver d) => d.id != id && d.plates.toUpperCase() == pl)) {
      return 'Ya existe un vehículo con esas placas';
    }
    final Driver? d = driverById(id);
    if (d == null) return 'Chofer no encontrado';
    d.name = name.trim();
    d.vehicle = vehicle.trim();
    d.plates = pl;
    d.phone = phone.trim();
    notifyListeners();
    return null;
  }

  Future<String?> deleteDriver(String id) async {
    if (!isAdminLevel) return 'Solo la administración puede eliminar choferes';
    if (repo.drivers.length <= 1) return 'Debe existir al menos un chofer';
    if (driverActiveCount(id) > 0) return 'Tiene rutas en curso: concluye o reasigna sus servicios primero';
    await remote.flush();
    final String? err = await remote.deleteEmployee(id);
    if (err != null) return err;
    await refreshNow();
    return null;
  }

  /// Ajusta nombre, duración y costo. Las citas ya agendadas conservan el precio
  /// y la duración con los que se agendaron.
  ///
  /// Descuento temporal opcional: [discountPct] (1–90 %) vigente hasta
  /// [discountUntil] (incluido). Ambos null = sin descuento.
  String? saveService({
    String? id,
    required String label,
    required int minutes,
    required int price,
    int? discountPct,
    DateTime? discountUntil,
  }) {
    if (!isAdminLevel) return 'Solo la administración puede editar servicios';
    if (label.trim().isEmpty) return 'Ponle un nombre al servicio';
    if (minutes < 0 || price < 0) return 'Duración y costo no pueden ser negativos';
    final int? pct = (discountPct == null || discountPct == 0) ? null : discountPct;
    if (pct != null) {
      if (pct < 1 || pct > 90) return 'El descuento debe ser de 1 % a 90 %';
      if (discountUntil == null) return 'Elige la fecha límite del descuento';
      if (dateOnly(discountUntil).isBefore(today)) return 'La fecha límite del descuento ya pasó';
      if (price == 0) return 'Un servicio sin costo fijo no puede tener descuento';
    }
    final DateTime? until = pct == null ? null : dateOnly(discountUntil!);
    if (id != null) {
      final Service? s = serviceById(id);
      if (s == null) return 'Servicio no encontrado';
      s.label = label.trim();
      s.minutes = minutes;
      s.price = price;
      s.discountPct = pct;
      s.discountUntil = until;
    } else {
      repo.services.add(Service(
        id: repo.newId('svc'),
        label: label.trim(),
        icon: Icons.auto_awesome_outlined,
        minutes: minutes,
        price: price,
        discountPct: pct,
        discountUntil: until,
      ));
    }
    notifyListeners();
    return null;
  }

  String? deleteService(String id) {
    if (!isAdminLevel) return 'Solo la administración puede eliminar servicios';
    if (repo.services.length <= 1) return 'Debe existir al menos un servicio';
    if (repo.appointments.any((Appointment a) => a.isActive && a.hasService(id))) {
      return 'Hay citas activas con este servicio';
    }
    repo.services.removeWhere((Service s) => s.id == id);
    notifyListeners();
    return null;
  }

  /// Aumento anual: un solo porcentaje aplicado a todos los servicios con costo fijo.
  String? applyPriceIncrease(double pct) {
    if (!isAdminLevel) return 'Solo la administración puede cambiar precios';
    if (pct.isNaN || pct <= 0 || pct > 100) return 'Escribe un porcentaje entre 1 y 100';
    for (final Service s in repo.services) {
      if (s.price > 0) s.price = (s.price * (1 + pct / 100)).round();
    }
    notifyListeners();
    return null;
  }

  /// DESCUENTO MASIVO: aplica el mismo [pct] (1–90 %) a TODOS los servicios con
  /// costo, vigente hasta [until] (incluido). Se ve el precio original tachado y
  /// el promocional mientras esté vigente. Devuelve el error o null.
  String? applyBulkDiscount(int pct, DateTime? until) {
    if (!isAdminLevel) return 'Solo la administración puede aplicar descuentos';
    if (pct < 1 || pct > 90) return 'El descuento debe ser de 1 % a 90 %';
    if (until == null) return 'Elige la fecha límite del descuento';
    if (dateOnly(until).isBefore(today)) return 'La fecha límite ya pasó';
    int n = 0;
    for (final Service s in repo.services) {
      if (s.price <= 0) continue;
      s.discountPct = pct;
      s.discountUntil = dateOnly(until);
      n++;
    }
    if (n == 0) return 'No hay servicios con costo fijo para descontar';
    notifyListeners();
    return null;
  }

  /// Quita los descuentos de todos los servicios.
  String? clearAllDiscounts() {
    if (!isAdminLevel) return 'Solo la administración puede quitar descuentos';
    for (final Service s in repo.services) {
      s.discountPct = null;
      s.discountUntil = null;
    }
    notifyListeners();
    return null;
  }

  /// Servicios con descuento vigente hoy.
  int get activeDiscountCount => repo.services.where((Service s) => s.hasActiveDiscount()).length;

  String? updateClinic({
    required String name,
    required String address,
    required String phone,
    required String whatsapp,
    required String email,
  }) {
    if (!isAdminLevel) return 'Solo la administración puede editar la clínica';
    if (name.trim().isEmpty) return 'Escribe el nombre de la clínica';
    if (phone.trim().isEmpty || whatsapp.trim().isEmpty || email.trim().isEmpty) {
      return 'Completa teléfono, WhatsApp y correo';
    }
    if (!Validators.isPhone(phone)) return 'El teléfono de Recepción debe tener 10 dígitos';
    if (!Validators.isPhone(whatsapp)) return 'El WhatsApp debe tener 10 dígitos (la lada +52 se agrega sola)';
    if (!Validators.isEmail(email)) return 'Escribe un correo válido';
    repo.clinic = ClinicInfo(
      name: name.trim(),
      address: address.trim(),
      phone: phoneDisplay(phone),
      whatsapp: whatsappDisplay(whatsapp),
      email: email.trim(),
    );
    notifyListeners();
    return null;
  }
}
