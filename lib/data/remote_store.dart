import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supa;

import '../models/models.dart';
import '../utils/formatters.dart';
import 'repository.dart';
import 'supabase_config.dart';

const String kBusyClientId = '__ocupado__';

class _PhotoRef {
  Uint8List? bytes;
  String? path;
}

class _Table {
  const _Table(
    this.name,
    this.keys,
    this.rows, {
    this.insert = true,
    this.update = true,
    this.delete = true,
  });

  final String name;

  /// Columnas que forman la llave (para update / delete).
  final List<String> keys;
  final Map<String, Map<String, dynamic>> Function() rows;
  final bool insert;
  final bool update;
  final bool delete;
}

/// Resultado de crear una cuenta.
class SignUpResult {
  const SignUpResult({this.error, this.needsEmailConfirmation = false});
  final String? error;
  final bool needsEmailConfirmation;
}

class RemoteStore {
  RemoteStore(this.repo);

  final Repository repo;

  supa.SupabaseClient get _sb => supa.Supabase.instance.client;

  static bool _initialized = false;

  /// Inicializa el SDK (una sola vez por ejecución).
  static Future<void> init() async {
    if (_initialized) return;
    await supa.Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseAnonKey);
    _initialized = true;
  }

  // ---------------------------------------------------------------- estado

  Role? _role;
  String? _uid;

  /// Se llama cuando el servidor rechazó un cambio o falló una carga.
  void Function(String message)? onError;

  /// Se llama cuando los datos cambiaron "por debajo" (recarga, fotos).
  VoidCallback? onDataChanged;

  /// Última copia sincronizada: tabla -> llave -> fila (JSON).
  final Map<String, Map<String, String>> _last = <String, Map<String, String>>{};

  final Map<String, _PhotoRef> _photos = <String, _PhotoRef>{};
  final Map<String, String> _roomIdByName = <String, String>{};
  final Map<String, String> _roomNameById = <String, String>{};

  Timer? _debounce;
  bool _flushing = false;
  bool _again = false;
  bool _loading = false;
  int _generation = 0;

  bool get isBusy => _loading || _flushing || (_debounce?.isActive ?? false);

  /// El chofer no escribe tablas: avanza sus rutas con una función del servidor.
  bool get _readOnly => _role == Role.chofer;

  // ----------------------------------------------------------------- auth

  supa.Session? get session => _sb.auth.currentSession;
  String? get currentUid => _sb.auth.currentUser?.id;
  String? get currentEmail => _sb.auth.currentUser?.email;
  Stream<supa.AuthState> get authChanges => _sb.auth.onAuthStateChange;

  /// Correo y contraseña. Devuelve un mensaje de error o null.
  Future<String?> signIn(String email, String password) async {
    try {
      await _sb.auth.signInWithPassword(email: email.trim(), password: password);
      return null;
    } catch (e) {
      return friendlyError(e, wrongCredentials: true);
    }
  }

  /// Registro de clientes. El rol lo asigna el servidor (trigger handle_new_user).
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    try {
      final supa.AuthResponse res = await _sb.auth.signUp(
        email: email.trim(),
        password: password,
        data: <String, dynamic>{'full_name': name.trim(), 'telefono': phone.trim()},
      );
      // Con "Confirm email" activo en Supabase no hay sesión hasta confirmar.
      return SignUpResult(needsEmailConfirmation: res.session == null);
    } catch (e) {
      return SignUpResult(error: friendlyError(e));
    }
  }

  /// "Continuar con Google": abre el navegador; la sesión llega por [authChanges].
  Future<String?> signInWithGoogle() async {
    try {
      final bool ok = await _sb.auth.signInWithOAuth(
        supa.OAuthProvider.google,
        redirectTo: kIsWeb
            ? 'https://diegoo-13.github.io/VetInnis_Web/'
            : kAuthRedirectUrl,
      );
      return ok ? null : 'No se pudo abrir el inicio de sesión con Google';
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Envía el correo de recuperación (plantilla con logo y código de 6 dígitos).
  Future<String?> sendPasswordReset(String email) async {
    try {
      await _sb.auth.resetPasswordForEmail(email.trim());
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Valida el código del correo y cambia la contraseña.
  Future<String?> resetPasswordWithCode({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _sb.auth.verifyOTP(email: email.trim(), token: code.trim(), type: supa.OtpType.recovery);
    } catch (e) {
      return 'El código no es correcto o ya venció. Solicita uno nuevo.';
    }
    try {
      await _sb.auth.updateUser(supa.UserAttributes(password: newPassword));
      await _sb.auth.signOut();
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Cambia la contraseña de la sesión activa. Verifica la actual primero.
  Future<String?> changePassword({required String current, required String next}) async {
    final String? email = currentEmail;
    if (email == null) return 'Inicia sesión de nuevo';
    try {
      await _sb.auth.signInWithPassword(email: email, password: current);
    } catch (_) {
      return 'La contraseña actual no es correcta';
    }
    try {
      await _sb.auth.updateUser(supa.UserAttributes(password: next));
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// Contraseña provisional -> definitiva (primer inicio de sesión del empleado).
  Future<String?> setNewPassword(String next) async {
    try {
      await _sb.auth.updateUser(supa.UserAttributes(password: next));
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<void> signOut() async {
    _debounce?.cancel();
    _generation++;
    try {
      await _sb.auth.signOut();
    } catch (_) {}
    _role = null;
    _uid = null;
    _last.clear();
    _photos.clear();
  }

  /// Mi fila de `perfiles` (rol, activo, debe_cambiar_password) o null.
  Future<Map<String, dynamic>?> fetchMyProfile() async {
    final String? uid = currentUid;
    if (uid == null) return null;
    final dynamic res = await _sb.from('perfiles').select().eq('id', uid).maybeSingle();
    if (res == null) return null;
    return Map<String, dynamic>.from(res as Map);
  }

  // ------------------------------------------------------------------ RPC

  /// Reserva folios para agendar (si quedan pocos).
  Future<void> reserveFolios({int count = 20}) async {
    try {
      final dynamic res = await _sb.rpc('reservar_folios', params: <String, dynamic>{'p_cantidad': count});
      repo.addFolios((res as List).map((dynamic e) => (e as num).toInt()));
    } catch (e) {
      onError?.call('No se pudieron reservar folios de cita: ${friendlyError(e)}');
    }
  }

  /// ADMIN: crea una cuenta de Administrador, Recepción o Chofer sin exponer la
  /// llave service_role (función segura del servidor).
  Future<String?> createEmployee({
    required String name,
    required String email,
    required Role role,
    required String tempPassword,
    String phone = '',
  }) async {
    try {
      await _sb.rpc('admin_crear_empleado', params: <String, dynamic>{
        'p_email': email.trim(),
        'p_nombre': name.trim(),
        'p_rol': role.dbValue,
        'p_password': tempPassword,
        'p_telefono': phone.trim(),
      });
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  Future<String?> deleteEmployee(String id) async {
    try {
      await _sb.rpc('admin_eliminar_empleado', params: <String, dynamic>{'p_id': id});
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  /// CHOFER: avanza su ruta (el servidor valida y avisa al cliente).
  Future<String?> driverAdvance(String requestId) async {
    try {
      await _sb.rpc('chofer_avanzar_estado', params: <String, dynamic>{'p_solicitud': requestId});
      return null;
    } catch (e) {
      return friendlyError(e);
    }
  }

  // ----------------------------------------------------------------- carga

  Future<List<Map<String, dynamic>>> _fetch(
    String source, {
    String order = 'id',
    String? eqColumn,
    Object? eqValue,
  }) async {
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    int from = 0;
    while (true) {
      final dynamic res;
      if (eqColumn != null) {
        res = await _sb.from(source).select().eq(eqColumn, eqValue!).order(order).range(from, from + 999);
      } else {
        res = await _sb.from(source).select().order(order).range(from, from + 999);
      }
      final List<Map<String, dynamic>> page =
          (res as List).map((dynamic e) => Map<String, dynamic>.from(e as Map)).toList();
      out.addAll(page);
      if (page.length < 1000) break;
      from += 1000;
    }
    return out;
  }

  /// Baja los datos que el rol puede ver y reemplaza el contenido del Repository.
  /// Devuelve un mensaje de error o null.
  Future<String?> loadAll(Role role, String uid) async {
    _loading = true;
    _debounce?.cancel();
    final int gen = ++_generation;
    try {
      final Map<String, List<Map<String, dynamic>>> d = <String, List<Map<String, dynamic>>>{};
      Future<void> load(String key, Future<List<Map<String, dynamic>>> f) async {
        d[key] = await f;
      }

      final List<Future<void>> jobs = <Future<void>>[
        load('clinica', _fetch('clinica', order: 'id')),
      ];
      if (role == Role.chofer) {
        jobs.addAll(<Future<void>>[
          load('perfiles', _fetch('perfiles', eqColumn: 'id', eqValue: uid)),
          load('choferes', _fetch('choferes', eqColumn: 'id', eqValue: uid)),
          load('rutas', _fetch('v_rutas_chofer', order: 'solicitud_id')),
        ]);
      } else {
        jobs.addAll(<Future<void>>[
          load('consultorios', _fetch('consultorios')),
          load('servicios', _fetch('servicios', order: 'orden')),
          load('medicos', _fetch('medicos', order: 'orden')), //<--- Cambio
          load('horarios', _fetch('medico_horarios', order: 'medico_id')),
          load('guardias', _fetch('medico_guardias', order: 'dia')),
          load('cirugias', _fetch('cirugias')),
          load('apartados', _fetch('horarios_apartados')),
          load('clientes', _fetch('clientes')),
          load('mascotas', _fetch('mascotas')),
          load('citas', _fetch('citas', order: 'folio')),
          load('solicitudes', _fetch('solicitudes_domicilio')),
          load('solMascotas', _fetch('solicitud_mascotas', order: 'solicitud_id')),
        ]);
        if (role == Role.cliente) {
          jobs.addAll(<Future<void>>[
            load('perfiles', _fetch('perfiles', eqColumn: 'id', eqValue: uid)),
            load('detalle', _fetch('v_cita_detalle_cliente')),
            load('notificaciones', _fetch('notificaciones')),
            load('ocupacion', _rpcRows('ocupacion_clinica')),
          ]);
        } else {
          jobs.addAll(<Future<void>>[
            load('perfiles', _fetch('perfiles')),
            load('choferes', _fetch('choferes')),
            load('detalle', _fetch('cita_detalle')),
          ]);
        }
      }
      await Future.wait(jobs);
      if (gen != _generation) return null; // llegó otra carga o se cerró sesión

      _role = role;
      _uid = uid;
      _populate(role, uid, d);
      _rebaseline();
      _loading = false;
      unawaited(_loadPhotosInBackground(gen));
      return null;
    } catch (e) {
      return friendlyError(e);
    } finally {
      if (gen == _generation) _loading = false;
    }
  }

  Future<List<Map<String, dynamic>>> _rpcRows(String fn) async {
    final dynamic res = await _sb.rpc(fn);
    return (res as List).map((dynamic e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  // --- helpers de conversión ---
  DateTime _dt(dynamic v) => DateTime.parse(v as String).toLocal();
  DateTime? _dtN(dynamic v) => v == null ? null : _dt(v);
  DateTime _day(dynamic v) {
    final DateTime d = DateTime.parse(v as String);
    return DateTime(d.year, d.month, d.day);
  }

  String? _iso(DateTime? d) => d?.toUtc().toIso8601String();
  String _dateStr(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${pad2(d.month)}-${pad2(d.day)}';
  double? _dbl(dynamic v) => v == null ? null : (v as num).toDouble();
  int _int(dynamic v) => (v as num).toInt();
  String _str(dynamic v) => v == null ? '' : v as String;

  T _enum<T extends Enum>(List<T> values, dynamic v, T fallback) {
    for (final T e in values) {
      if (e.name == v) return e;
    }
    return fallback;
  }

  String _snake(String camel) =>
      camel.replaceAllMapped(RegExp('[A-Z]'), (Match m) => '_${m[0]!.toLowerCase()}');
  String _camel(String snake) =>
      snake.replaceAllMapped(RegExp('_([a-z])'), (Match m) => m[1]!.toUpperCase());

  String? _roomName(dynamic id) => id == null ? null : _roomNameById[id as String];
  String? _roomId(String? name) => name == null ? null : _roomIdByName[name];

  void _setPhotoRef(String bucket, String id, String? path) {
    if (path == null) {
      _photos.remove('$bucket|$id');
      return;
    }
    _photos['$bucket|$id'] = _PhotoRef()..path = path;
  }

  /// Convierte las filas del servidor en modelos y llena el Repository
  /// (sin ningún await: la interfaz nunca ve datos a medias).
  void _populate(Role role, String uid, Map<String, List<Map<String, dynamic>>> d) {
    repo.clear();
    _photos.clear();
    _roomIdByName.clear();
    _roomNameById.clear();

    // --- clínica ---
    final List<Map<String, dynamic>> cl = d['clinica'] ?? <Map<String, dynamic>>[];
    if (cl.isNotEmpty) {
      final Map<String, dynamic> r = cl.first;
      repo.clinic = ClinicInfo(
        name: _str(r['nombre']),
        phone: phoneDisplay(_str(r['telefono'])),
        whatsapp: whatsappDisplay(_str(r['whatsapp'])),
        email: _str(r['email']),
        address: _str(r['direccion']),
      );
    }

    // --- cuentas ---
    final Map<String, Map<String, dynamic>> clientRows = <String, Map<String, dynamic>>{
      for (final Map<String, dynamic> r in d['clientes'] ?? <Map<String, dynamic>>[]) r['id'] as String: r,
    };
    final Map<String, Map<String, dynamic>> driverRows = <String, Map<String, dynamic>>{
      for (final Map<String, dynamic> r in d['choferes'] ?? <Map<String, dynamic>>[]) r['id'] as String: r,
    };
    for (final Map<String, dynamic> r in d['perfiles'] ?? <Map<String, dynamic>>[]) {
      final String id = r['id'] as String;
      final Role rol = _enum(Role.values, r['rol'], Role.cliente);
      final String name = _str(r['nombre']);
      final String email = _str(r['email']);
      final String phone = _str(r['telefono']);
      final bool must = r['debe_cambiar_password'] == true;
      final bool active = r['activo'] != false;
      AppUser user;
      if (rol == Role.cliente) {
        final Map<String, dynamic>? c = clientRows[id];
        final Client cli = Client(
          id: id,
          name: name,
          email: email,
          phone: phone,
          remindDayBefore: c == null ? true : c['recordar_dia_antes'] != false,
          remindMorning: c == null ? true : c['recordar_en_manana'] != false,
        );
        repo.clients.add(cli);
        user = cli;
      } else if (rol == Role.chofer) {
        final Map<String, dynamic>? c = driverRows[id];
        final Driver drv = Driver(
          id: id,
          name: name,
          email: email,
          phone: phone,
          vehicle: c == null ? '' : _str(c['vehiculo']),
          plates: c == null ? '' : _str(c['placas']),
        );
        repo.drivers.add(drv);
        user = drv;
      } else {
        user = AppUser(id: id, role: rol, name: name, email: email, phone: phone);
        repo.staff.add(user);
      }
      user.mustChangePassword = must;
      user.active = active;
      _setPhotoRef(kBucketPerfiles, id, r['foto_url'] as String?);
    }

    if (role == Role.chofer) {
      _populateDriverRoutes(d['rutas'] ?? <Map<String, dynamic>>[]);
      return;
    }

    // --- catálogo ---
    for (final Map<String, dynamic> r in d['consultorios'] ?? <Map<String, dynamic>>[]) {
      final String id = r['id'] as String;
      final String name = _str(r['nombre']);
      _roomIdByName[name] = id;
      _roomNameById[id] = name;
    }
    for (final Map<String, dynamic> r in d['servicios'] ?? <Map<String, dynamic>>[]) {
      repo.services.add(Service(
        id: r['id'] as String,
        label: _str(r['nombre']),
        icon: kServiceIcons[_str(r['icono'])] ?? kServiceIcons['auto_awesome']!,
        minutes: _int(r['duracion_min']),
        price: _int(r['precio']),
        room: _roomName(r['consultorio_sugerido_id']),
        discountPct: r['descuento_pct'] == null ? null : _int(r['descuento_pct']),
        discountUntil: r['descuento_hasta'] == null ? null : _day(r['descuento_hasta']),
      ));
    }
    final Map<String, Doctor> doctorById = <String, Doctor>{};
    for (final Map<String, dynamic> r in d['medicos'] ?? <Map<String, dynamic>>[]) {
      final Doctor doc = Doctor(
        id: r['id'] as String,
        name: _str(r['nombre']),
        especialidad: _str(r['especialidad']),
        cedula: _str(r['cedula']),
        cedulaEspecialidad: _str(r['cedula_especialidad']),
        bio: _str(r['biografia']),
        photoAsset: r['foto_asset'] as String?,
        status: r['estado'] == 'en_cirugia' ? DoctorStatus.enCirugia : DoctorStatus.disponible,
        active: r['activo'] != false,
      );
      doctorById[doc.id] = doc;
      repo.doctors.add(doc);
      _setPhotoRef(kBucketMedicos, doc.id, r['foto_url'] as String?);
    }
    for (final Map<String, dynamic> r in d['horarios'] ?? <Map<String, dynamic>>[]) {
      final Doctor? doc = doctorById[r['medico_id'] as String];
      if (doc == null) continue;
      doc.schedule[_int(r['dia'])] = Shift(
        _int(r['inicio_min']),
        _int(r['fin_min']),
        breakStart: r['comida_inicio'] == null ? null : _int(r['comida_inicio']),
        breakEnd: r['comida_fin'] == null ? null : _int(r['comida_fin']),
      );
    }
    for (final Map<String, dynamic> r in d['guardias'] ?? <Map<String, dynamic>>[]) {
      final Doctor? doc = doctorById[r['medico_id'] as String];
      if (doc == null) continue;
      doc.guards[_int(r['dia'])] = _int(r['inicio_min']);
    }
    for (final Map<String, dynamic> r in d['cirugias'] ?? <Map<String, dynamic>>[]) {
      final DateTime s = _dt(r['inicio']);
      repo.surgeries.add(Surgery(
        id: r['id'] as String,
        doctorId: r['medico_id'] as String,
        start: s,
        durationMin: _dt(r['fin']).difference(s).inMinutes,
      ));
    }
    for (final Map<String, dynamic> r in d['apartados'] ?? <Map<String, dynamic>>[]) {
      final DateTime s = _dt(r['inicio']);
      repo.blocks.add(TimeBlock(
        id: r['id'] as String,
        start: s,
        durationMin: _dt(r['fin']).difference(s).inMinutes,
        doctorId: r['medico_id'] as String?,
        reason: _str(r['motivo']),
      ));
    }

    // --- mascotas ---
    for (final Map<String, dynamic> r in d['mascotas'] ?? <Map<String, dynamic>>[]) {
      final String id = r['id'] as String;
      repo.pets.add(Pet(
        id: id,
        name: _str(r['nombre']),
        species: _str(r['especie']),
        category: _enum(PetCategory.values, r['categoria'], PetCategory.exoticos),
        breed: _str(r['raza']),
        color: _str(r['color']),
        birthDate: _day(r['fecha_nacimiento']),
        ownerId: r['cliente_id'] as String,
      ));
      _setPhotoRef(kBucketMascotas, id, r['foto_url'] as String?);
    }

    // --- solicitudes a domicilio ---
    final Map<String, List<String>> petsOfRequest = <String, List<String>>{};
    for (final Map<String, dynamic> r in d['solMascotas'] ?? <Map<String, dynamic>>[]) {
      petsOfRequest.putIfAbsent(r['solicitud_id'] as String, () => <String>[]).add(r['mascota_id'] as String);
    }
    final Map<int, String> requestOfFolio = <int, String>{};
    for (final Map<String, dynamic> r in d['solicitudes'] ?? <Map<String, dynamic>>[]) {
      final String id = r['id'] as String;
      final int folio = _int(r['cita_folio']);
      requestOfFolio[folio] = id;
      repo.homeRequests.add(HomeRequest(
        id: id,
        appointmentId: folio,
        clientId: r['cliente_id'] as String,
        petIds: petsOfRequest[id] ?? <String>[],
        addr: _str(r['direccion']),
        date: _day(r['fecha']),
        timeMinutes: _int(r['hora_min']),
        notes: _str(r['notas']),
        reason: _str(r['motivo']),
        returnHome: r['regreso_a_domicilio'] == true,
        companionName: _str(r['acompanante_nombre']),
        carrier: _carrierFrom(_str(r['tamano_transportadora'])),
        trip: Trip(
          distanceKm: _dbl(r['distancia_km']) ?? 0,
          minutes: _int(r['duracion_viaje_min']),
          approximate: r['distancia_aproximada'] == true,
        ),
        status: _enum(HomeStatus.values, _camel(_str(r['estado'])), HomeStatus.porAsignar),
        driverId: r['chofer_id'] as String?,
        lat: _dbl(r['latitud']),
        lng: _dbl(r['longitud']),
      ));
    }

    // --- citas y detalle ---
    final Map<int, List<AppointmentDetail>> detailsOf = <int, List<AppointmentDetail>>{};
    for (final Map<String, dynamic> r in d['detalle'] ?? <Map<String, dynamic>>[]) {
      detailsOf.putIfAbsent(_int(r['cita_folio']), () => <AppointmentDetail>[]).add(AppointmentDetail(
            id: r['id'] as String,
            petId: r['mascota_id'] as String,
            serviceId: r['servicio_id'] as String,
            price: _int(r['precio']),
            minutes: _int(r['duracion_min']),
            order: _int(r['orden']),
            doctorId: r['medico_id'] as String?, // el cliente no recibe esta columna
            room: _roomName(r['consultorio_id']),
          ));
    }
    for (final Map<String, dynamic> r in d['citas'] ?? <Map<String, dynamic>>[]) {
      final int folio = _int(r['folio']);
      final List<AppointmentDetail> det = detailsOf[folio] ?? <AppointmentDetail>[];
      det.sort((AppointmentDetail a, AppointmentDetail b) => a.order.compareTo(b.order));
      final Appointment a = Appointment(
        id: folio,
        clientId: r['cliente_id'] as String,
        scheduledAt: _dt(r['fecha_cita']),
        details: det,
        requestedAt: _dt(r['fecha_solicitud']),
        status: _enum(ApptStatus.values, r['estado'], ApptStatus.pendiente),
        rescheduledFrom: _dtN(r['reprogramada_de']),
        checkedIn: r['llego_a_clinica'] == true,
        isNewPatient: r['paciente_nuevo'] == true,
        reminderOn: r['recordatorio_activo'] != false,
        reminderSent: r['recordatorio_enviado'] == true,
        homeRequestId: requestOfFolio[folio],
        channel: _enum(BookingChannel.values, r['canal'], BookingChannel.digital),
        preferredDoctorId: r['medico_preferido_id'] as String?,
      );
      a.proposedAt = _dtN(r['propuesta_fecha']);
      a.proposedDoctorId = r['propuesta_medico_id'] as String?;
      a.proposalAnswer = _enum(ProposalAnswer.values, r['propuesta_respuesta'], ProposalAnswer.ninguna);
      a.autoConcluded = r['concluida_auto'] == true;
      repo.appointments.add(a);
    }

    // --- ocupación de citas ajenas (solo cliente): ocupan horario, sin datos personales ---
    final Map<int, List<Map<String, dynamic>>> busy = <int, List<Map<String, dynamic>>>{};
    for (final Map<String, dynamic> r in d['ocupacion'] ?? <Map<String, dynamic>>[]) {
      busy.putIfAbsent(_int(r['folio']), () => <Map<String, dynamic>>[]).add(r);
    }
    busy.forEach((int folio, List<Map<String, dynamic>> rows) {
      rows.sort((Map<String, dynamic> a, Map<String, dynamic> b) => _int(a['orden']).compareTo(_int(b['orden'])));
      int i = 0;
      repo.appointments.add(Appointment(
        id: folio,
        clientId: kBusyClientId,
        scheduledAt: _dt(rows.first['fecha_cita']),
        status: ApptStatus.confirmada,
        details: <AppointmentDetail>[
          for (final Map<String, dynamic> r in rows)
            AppointmentDetail(
              id: 'ocupado-$folio-${i++}',
              petId: '',
              serviceId: '',
              price: 0,
              minutes: _int(r['duracion_min']),
              order: _int(r['orden']),
              doctorId: r['medico_id'] as String?,
              room: r['consultorio'] as String?,
            ),
        ],
      ));
    });

    // --- avisos ---
    for (final Map<String, dynamic> r in d['notificaciones'] ?? <Map<String, dynamic>>[]) {
      final AppNotification n = AppNotification(
        id: r['id'] as String,
        clientId: r['cliente_id'] as String,
        title: _str(r['titulo']),
        body: _str(r['cuerpo']),
        createdAt: _dt(r['creado_en']),
        read: r['leida'] == true,
        apptId: r['cita_folio'] == null ? null : _int(r['cita_folio']),
      );
      n.pushed = r['enviada_push'] == true;
      repo.notifications.add(n);
    }
  }

  CarrierSize _carrierFrom(String db) {
    for (final CarrierSize c in CarrierSize.values) {
      if (c.dbValue == db) return c;
    }
    return CarrierSize.mediana;
  }

  /// El chofer solo recibe lo de la vista `v_rutas_chofer` (sin teléfonos).
  /// Con eso se arman objetos "fantasma" para que sus pantallas funcionen.
  void _populateDriverRoutes(List<Map<String, dynamic>> rows) {
    for (final Map<String, dynamic> r in rows) {
      final String id = r['solicitud_id'] as String;
      final int folio = _int(r['cita_folio']);
      final String ghostClient = 'cli-$folio';
      repo.clients.add(Client(id: ghostClient, name: _str(r['cliente_nombre_pila']), email: '', phone: ''));
      final List<String> petIds = <String>[];
      final dynamic pets = r['mascotas'];
      if (pets is List) {
        for (final dynamic p in pets) {
          final Map<String, dynamic> m = Map<String, dynamic>.from(p as Map);
          final String species = _str(m['especie']);
          petIds.add(m['id'] as String);
          repo.pets.add(Pet(
            id: m['id'] as String,
            name: _str(m['nombre']),
            species: species,
            category: categoryForSpecies(species),
            breed: '',
            color: '',
            birthDate: DateTime(2000),
            ownerId: ghostClient,
          ));
        }
      }
      repo.appointments.add(Appointment(
        id: folio,
        clientId: ghostClient,
        scheduledAt: atMinutes(_day(r['fecha']), _int(r['hora_min'])),
        homeRequestId: id,
        details: <AppointmentDetail>[
          AppointmentDetail(
            id: 'ruta-$folio',
            petId: petIds.isEmpty ? '' : petIds.first,
            serviceId: '',
            price: 0,
            minutes: _int(r['servicio_min']),
          ),
        ],
      ));
      repo.homeRequests.add(HomeRequest(
        id: id,
        appointmentId: folio,
        clientId: ghostClient,
        petIds: petIds,
        addr: _str(r['direccion']),
        date: _day(r['fecha']),
        timeMinutes: _int(r['hora_min']),
        notes: _str(r['notas']),
        reason: _str(r['motivo']),
        returnHome: r['regreso_a_domicilio'] == true,
        companionName: _str(r['acompanante_nombre']),
        carrier: _carrierFrom(_str(r['tamano_transportadora'])),
        trip: Trip(
          distanceKm: _dbl(r['distancia_km']) ?? 0,
          minutes: _int(r['duracion_viaje_min']),
          approximate: r['distancia_aproximada'] == true,
        ),
        status: _enum(HomeStatus.values, _camel(_str(r['estado'])), HomeStatus.porAsignar),
        driverId: r['chofer_id'] as String?,
        lat: _dbl(r['latitud']),
        lng: _dbl(r['longitud']),
      ));
    }
  }

  // --------------------------------------------------------------- fotos

  Future<void> _loadPhotosInBackground(int gen) async {
    final List<Future<void> Function()> jobs = <Future<void> Function()>[];

    void add(String bucket, String id, void Function(Uint8List bytes) assign) {
      final _PhotoRef? ref = _photos['$bucket|$id'];
      if (ref == null || ref.path == null || ref.bytes != null) return;
      jobs.add(() async {
        try {
          final Uint8List bytes = await _sb.storage.from(bucket).download(ref.path!);
          if (gen != _generation) return;
          ref.bytes = bytes;
          assign(bytes);
        } catch (_) {
          // Sin foto disponible: se queda el dibujo o las iniciales.
        }
      });
    }

    for (final AppUser u in repo.users) {
      add(kBucketPerfiles, u.id, (Uint8List b) => u.photoBytes = b);
    }
    for (final Pet p in repo.pets) {
      add(kBucketMascotas, p.id, (Uint8List b) => p.photoBytes = b);
    }
    for (final Doctor doc in repo.doctors) {
      add(kBucketMedicos, doc.id, (Uint8List b) => doc.photoBytes = b);
    }
    if (jobs.isEmpty) return;

    // De 6 en 6 para no saturar la red.
    int done = 0;
    for (int i = 0; i < jobs.length; i += 6) {
      if (gen != _generation) return;
      final List<Future<void>> batch = <Future<void>>[
        for (int j = i; j < i + 6 && j < jobs.length; j++) jobs[j](),
      ];
      await Future.wait(batch);
      done += batch.length;
      if (gen == _generation && (done >= jobs.length || done % 12 == 0)) onDataChanged?.call();
    }
  }

  Future<void> _syncPhotos() async {
    Future<void> one(String bucket, String id, String path, Uint8List? bytes) async {
      final _PhotoRef ref = _photos.putIfAbsent('$bucket|$id', () => _PhotoRef());
      if (identical(ref.bytes, bytes)) return;
      if (bytes == null) {
        final String? old = ref.path;
        if (old != null) {
          try {
            await _sb.storage.from(bucket).remove(<String>[old]);
          } catch (_) {}
        }
        ref.path = null;
        ref.bytes = null;
      } else {
        await _sb.storage.from(bucket).uploadBinary(
              path,
              bytes,
              fileOptions: const supa.FileOptions(upsert: true, contentType: 'image/png'),
            );
        ref.path = path;
        ref.bytes = bytes;
      }
    }

    for (final AppUser u in repo.users) {
      if (u.id == kBusyClientId || !_canWritePhoto(u)) continue;
      await one(kBucketPerfiles, u.id, '${u.id}/avatar.png', u.photoBytes);
    }
    for (final Pet p in repo.pets) {
      await one(kBucketMascotas, p.id, '${p.ownerId}/${p.id}.png', p.photoBytes);
    }
    if (_role == Role.admin) {
      for (final Doctor d in repo.doctors) {
        await one(kBucketMedicos, d.id, '${d.id}.png', d.photoBytes);
      }
    }
  }

  /// Solo se suben las fotos que las políticas de Storage permiten.
  bool _canWritePhoto(AppUser u) {
    if (_role == Role.admin || _role == Role.recepcion) return true;
    return u.id == _uid;
  }

  String? _photoPath(String bucket, String id) => _photos['$bucket|$id']?.path;

  // ------------------------------------------------- filas (modelo -> tabla)

  Map<String, Map<String, dynamic>> _rowsPerfiles() {
    final Map<String, Map<String, dynamic>> out = <String, Map<String, dynamic>>{};
    for (final AppUser u in repo.users) {
      out[u.id] = <String, dynamic>{
        'id': u.id,
        'rol': u.role.dbValue,
        'nombre': u.name,
        'email': u.email,
        'telefono': u.phone,
        'debe_cambiar_password': u.mustChangePassword,
        'foto_url': _photoPath(kBucketPerfiles, u.id),
        'activo': u.active,
      };
    }
    return out;
  }

  Map<String, Map<String, dynamic>> _rowsClientes() => <String, Map<String, dynamic>>{
        for (final Client c in repo.clients)
          c.id: <String, dynamic>{
            'id': c.id,
            'recordar_dia_antes': c.remindDayBefore,
            'recordar_en_manana': c.remindMorning,
          },
      };

  Map<String, Map<String, dynamic>> _rowsChoferes() => <String, Map<String, dynamic>>{
        for (final Driver d in repo.drivers)
          d.id: <String, dynamic>{'id': d.id, 'vehiculo': d.vehicle, 'placas': d.plates},
      };

  Map<String, Map<String, dynamic>> _rowsServicios() => <String, Map<String, dynamic>>{
        for (final Service s in repo.services)
          s.id: <String, dynamic>{
            'id': s.id,
            'nombre': s.label,
            'icono': serviceIconKey(s.icon),
            'duracion_min': s.minutes,
            'precio': s.price,
            'consultorio_sugerido_id': _roomId(s.room),
            'activo': true,
            'descuento_pct': s.discountPct,
            'descuento_hasta': s.discountUntil == null ? null : _dateStr(s.discountUntil!),
          },
      };

  Map<String, Map<String, dynamic>> _rowsMedicos() => <String, Map<String, dynamic>>{
        for (final Doctor d in repo.doctors)
          d.id: <String, dynamic>{
            'id': d.id,
            'nombre': d.name,
            'especialidad': d.especialidad,
            'cedula': d.cedula.trim().isEmpty ? null : d.cedula.trim(),
            'cedula_especialidad': d.cedulaEspecialidad.trim().isEmpty ? null : d.cedulaEspecialidad.trim(),
            'biografia': d.bio,
            'foto_url': _photoPath(kBucketMedicos, d.id),
            'foto_asset': d.photoAsset,
            'estado': d.status == DoctorStatus.enCirugia ? 'en_cirugia' : 'disponible',
            'activo': d.active,
          },
      };

  Map<String, Map<String, dynamic>> _rowsHorarios() {
    final Map<String, Map<String, dynamic>> out = <String, Map<String, dynamic>>{};
    for (final Doctor d in repo.doctors) {
      d.schedule.forEach((int day, Shift s) {
        out['${d.id}|$day'] = <String, dynamic>{
          'medico_id': d.id,
          'dia': day,
          'inicio_min': s.start,
          'fin_min': s.end,
          'comida_inicio': s.hasBreak ? s.breakStart : null,
          'comida_fin': s.hasBreak ? s.breakEnd : null,
        };
      });
    };
    return out;
  }

  Map<String, Map<String, dynamic>> _rowsGuardias() {
    final Map<String, Map<String, dynamic>> out = <String, Map<String, dynamic>>{};
    for (final Doctor d in repo.doctors) {
      d.guards.forEach((int day, int start) {
        out['$day'] = <String, dynamic>{'dia': day, 'medico_id': d.id, 'inicio_min': start};
      });
    }
    return out;
  }

  Map<String, Map<String, dynamic>> _rowsMascotas() => <String, Map<String, dynamic>>{
        for (final Pet p in repo.pets)
          p.id: <String, dynamic>{
            'id': p.id,
            'cliente_id': p.ownerId,
            'nombre': p.name,
            'especie': p.species,
            'raza': p.breed,
            'color': p.color,
            'fecha_nacimiento': _dateStr(p.birthDate),
            'categoria': p.category.name,
            'foto_url': _photoPath(kBucketMascotas, p.id),
            'activo': true,
          },
      };

  Iterable<Appointment> get _realAppointments =>
      repo.appointments.where((Appointment a) => a.clientId != kBusyClientId);

  Map<String, Map<String, dynamic>> _rowsCitas() => <String, Map<String, dynamic>>{
        for (final Appointment a in _realAppointments)
          '${a.id}': <String, dynamic>{
            'folio': a.id,
            'cliente_id': a.clientId,
            'fecha_solicitud': _iso(a.requestedAt),
            'fecha_cita': _iso(a.scheduledAt),
            'estado': a.status.name,
            'reprogramada_de': _iso(a.rescheduledFrom),
            'llego_a_clinica': a.checkedIn,
            'paciente_nuevo': a.isNewPatient,
            'recordatorio_activo': a.reminderOn,
            'recordatorio_enviado': a.reminderSent,
            'canal': a.channel.dbValue,
            'medico_preferido_id': a.preferredDoctorId,
            'propuesta_fecha': _iso(a.proposedAt),
            'propuesta_medico_id': a.proposedDoctorId,
            'propuesta_respuesta': a.proposalAnswer.name,
            'concluida_auto': a.autoConcluded,
          },
      };

  Map<String, Map<String, dynamic>> _rowsDetalle() {
    final Map<String, Map<String, dynamic>> out = <String, Map<String, dynamic>>{};
    for (final Appointment a in _realAppointments) {
      for (final AppointmentDetail d in a.details) {
        out[d.id] = <String, dynamic>{
          'id': d.id,
          'cita_folio': a.id,
          'mascota_id': d.petId,
          'servicio_id': d.serviceId,
          'precio': d.price,
          'duracion_min': d.minutes,
          'orden': d.order,
          'medico_id': d.doctorId,
          'consultorio_id': _roomId(d.room),
        };
      }
    }
    return out;
  }

  Map<String, Map<String, dynamic>> _rowsCirugias() => <String, Map<String, dynamic>>{
        for (final Surgery s in repo.surgeries)
          s.id: <String, dynamic>{
            'id': s.id,
            'medico_id': s.doctorId,
            'inicio': _iso(s.start),
            'fin': _iso(s.end),
          },
      };

  Map<String, Map<String, dynamic>> _rowsApartados() => <String, Map<String, dynamic>>{
        for (final TimeBlock b in repo.blocks)
          b.id: <String, dynamic>{
            'id': b.id,
            'medico_id': b.doctorId,
            'inicio': _iso(b.start),
            'fin': _iso(b.end),
            'motivo': b.reason.isEmpty ? 'Paciente sin cita' : b.reason,
          },
      };

  Map<String, Map<String, dynamic>> _rowsSolicitudes() => <String, Map<String, dynamic>>{
        for (final HomeRequest r in repo.homeRequests)
          r.id: <String, dynamic>{
            'id': r.id,
            'cita_folio': r.appointmentId,
            'cliente_id': r.clientId,
            'direccion': r.addr,
            'latitud': r.lat == null ? null : double.parse(r.lat!.toStringAsFixed(6)),
            'longitud': r.lng == null ? null : double.parse(r.lng!.toStringAsFixed(6)),
            'fecha': _dateStr(r.date),
            'hora_min': r.timeMinutes,
            'notas': r.notes,
            'motivo': r.reason,
            'regreso_a_domicilio': r.returnHome,
            'acompanante_nombre': r.companionName,
            'tamano_transportadora': r.carrier.dbValue,
            'distancia_km': double.parse(r.trip.distanceKm.toStringAsFixed(1)),
            'duracion_viaje_min': r.trip.minutes,
            'distancia_aproximada': r.trip.approximate,
            'estado': _snake(r.status.name),
            'chofer_id': r.driverId,
          },
      };

  Map<String, Map<String, dynamic>> _rowsSolMascotas() {
    final Map<String, Map<String, dynamic>> out = <String, Map<String, dynamic>>{};
    for (final HomeRequest r in repo.homeRequests) {
      for (final String pid in r.petIds) {
        out['${r.id}|$pid'] = <String, dynamic>{'solicitud_id': r.id, 'mascota_id': pid};
      }
    }
    return out;
  }

  Map<String, Map<String, dynamic>> _rowsNotificaciones() => <String, Map<String, dynamic>>{
        for (final AppNotification n in repo.notifications)
          n.id: <String, dynamic>{
            'id': n.id,
            'cliente_id': n.clientId,
            'cita_folio': n.apptId,
            'titulo': n.title,
            'cuerpo': n.body,
            'leida': n.read,
            'enviada_push': n.pushed,
            'creado_en': _iso(n.createdAt),
          },
      };

  Map<String, Map<String, dynamic>> _rowsClinica() => <String, Map<String, dynamic>>{
        'true': <String, dynamic>{
          'id': true,
          'nombre': repo.clinic.name,
          'telefono': phoneDigits10(repo.clinic.phone),
          'whatsapp': phoneDigits10(repo.clinic.whatsapp),
          'email': repo.clinic.email,
          'direccion': repo.clinic.address,
        },
      };

  /// Tablas en orden de llaves foráneas (padres primero) y lo que cada rol puede
  /// hacer en ellas (espejo de las políticas RLS de vetcare_ddl.sql).
  List<_Table> _tables() {
    final bool client = _role == Role.cliente;
    final bool admin = _role == Role.admin;
    return <_Table>[
      // Las cuentas de empleados se crean/eliminan con funciones RPC, no aquí.
      _Table('perfiles', <String>['id'], _rowsPerfiles, insert: !client, delete: false),
      _Table('clientes', <String>['id'], _rowsClientes, insert: !client, delete: false),
      _Table('choferes', <String>['id'], _rowsChoferes, insert: false, update: !client, delete: false),
      _Table('servicios', <String>['id'], _rowsServicios, insert: admin, update: admin, delete: admin),
      _Table('medicos', <String>['id'], _rowsMedicos,
          insert: admin, update: admin || _role == Role.recepcion, delete: false),
      _Table('medico_horarios', <String>['medico_id', 'dia'], _rowsHorarios,
          insert: admin, update: admin, delete: admin),
      _Table('medico_guardias', <String>['dia'], _rowsGuardias, insert: admin, update: admin, delete: admin),
      _Table('mascotas', <String>['id'], _rowsMascotas, delete: !client),
      _Table('citas', <String>['folio'], _rowsCitas, delete: !client),
      // El cliente solo AGREGA detalle al agendar; médico y consultorio son de Recepción.
      _Table('cita_detalle', <String>['id'], _rowsDetalle, update: !client, delete: !client),
      _Table('cirugias', <String>['id'], _rowsCirugias, insert: !client, update: !client, delete: !client),
      _Table('horarios_apartados', <String>['id'], _rowsApartados,
          insert: !client, update: !client, delete: !client),
      _Table('solicitudes_domicilio', <String>['id'], _rowsSolicitudes, delete: !client),
      _Table('solicitud_mascotas', <String>['solicitud_id', 'mascota_id'], _rowsSolMascotas,
          update: false, delete: !client),
      _Table('notificaciones', <String>['id'], _rowsNotificaciones, insert: !client, delete: false),
      _Table('clinica', <String>['id'], _rowsClinica, insert: false, update: admin, delete: false),
    ];
  }

  /// Toma una "foto" de todo lo cargado para que solo se guarden cambios nuevos.
  void _rebaseline() {
    _last.clear();
    if (_readOnly) return;
    for (final _Table t in _tables()) {
      _last[t.name] = <String, String>{
        for (final MapEntry<String, Map<String, dynamic>> e in t.rows().entries) e.key: jsonEncode(e.value),
      };
    }
  }

  // ---------------------------------------------------------------- guardado

  /// AppState lo llama en cada notifyListeners().
  void markDirty() {
    if (_role == null || _readOnly || _loading) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), flush);
  }

  /// Guarda ya (por ejemplo antes de cerrar sesión). Devuelve un error o null.
  Future<String?> flush() async {
    _debounce?.cancel();
    if (_role == null || _readOnly || _loading) return null;
    if (_flushing) {
      _again = true;
      return null;
    }
    _flushing = true;
    String? error;
    try {
      do {
        _again = false;
        await _flushOnce();
      } while (_again);
    } catch (e) {
      error = friendlyError(e);
    } finally {
      _flushing = false;
    }
    if (error != null) {
      onError?.call('No se pudo guardar el cambio: $error');
      // Vuelve a la versión del servidor para no dejar datos "fantasma".
      final Role? role = _role;
      final String? uid = _uid;
      if (role != null && uid != null) {
        await loadAll(role, uid);
        onDataChanged?.call();
      }
    }
    return error;
  }

  Future<void> _flushOnce() async {
    await _syncPhotos();
    final List<_Table> tables = _tables();
    final Map<String, Map<String, Map<String, dynamic>>> now = <String, Map<String, Map<String, dynamic>>>{
      for (final _Table t in tables) t.name: t.rows(),
    };

    // 1) Altas y cambios (padres primero).
    for (final _Table t in tables) {
      final Map<String, Map<String, dynamic>> cur = now[t.name]!;
      final Map<String, String> prev = _last.putIfAbsent(t.name, () => <String, String>{});
      final List<String> inserts = <String>[];
      final List<String> updates = <String>[];
      cur.forEach((String k, Map<String, dynamic> row) {
        final String? old = prev[k];
        if (old == null) {
          inserts.add(k);
        } else if (old != jsonEncode(row)) {
          updates.add(k);
        }
      });
      if (inserts.isNotEmpty && t.insert) {
        await _sb.from(t.name).insert(<Map<String, dynamic>>[for (final String k in inserts) cur[k]!]);
      }
      for (final String k in inserts) {
        prev[k] = jsonEncode(cur[k]);
      }
      for (final String k in updates) {
        if (t.update) {
          final Map<String, dynamic> row = cur[k]!;
          final Map<String, dynamic> payload = <String, dynamic>{
            for (final MapEntry<String, dynamic> e in row.entries)
              if (!t.keys.contains(e.key)) e.key: e.value,
          };
          dynamic q = _sb.from(t.name).update(payload);
          for (final String c in t.keys) {
            q = q.eq(c, row[c]);
          }
          await q;
        }
        prev[k] = jsonEncode(cur[k]);
      }
    }

    // 2) Bajas (hijos primero).
    for (final _Table t in tables.reversed) {
      final Map<String, Map<String, dynamic>> cur = now[t.name]!;
      final Map<String, String> prev = _last.putIfAbsent(t.name, () => <String, String>{});
      final List<String> gone = prev.keys.where((String k) => !cur.containsKey(k)).toList();
      for (final String k in gone) {
        if (t.name == 'medicos' && _role == Role.admin) {
          await _sb.from('medicos').update(<String, dynamic>{'activo': false}).eq('id', k);
        } else if (t.delete) {
          dynamic q = _sb.from(t.name).delete();
          final List<String> parts = k.split('|');
          for (int i = 0; i < t.keys.length; i++) {
            final String raw = parts[i];
            final Object value = (t.name == 'citas' || t.keys[i] == 'dia') ? int.parse(raw) : raw;
            q = q.eq(t.keys[i], value);
          }
          await q;
        }
        prev.remove(k);
      }
    }
  }

  /// Recarga los datos del servidor si no hay nada pendiente de guardar.
  Future<void> refreshIfIdle() async {
    final Role? role = _role;
    final String? uid = _uid;
    if (role == null || uid == null || isBusy) return;
    final String? err = await loadAll(role, uid);
    if (err == null) onDataChanged?.call();
  }

  // ------------------------------------------------------------- mensajes

  /// Texto en español para el usuario (nunca se muestra el error técnico crudo).
  String friendlyError(Object e, {bool wrongCredentials = false}) {
    if (e is supa.AuthException) {
      final String m = e.message.toLowerCase();
      if (m.contains('invalid login') || m.contains('invalid credentials')) {
        return 'Correo o contraseña incorrectos';
      }
      if (m.contains('not confirmed')) return 'Confirma tu correo antes de entrar (revisa tu bandeja de entrada).';
      if (m.contains('already registered') || m.contains('already been registered')) {
        return 'Ya existe una cuenta con ese correo';
      }
      if (m.contains('rate limit') || m.contains('too many') || m.contains('seconds')) {
        return 'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.';
      }
      if (m.contains('same password') || m.contains('different from the old')) {
        return 'La nueva contraseña debe ser distinta a la actual';
      }
      if (m.contains('weak') || m.contains('password should')) {
        return 'La contraseña es muy débil. Mínimo 8 caracteres con letras y números.';
      }
      return wrongCredentials ? 'Correo o contraseña incorrectos' : 'No se pudo completar el acceso. Inténtalo de nuevo.';
    }
    if (e is supa.PostgrestException) {
      // Los mensajes que escribimos en el SQL ya vienen en español.
      if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
      if (e.code == '42501') return 'No tienes permiso para esta acción';
      if (e.code == '23505') return 'Ya existe un registro con esos datos';
      if (e.code == '23503') return 'Este dato está en uso por otro registro';
      if (e.code == '23514') return 'Hay un dato fuera de rango';
      if (e.message.isNotEmpty && e.message.length < 140 && RegExp(r'[áéíóúñ ]').hasMatch(e.message)) {
        return e.message;
      }
      return 'El servidor rechazó la operación';
    }
    if (e is supa.StorageException) return 'No se pudo guardar la foto. Inténtalo de nuevo.';
    final String s = e.toString().toLowerCase();
    if (s.contains('socket') || s.contains('network') || s.contains('connection') || s.contains('failed host')) {
      return 'Sin conexión a internet. Revisa tu red e inténtalo de nuevo.';
    }
    return 'Ocurrió un error inesperado. Inténtalo de nuevo.';
  }
}
