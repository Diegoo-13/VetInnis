import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/formatters.dart';

// =============================================================================
// VetInnis · Modelos de dominio (Fase 1: solo UI + datos de ejemplo)
//
//  - Cita = patrón Maestro-Detalle: [Appointment] (maestro) contiene varias
//    [AppointmentDetail] (una por mascota + servicio). El médico y el consultorio
//    se asignan POR DETALLE y solo los llena Recepción; el cliente no los ve.
//  - La cita tiene fecha de solicitud y fecha programada, y los estados
//    Pendiente, Confirmada, Reprogramada, Concluida y Cancelada. El costo total
//    y el tiempo total se calculan sumando el detalle (nunca se guardan).
//  - Mascota: la edad no se captura; se calcula desde la fecha de nacimiento.
//  - Folio: la cita usa un id ENTERO autoincremental (SERIAL en PostgreSQL) que
//    se muestra como "Folio 0012" (sin #). Las mascotas NO tienen código de
//    expediente: el sistema no maneja información clínica.
//  - Cuentas: [AppUser] guarda el rol (cliente, recepción, chofer, admin). Cliente
//    y Chofer extienden esa clase con sus datos propios.
//  - Privacidad: Cliente y Chofer NUNCA se contactan entre sí. Solo Recepción
//    ve teléfonos de ambos. El chofer lee únicamente [DriverRouteView].
//
// Todo se mapea 1:1 con las tablas del DDL (vetcare_ddl.sql).
// =============================================================================

// ======================= ENUMS =======================

/// Roles de la app (4 operativos + cliente). Jerarquía simplificada:
///   admin (control total) > recepcion / chofer.
/// Cualquier admin gestiona personal, servicios, descuentos y la clínica, pero
/// nunca puede desactivar ni eliminar SU PROPIA cuenta (evita auto-bloqueos).
enum Role { cliente, recepcion, chofer, admin }

extension RoleLabel on Role {
  String get label {
    if (this == Role.cliente) return 'Cliente';
    if (this == Role.recepcion) return 'Recepción';
    if (this == Role.chofer) return 'Chofer';
    return 'Administrador';
  }

  /// Valor del enum `rol_usuario` en PostgreSQL.
  String get dbValue => name;

  /// Abre el panel de Administración.
  bool get isAdminLevel => this == Role.admin;
}

enum PetCategory { pequenas, exoticos, grandes }

extension PetCategoryLabel on PetCategory {
  String get label {
    if (this == PetCategory.pequenas) return 'Especies pequeñas';
    if (this == PetCategory.exoticos) return 'Exóticos';
    return 'Grandes especies';
  }
}

/// Especies que elige directamente el usuario (sin términos científicos).
/// "Reptil" cubre iguanas, geckos, camaleones, pogonas y serpientes.
const List<String> kSpecies = [
  'Perro', 'Gato', 'Conejo', 'Tortuga', 'Hámster', 'Cuyo (Cobaya)', 'Ave', 'Reptil', 'Erizo / Hurón', 'Otro',
];

/// Opción de raza para quien no la conoce (siempre aparece primero).
const String kBreedUnknown = 'Mestizo / No sé';

/// Opción para escribir una raza que no está en la lista.
const String kBreedOther = 'Otra (escribir)';

/// Razas / variedades comunes por especie para el selector del registro de
/// mascotas (además de "Mestizo / No sé" y "Otra (escribir)").
const Map<String, List<String>> kBreedsBySpecies = <String, List<String>>{
  'Perro': [
    'Chihuahua', 'Labrador Retriever', 'Golden Retriever', 'Pastor Alemán', 'Schnauzer', 'Poodle (French)',
    'Pug', 'Bulldog Francés', 'Pitbull', 'Husky Siberiano', 'Yorkshire Terrier', 'Shih Tzu',
    'Bóxer', 'Beagle', 'Dálmata', 'Rottweiler', 'Xoloitzcuintle', 'Cocker Spaniel', 'Maltés', 'Pomerania',
  ],
  'Gato': [
    'Doméstico de pelo corto', 'Doméstico de pelo largo', 'Siamés', 'Persa', 'Angora', 'Maine Coon',
    'Bengalí', 'Británico de pelo corto', 'Esfinge',
  ],
  'Conejo': ['Belier (orejas caídas)', 'Cabeza de león', 'Rex', 'Holandés', 'Enano', 'Mini lop', 'Californiano'],
  'Tortuga': [
    'Orejas rojas (de agua)', 'De caja', 'Rusa', 'Sulcata', 'De agua (otra)', 'De tierra (otra)',
  ],
  'Hámster': ['Sirio (dorado)', 'Ruso (enano)', 'Roborovski', 'Chino', 'Campbell'],
  'Cuyo (Cobaya)': ['Americano (pelo corto)', 'Abisinio', 'Peruano (pelo largo)', 'Teddy', 'Crestado', 'Skinny (sin pelo)'],
  'Ave': [
    'Perico australiano', 'Ninfa / Cocotilla', 'Agapornis', 'Canario', 'Loro', 'Guacamaya', 'Cacatúa', 'Gallina',
  ],
  'Reptil': [
    'Iguana', 'Gecko leopardo', 'Camaleón', 'Dragón barbudo (pogona)', 'Serpiente', 'Lagartija',
  ],
  'Erizo / Hurón': ['Erizo africano (pigmeo)', 'Erizo albino', 'Hurón', 'Hurón albino'],
  'Otro': [],
};

/// Lista que muestra el selector: "Mestizo / No sé", las comunes de la especie
/// y "Otra (escribir)" al final.
List<String> breedOptionsFor(String species) => <String>[
      kBreedUnknown,
      ...(kBreedsBySpecies[species] ?? const <String>[]),
      kBreedOther,
    ];

/// La categoría se autocompleta según la especie:
///  - Perro y Gato -> Especies pequeñas.
///  - Conejo, Tortuga, Hámster, Cuyo, Ave, Reptil, Erizo / Hurón y Otro -> Exóticos.
/// (Los valores antiguos "Vaca", "Burro", "Cerdo" y "Caballo" se siguen
/// reconociendo como Grandes especies por si ya existían en la base.)
PetCategory categoryForSpecies(String species) {
  switch (species) {
    case 'Perro':
    case 'Gato':
    case 'Gata':
      return PetCategory.pequenas;
    case 'Vaca':
    case 'Burro':
    case 'Cerdo':
    case 'Caballo':
      return PetCategory.grandes;
    default:
      return PetCategory.exoticos;
  }
}

/// Estados de la cita (maestro).
///  - pendiente: el cliente la solicitó y Recepción aún no la confirma.
///  - confirmada: Recepción la aceptó.
///  - reprogramada: se movió a otra fecha/hora y espera nueva asignación.
///  - concluida: la clínica atendió la cita (se conserva del flujo de Recepción).
///  - cancelada: estado final; libera la disponibilidad.
enum ApptStatus { pendiente, confirmada, reprogramada, concluida, cancelada }

extension ApptStatusLabel on ApptStatus {
  String get label {
    if (this == ApptStatus.pendiente) return 'Pendiente';
    if (this == ApptStatus.confirmada) return 'Confirmada';
    if (this == ApptStatus.reprogramada) return 'Reprogramada';
    if (this == ApptStatus.concluida) return 'Concluida';
    return 'Cancelada';
  }
}

/// Seguimiento del servicio a domicilio. SIN GPS en vivo: el chofer avanza el
/// estado con botones.
///  porAsignar -> asignado -> enCamino -> enServicio ("Llegué al domicilio")
///  -> regresando (a la clínica) -> concluido
enum HomeStatus { porAsignar, asignado, enCamino, enServicio, regresando, concluido, cancelado }

extension HomeStatusLabel on HomeStatus {
  String get label {
    if (this == HomeStatus.porAsignar) return 'Por asignar';
    if (this == HomeStatus.asignado) return 'Asignado';
    if (this == HomeStatus.enCamino) return 'En camino';
    if (this == HomeStatus.enServicio) return 'En el domicilio';
    if (this == HomeStatus.regresando) return 'Regresando a clínica';
    if (this == HomeStatus.cancelado) return 'Cancelado';
    return 'Concluido';
  }

  /// Sigue abierto (ni concluido ni cancelado).
  bool get isOpen => this != HomeStatus.concluido && this != HomeStatus.cancelado;

  /// El chofer ya salió: desde "En camino" el cliente ya no puede cancelar.
  bool get isOnTheRoad =>
      this == HomeStatus.enCamino || this == HomeStatus.enServicio || this == HomeStatus.regresando;

  /// Cómo lo llama el chofer en su pantalla.
  String get driverLabel {
    if (this == HomeStatus.enServicio) return 'Llegué al domicilio';
    if (this == HomeStatus.porAsignar) return 'Por asignar';
    return label;
  }

  /// Avance (1..4) del seguimiento que ve el cliente.
  int get progress {
    if (this == HomeStatus.porAsignar) return 1;
    if (this == HomeStatus.cancelado) return 0;
    if (this == HomeStatus.asignado) return 2;
    if (this == HomeStatus.concluido) return 4;
    return 3; // enCamino, enServicio, regresando
  }

  /// Siguiente estado que el chofer puede marcar (null = no hay botón).
  HomeStatus? get next {
    if (this == HomeStatus.asignado) return HomeStatus.enCamino;
    if (this == HomeStatus.enCamino) return HomeStatus.enServicio;
    if (this == HomeStatus.enServicio) return HomeStatus.regresando;
    if (this == HomeStatus.regresando) return HomeStatus.concluido;
    return null;
  }

  /// Texto del botón de progreso del chofer.
  String get driverActionLabel {
    if (this == HomeStatus.asignado) return 'Salir hacia el domicilio';
    if (this == HomeStatus.enCamino) return 'Llegué al domicilio';
    if (this == HomeStatus.enServicio) return 'Regresar a la clínica';
    if (this == HomeStatus.regresando) return 'Llegué a la clínica (concluir)';
    if (this == HomeStatus.cancelado) return 'Servicio cancelado';
    return 'Servicio concluido';
  }
}

/// Resultado de consultar si un horario se puede ocupar.
/// lunch = el horario cae en la hora de comida del médico.
/// blocked = Recepción apartó ese horario (paciente sin cita / mostrador).
enum SlotState { ok, rest, outOfHours, busy, surgery, past, lunch, blocked }

/// Disponibilidad del médico. "enCirugia" se puede marcar a mano o sale solo
/// cuando hay una cirugía registrada en este momento; "descanso" y
/// "fueraDeTurno" se calculan con su horario.
enum DoctorStatus { disponible, enCirugia, descanso, fueraDeTurno }

extension DoctorStatusLabel on DoctorStatus {
  String get label {
    if (this == DoctorStatus.disponible) return 'Disponible';
    if (this == DoctorStatus.enCirugia) return 'En cirugía';
    if (this == DoctorStatus.descanso) return 'Descanso';
    return 'Fuera de turno';
  }
}

// ======================= PERSONAS =======================

/// Cuenta de la app (tabla `perfiles`). TODOS los roles comparten estos datos,
/// que son los que muestra el perfil universal: foto, nombre, correo y teléfono.
class AppUser {
  AppUser({
    required this.id,
    required this.role,
    required this.name,
    required this.email,
    this.phone = '',
    this.photoBytes,
    this.mustChangePassword = false,
    this.active = true,
  });

  final String id;

  /// Rol de la cuenta: cliente, recepcion, chofer o admin. Con él la app decide
  /// a qué panel redirigir después del inicio de sesión.
  final Role role;
  String name;
  String email;

  /// Solo la ve Recepción/Admin. El chofer y el cliente NUNCA reciben el del otro.
  String phone;

  /// Foto de perfil (bytes en memoria). Se sube a Supabase Storage (bucket
  /// `perfiles`) y en la tabla solo se guarda la ruta (perfiles.foto_url).
  Uint8List? photoBytes;

  /// true cuando el Administrador creó la cuenta con contraseña provisional:
  /// el empleado debe cambiarla en su primer inicio de sesión.
  bool mustChangePassword;

  /// false = cuenta desactivada por la administración (no puede iniciar sesión).
  bool active;

  String get firstName => name.trim().split(' ').first;
  String get initials {
    final parts = name.trim().split(' ').where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

class Client extends AppUser {
  Client({
    required String id,
    required String name,
    required String email,
    required String phone,
    Uint8List? photoBytes,
    this.remindDayBefore = true,
    this.remindMorning = true,
  }) : super(
          id: id,
          role: Role.cliente,
          name: name,
          email: email,
          phone: phone,
          photoBytes: photoBytes,
        );

  bool remindDayBefore;
  bool remindMorning;

  /// Interruptor único "Recibir recordatorios" del Perfil.
  bool get receiveReminders => remindDayBefore || remindMorning;
  set receiveReminders(bool value) {
    remindDayBefore = value;
    remindMorning = value;
  }
}

/// Turno de UN día de un médico (minutos del día: 540 = 9:00 am).
/// [breakStart]–[breakEnd] es su hora de comida: no se le agendan citas.
class Shift {
  const Shift(this.start, this.end, {this.breakStart, this.breakEnd});

  final int start;
  final int end;
  final int? breakStart;
  final int? breakEnd;

  bool get hasBreak => breakStart != null && breakEnd != null && breakEnd! > breakStart!;

  /// ¿El rango [from, to) queda dentro del turno?
  bool inShift(int from, int to) => from >= start && to <= end;

  /// ¿El rango [from, to) toca la hora de comida?
  bool touchesBreak(int from, int to) => hasBreak && from < breakEnd! && breakStart! < to;

  /// Dentro del turno y fuera de la comida.
  bool covers(int from, int to) => inShift(from, to) && !touchesBreak(from, to);

  String get label => '${minutesLabel(start)} – ${minutesLabel(end)}';
  String get breakLabel => hasBreak ? '${minutesLabel(breakStart!)} – ${minutesLabel(breakEnd!)}' : 'Sin comida';

  Shift copyWith({int? start, int? end, int? breakStart, int? breakEnd, bool clearBreak = false}) => Shift(
        start ?? this.start,
        end ?? this.end,
        breakStart: clearBreak ? null : (breakStart ?? this.breakStart),
        breakEnd: clearBreak ? null : (breakEnd ?? this.breakEnd),
      );
}

/// Días de la semana con DateTime.weekday: 1 = lunes ... 7 = domingo.
const List<int> kWeekdays = <int>[1, 2, 3, 4, 5, 6, 7];
const Map<int, String> kWeekdayNames = <int, String>{
  1: 'Lunes', 2: 'Martes', 3: 'Miércoles', 4: 'Jueves', 5: 'Viernes', 6: 'Sábado', 7: 'Domingo',
};
const Map<int, String> kWeekdayAbbr = <int, String>{
  1: 'Lun', 2: 'Mar', 3: 'Mié', 4: 'Jue', 5: 'Vie', 6: 'Sáb', 7: 'Dom',
};

/// Las guardias nocturnas terminan a las 8:00 am del día siguiente.
const int kGuardEndMinutes = 8 * 60;

/// Médico de la clínica con su horario SEMANAL (cada día puede ser distinto,
/// como en la hoja de turnos), su hora de comida y sus guardias nocturnas.
class Doctor {
  Doctor({
    required this.id,
    required this.name,
    required this.especialidad,
    required this.cedula,
    this.cedulaEspecialidad = '',
    Map<int, Shift>? schedule,
    Map<int, int>? guards,
    this.bio = '',
    this.photoBytes,
    this.photoAsset,
    this.status = DoctorStatus.disponible,
    this.active = true,
  })  : schedule = schedule ?? <int, Shift>{},
        guards = guards ?? <int, int>{};

  final String id;
  String name;
  String especialidad;

  /// Cédula profesional (máx. 8 dígitos). '' = pendiente de captura: NUNCA se
  /// inventa un número, se deja vacío hasta que el médico la registre.
  String cedula;

  /// Cédula de especialidad (opcional, p. ej. oftalmología). '' = sin registrar.
  String cedulaEspecialidad;

  /// Presentación / descripción general de lo que hace (la ve Recepción al
  /// elegir médico y el cliente en "Nuestros médicos").
  String bio;

  /// Foto del médico tomada/subida desde Admin (tiene prioridad sobre
  /// [photoAsset]). null = usa la foto predeterminada o las iniciales.
  /// Con Supabase se sube a Storage y en la tabla va solo la URL.
  Uint8List? photoBytes;

  /// Foto predeterminada incluida en la app (assets/doctors/<id>.jpg), cargada
  /// sin depender de internet. Se usa mientras el Admin no suba otra foto.
  String? photoAsset;

  /// Turno por día (DateTime.weekday). Día ausente = descansa.
  final Map<int, Shift> schedule;

  /// Guardia nocturna por día: weekday -> minuto de inicio (ej. 1380 = 11:00 pm).
  /// Termina a las 8:00 am del día siguiente. Solo urgencias, no citas normales.
  final Map<int, int> guards;
  
  /// Disponibilidad marcada a mano (disponible / en cirugía). El estado real del
  /// momento lo calcula AppState.doctorStatus (cirugías, comida, descanso y horario).
  DoctorStatus status;
  bool active;

  Shift? shiftOn(DateTime day) => schedule[day.weekday];
  bool worksOn(DateTime day) => schedule.containsKey(day.weekday);
  bool hasGuardOn(DateTime day) => guards.containsKey(day.weekday);

  /// ¿Tiene alguna guardia en la semana?
  bool get guardia => guards.isNotEmpty;

  /// "Lun, Mié" / "Ninguno".
  String get restDaysLabel {
    final List<String> off = <String>[
      for (final int d in kWeekdays)
        if (!schedule.containsKey(d)) kWeekdayAbbr[d]!,
    ];
    return off.isEmpty ? 'Ninguno' : off.join(', ');
  }

  /// "Guardia: Lun 10:00 pm" / "".
  String get guardsLabel {
    if (guards.isEmpty) return '';
    return guards.entries
        .map((MapEntry<int, int> e) => '${kWeekdayAbbr[e.key]} ${minutesLabel(e.value)}')
        .join(', ');
  }

  /// Horario de ese día en texto ("9:00 am – 8:00 pm" o "Descansa").
  String hoursOn(DateTime day) => shiftOn(day)?.label ?? 'Descansa';

  String get initials {
    final String clean = name.replaceFirst(RegExp(r'^(Dra?\.)\s*'), '').trim();
    return clean.isEmpty ? '?' : clean[0].toUpperCase();
  }

  /// "Céd. 8124114 (Esp. 10153475)", "Céd. 13794824" o "" si no hay ninguna
  /// capturada todavía (nunca se inventa un número).
  String get cedulaLabel {
    if (cedula.isEmpty) return '';
    final String esp = cedulaEspecialidad.isEmpty ? '' : ' (Esp. $cedulaEspecialidad)';
    return 'Céd. $cedula$esp';
  }
}

class Driver extends AppUser {
  Driver({
    required String id,
    required String name,
    required String email,
    this.vehicle = '',
    this.plates = '',
    String phone = '',
    bool mustChangePassword = false,
  }) : super(
          id: id,
          role: Role.chofer,
          name: name,
          email: email,
          phone: phone,
          mustChangePassword: mustChangePassword,
        );

  /// Marca, modelo y color (ej. "Nissan NP300 gris").
  String vehicle;
  String plates;

  /// ¿Ya tiene vehículo y placas capturados? (Un chofer recién creado no.)
  bool get hasVehicle => vehicle.trim().isNotEmpty && plates.trim().isNotEmpty;

  /// "Nissan NP300 gris · XYZ-456-B". Si no hay placas, solo el vehículo.
  String get vehicleLabel {
    if (vehicle.trim().isEmpty) return 'Sin vehículo asignado';
    return plates.trim().isEmpty ? vehicle : '$vehicle · $plates';
  }
}

// ======================= MASCOTAS =======================

class Pet {
  Pet({
    required this.id,
    required this.name,
    required this.species,
    required this.category,
    required this.breed,
    required this.color,
    required this.birthDate,
    required this.ownerId,
    this.photoBytes,
  });

  final String id;
  String name; // obligatorio
  String species; // obligatorio
  PetCategory category;
  String breed; // obligatorio
  String color; // obligatorio
  DateTime birthDate; // obligatorio (DatePicker en la UI)

  /// Cliente dueño (clientes.id). El nombre y teléfono del dueño se consultan
  /// siempre al cliente: no se duplican aquí.
  String ownerId;

  /// Foto de la mascota (image_picker). Con Supabase se sube a Storage y en la
  /// tabla solo se guarda la URL (mascotas.foto_url). null = avatar ilustrado.
  Uint8List? photoBytes;

  /// Meses cumplidos hasta [now] (por defecto, hoy).
  int ageInMonths([DateTime? now]) => monthsBetween(birthDate, now ?? DateTime.now());

  /// Años cumplidos hasta [now] (por defecto, hoy).
  int ageInYears([DateTime? now]) => ageInMonths(now) ~/ 12;

  /// "3 años", "1 año", "8 meses", "Menos de 1 mes". Se recalcula cada vez.
  String ageLabel([DateTime? now]) => ageLabelFor(birthDate, now);

  /// Valida los campos obligatorios del registro. Devuelve el mensaje de error
  /// o null si todo está completo.
  static String? validate({
    required String name,
    required String species,
    required String breed,
    required String color,
    required DateTime? birthDate,
    DateTime? now,
  }) {
    if (name.trim().isEmpty) return 'Escribe el nombre de la mascota';
    if (species.trim().isEmpty) return 'Selecciona la especie';
    if (breed.trim().isEmpty || breed.trim() == kBreedOther) return 'Elige o escribe la raza';
    if (color.trim().isEmpty) return 'Escribe el color';
    if (birthDate == null) return 'Selecciona la fecha de nacimiento';
    if (birthDate.isAfter(now ?? DateTime.now())) {
      return 'La fecha de nacimiento no puede ser futura';
    }
    return null;
  }
}

/// Edad en texto a partir de una fecha de nacimiento.
String ageLabelFor(DateTime birth, [DateTime? now]) {
  final int months = monthsBetween(birth, now ?? DateTime.now());
  if (months >= 24) return '${months ~/ 12} años';
  if (months >= 12) return '1 año';
  if (months >= 2) return '$months meses';
  if (months == 1) return '1 mes';
  return 'Menos de 1 mes';
}

/// Meses completos entre dos fechas.
int monthsBetween(DateTime from, DateTime to) {
  int months = (to.year - from.year) * 12 + (to.month - from.month);
  if (to.day < from.day) months -= 1;
  return months < 0 ? 0 : months;
}

// ======================= CATÁLOGO DE LA CLÍNICA =======================

/// Iconos de los servicios. La base de datos guarda la CLAVE (servicios.icono).
const Map<String, IconData> kServiceIcons = <String, IconData>{
  'medical_services': Icons.medical_services_outlined,
  'person': Icons.person_outline,
  'content_cut': Icons.content_cut,
  'medication': Icons.medication_outlined,
  'shield': Icons.shield_outlined,
  'photo_camera': Icons.photo_camera_outlined,
  'healing': Icons.healing,
  'bed': Icons.bed_outlined,
  'cleaning_services': Icons.cleaning_services_outlined,
  'auto_awesome': Icons.auto_awesome_outlined,
};

/// Clave de icono (para guardar en la base) de un [IconData].
String serviceIconKey(IconData icon) {
  for (final MapEntry<String, IconData> e in kServiceIcons.entries) {
    if (e.value.codePoint == icon.codePoint) return e.key;
  }
  return 'auto_awesome';
}

class Service {
  Service({
    required this.id,
    required this.label,
    required this.icon,
    required this.minutes,
    required this.price,
    this.room,
    this.discountPct,
    this.discountUntil,
  });

  final String id;
  String label;
  IconData icon;
  int minutes; // 0 = duración variable
  int price;

  /// Descuento temporal opcional (ej. 10 = 10 %). null = sin descuento.
  int? discountPct;

  /// Último día (incluido) en que aplica el descuento.
  DateTime? discountUntil;

  /// ¿El descuento aplica en [at] (hoy por defecto)?
  bool hasActiveDiscount([DateTime? at]) {
    final int pct = discountPct ?? 0;
    final DateTime? until = discountUntil;
    if (pct <= 0 || until == null || price <= 0) return false;
    final DateTime d = at ?? DateTime.now();
    final DateTime day = DateTime(d.year, d.month, d.day);
    return !day.isAfter(DateTime(until.year, until.month, until.day));
  }

  /// Precio a cobrar: con el descuento si está vigente; si no, el original.
  int finalPrice([DateTime? at]) {
    if (!hasActiveDiscount(at)) return price;
    return (price * (100 - discountPct!) / 100).round();
  }

  /// Consultorio SUGERIDO para este servicio (o null = según disponibilidad).
  /// Recepción puede asignar otro en el detalle de la cita.
  String? room;

  int get effectiveMinutes => minutes > 0 ? minutes : 30;
}

class ClinicInfo {
  ClinicInfo({
    required this.phone,
    required this.whatsapp,
    required this.email,
    this.name = 'Clínica Veterinaria Innis',
    this.address = '',
  });

  String name;
  String phone;
  String whatsapp;
  String email;
  String address;
}

// ======================= CITAS (MAESTRO - DETALLE) =======================

/// DETALLE de la cita: una mascota recibe un servicio.
/// `doctorId` y `room` los llena Recepción internamente; el cliente no los ve.
/// `price` y `minutes` son una FOTO del catálogo al agendar: si el Administrador
/// sube los precios después, las citas ya agendadas no cambian.
class AppointmentDetail {
  AppointmentDetail({
    required this.id,
    required this.petId,
    required this.serviceId,
    required this.price,
    required this.minutes,
    this.order = 0,
    this.doctorId,
    this.room,
  });

  /// Crea el detalle copiando precio y duración del servicio.
  factory AppointmentDetail.fromService({
    required String id,
    required String petId,
    required Service service,
    int order = 0,
  }) {
    return AppointmentDetail(
      id: id,
      petId: petId,
      serviceId: service.id,
      price: service.finalPrice(), // foto del precio vigente (con descuento si aplica)
      minutes: service.effectiveMinutes,
      order: order,
    );
  }

  final String id;
  String petId;
  String serviceId;
  int price;
  int minutes;

  /// Orden de atención dentro de la visita (0, 1, 2...). Permite que la mascota
  /// rote de consultorio/médico en la misma visita.
  int order;

  /// medico_asignado (solo Recepción).
  String? doctorId;

  /// consultorio_asignado (solo Recepción).
  String? room;

  bool get isAssigned => doctorId != null && room != null;
}

/// Cómo llegó la cita a la clínica.
///  - presencial: Recepción la capturó en mostrador (el cliente vino en persona).
///  - digital: por teléfono, WhatsApp o la app del cliente.
enum BookingChannel { presencial, digital }

extension BookingChannelLabel on BookingChannel {
  String get label => this == BookingChannel.presencial ? 'Presencial' : 'Digital';
  String get longLabel =>
      this == BookingChannel.presencial ? 'Presencial (mostrador)' : 'Digital (teléfono, WhatsApp o app)';
  String get dbValue => name;
}

/// Respuesta del cliente al horario que le propuso Recepción.
enum ProposalAnswer { ninguna, pendiente, aceptada, rechazada }

/// MAESTRO de la cita: un solo ID para toda la visita, aunque vengan varias
/// mascotas y varios servicios.
class Appointment {
  Appointment({
    required this.id,
    required this.clientId,
    required this.scheduledAt,
    required this.details,
    DateTime? requestedAt,
    this.status = ApptStatus.pendiente,
    this.rescheduledFrom,
    this.checkedIn = false,
    this.isNewPatient = false,
    this.reminderOn = true,
    this.reminderSent = false,
    this.homeRequestId,
    this.channel = BookingChannel.digital,
    this.preferredDoctorId,
  }) : requestedAt = requestedAt ?? DateTime.now();

  /// Canal por el que se agendó (presencial o digital).
  BookingChannel channel;

  /// Médico que el CLIENTE pidió (null = sin preferencia). Si Recepción asigna
  /// a otro, la app avisa al cliente.
  String? preferredDoctorId;

  /// Nuevo horario que Recepción PROPONE porque el pedido no tenía espacio.
  /// El cliente lo acepta o lo rechaza desde su app.
  DateTime? proposedAt;

  /// Médico con el que se propone el nuevo horario (opcional).
  String? proposedDoctorId;

  /// Respuesta del cliente a la última propuesta.
  ProposalAnswer proposalAnswer = ProposalAnswer.ninguna;

  /// true = la app la concluyó sola al pasar su hora de término.
  bool autoConcluded = false;

  bool get hasPendingProposal => proposedAt != null && isActive;

  /// Folio de la cita: entero autoincremental (SERIAL en PostgreSQL). Es el
  /// número que el cliente guarda y que Recepción usa para buscar la cita.
  final int id;
  String clientId;

  /// Número de folio para mostrar: "0012". En pantalla siempre va precedido de
  /// la palabra "Folio" (Folio 0012), nunca con #.
  String get folio => folioLabel(id);

  /// Si la cita incluye recolección a domicilio, id de la solicitud del chofer.
  final String? homeRequestId;
  bool get isHome => homeRequestId != null;

  /// fecha_solicitud: cuándo se creó la cita. No cambia.
  final DateTime requestedAt;

  /// fecha_cita: fecha y hora programadas (cambia al reprogramar).
  DateTime scheduledAt;

  /// Fecha original, si la cita fue reprogramada (null = nunca se movió).
  DateTime? rescheduledFrom;
  ApptStatus status;
  final List<AppointmentDetail> details;
  bool checkedIn;
  bool isNewPatient;
  bool reminderOn;
  bool reminderSent;

  // ---------- Totales (se calculan, no se guardan) ----------

  /// Costo total: suma del precio de cada servicio del detalle.
  int get totalPrice => details.fold<int>(0, (int sum, AppointmentDetail d) => sum + d.price);

  /// Tiempo total en minutos: suma de la duración de cada servicio.
  int get totalMinutes => details.fold<int>(0, (int sum, AppointmentDetail d) => sum + d.minutes);

  DateTime get end => scheduledAt.add(Duration(minutes: totalMinutes));

  /// Mascotas distintas de la cita.
  List<String> get petIds {
    final List<String> out = <String>[];
    for (final AppointmentDetail d in details) {
      if (!out.contains(d.petId)) out.add(d.petId);
    }
    return out;
  }

  List<AppointmentDetail> detailsForPet(String petId) =>
      details.where((AppointmentDetail d) => d.petId == petId).toList();

  bool hasService(String serviceId) =>
      details.any((AppointmentDetail d) => d.serviceId == serviceId);

  // ---------- Horario de cada detalle dentro de la visita ----------

  /// Detalles en el orden en que se atienden.
  List<AppointmentDetail> get sortedDetails {
    final List<AppointmentDetail> list = List<AppointmentDetail>.from(details);
    list.sort((AppointmentDetail a, AppointmentDetail b) => a.order.compareTo(b.order));
    return list;
  }

  /// Hora a la que empieza este detalle: los servicios se atienden en orden,
  /// uno después de otro.
  DateTime detailStart(AppointmentDetail detail) {
    int offset = 0;
    for (final AppointmentDetail d in sortedDetails) {
      if (identical(d, detail)) break;
      offset += d.minutes;
    }
    return scheduledAt.add(Duration(minutes: offset));
  }

  DateTime detailEnd(AppointmentDetail detail) =>
      detailStart(detail).add(Duration(minutes: detail.minutes));

  // ---------- Estado ----------

  /// Una cita activa ocupa horario, médico y consultorio.
  bool get isActive =>
      status == ApptStatus.pendiente ||
      status == ApptStatus.confirmada ||
      status == ApptStatus.reprogramada;

  /// Concluida y cancelada son estados finales.
  bool get isFinal =>
      status == ApptStatus.concluida || status == ApptStatus.cancelada;

  bool get canCancel => isActive;
  bool get canReschedule => isActive;

  /// ¿Recepción ya asignó médico y consultorio a todos los detalles?
  bool get isFullyAssigned =>
      details.isNotEmpty && details.every((AppointmentDetail d) => d.isAssigned);

  /// Cancela la cita. Como la disponibilidad se calcula solo con citas activas,
  /// el horario, el médico y el consultorio quedan libres de inmediato.
  void cancel() {
    status = ApptStatus.cancelada;
  }

  /// Mueve la cita a otra fecha/hora. Libera el horario anterior: se borran las
  /// asignaciones (médico/consultorio) porque dependían del horario viejo, y
  /// Recepción debe volver a asignarlas.
  void reschedule(DateTime newStart) {
    rescheduledFrom ??= scheduledAt;
    scheduledAt = newStart;
    proposedAt = null;
    proposedDoctorId = null;
    status = ApptStatus.reprogramada;
    checkedIn = false;
    reminderSent = false;
    for (final AppointmentDetail d in details) {
      d.doctorId = null;
      d.room = null;
    }
  }
}

/// "0012" a partir del folio entero (sin #).
String folioLabel(int id) => id.toString().padLeft(4, '0');

/// "Folio 0012": texto completo para mostrar al usuario.
String folioText(int id) => 'Folio ${folioLabel(id)}';

class Surgery {
  Surgery({
    required this.id,
    required this.doctorId,
    required this.start,
    required this.durationMin,
  });

  final String id;
  final String doctorId;
  final DateTime start;
  final int durationMin;

  DateTime get end => start.add(Duration(minutes: durationMin));
}

/// Horario APARTADO por Recepción (paciente que llegó sin cita, mostrador,
/// pendiente por teléfono...). Mientras exista, la app del cliente ya no ofrece
/// ese espacio. Con [doctorId] bloquea solo a ese médico; sin médico ocupa un
/// lugar (un consultorio) de la clínica.
class TimeBlock {
  TimeBlock({
    required this.id,
    required this.start,
    required this.durationMin,
    this.doctorId,
    this.reason = '',
  });

  final String id;
  final DateTime start;
  final int durationMin;
  final String? doctorId;
  final String reason;

  DateTime get end => start.add(Duration(minutes: durationMin));
}

// ======================= SERVICIO A DOMICILIO =======================

/// Origen de todas las rutas: Clínica Veterinaria Innis,
/// Calz. Mariano Balleza #3-A, Col. Mariano Balleza, C.P. 37803
/// (Dolores Hidalgo C.I.N., Gto.).
/// Coordenadas EXACTAS del local (pin de Google Maps 21.159356, -100.928450):
/// desde aquí salen la distancia, el tiempo y la ruta de Google Maps.
const String kClinicAddress = 'Calz. Mariano Balleza #3-A, Col. Mariano Balleza, C.P. 37803';
const String kClinicCity = 'Dolores Hidalgo, Gto.';
const double kClinicLatitude = 21.159356;
const double kClinicLongitude = -100.928450;

/// Ventana mínima que se bloquea al chofer por cada servicio a domicilio.
const int kMinDriverWindowMinutes = 60;

/// Ubicación simulada mientras no se integra geolocator
/// (aprox. Dolores Hidalgo, Gto.). Reemplazar por Geolocator.getCurrentPosition().
const double kMockLatitude = 21.1561;
const double kMockLongitude = -100.9347;

/// Tamaño de la transportadora que debe llevar el chofer.
enum CarrierSize { chica, mediana, grande, noRequiere }

extension CarrierSizeLabel on CarrierSize {
  String get label {
    if (this == CarrierSize.chica) return 'Chica';
    if (this == CarrierSize.mediana) return 'Mediana';
    if (this == CarrierSize.grande) return 'Grande';
    return 'No requiere';
  }

  /// Valor guardado en la base de datos (enum tamano_transportadora).
  String get dbValue {
    if (this == CarrierSize.noRequiere) return 'no_requiere';
    return name;
  }
}

/// Distancia (km) en línea recta entre dos coordenadas (fórmula de Haversine).
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const double r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final double dLat = rad(lat2 - lat1);
  final double dLng = rad(lng2 - lng1);
  final double h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

class Trip {
  const Trip({required this.distanceKm, required this.minutes, this.approximate = false});

  /// Estimación desde la clínica (Calz. Mariano Balleza #3-A) hasta el domicilio.
  /// La línea recta se multiplica por 1.35 (las calles no van en línea recta) y
  /// se calcula a 25 km/h promedio en ciudad, más 3 min de maniobras.
  factory Trip.fromClinicTo(double lat, double lng) {
    final double straight = haversineKm(kClinicLatitude, kClinicLongitude, lat, lng);
    final double road = math.max(0.5, straight * 1.35);
    final int minutes = (road / 25 * 60).round() + 3;
    return Trip(distanceKm: double.parse(road.toStringAsFixed(1)), minutes: minutes);
  }

  /// Sin coordenadas solo hay dirección escrita: se usa un promedio de la ciudad
  /// y se marca como aproximado.
  static const Trip unknown = Trip(distanceKm: 4.0, minutes: 15, approximate: true);

  final double distanceKm;
  final int minutes;

  /// true = no hay coordenadas; el valor es un promedio, no un cálculo real.
  final bool approximate;

  String get distanceLabel => '${approximate ? '~' : ''}${distanceKm.toStringAsFixed(1)} km';
  String get durationLabel => '${approximate ? '~' : ''}$minutes min';
}

/// Arma las URLs de Google Maps / Waze. Con coordenadas abre EXACTAMENTE ese
/// punto; sin ellas busca la dirección escrita agregando la ciudad.
class MapLinks {
  const MapLinks._();

  static String _dest(String addr, double? lat, double? lng) {
    if (lat != null && lng != null) return '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
    return Uri.encodeComponent('$addr, $kClinicCity');
  }

  /// Navegación (el origen es la ubicación actual del chofer).
  static String googleNavigate(String addr, double? lat, double? lng) =>
      'https://www.google.com/maps/dir/?api=1&destination=${_dest(addr, lat, lng)}&travelmode=driving';

  /// Ruta completa desde la clínica (para revisar distancia y tiempo reales).
  static String googleFromClinic(String addr, double? lat, double? lng) =>
      'https://www.google.com/maps/dir/?api=1'
      '&origin=$kClinicLatitude,$kClinicLongitude'
      '&destination=${_dest(addr, lat, lng)}&travelmode=driving';

  static String waze(String addr, double? lat, double? lng) {
    if (lat != null && lng != null) {
      return 'https://waze.com/ul?ll=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}&navigate=yes';
    }
    return 'https://waze.com/ul?q=${Uri.encodeComponent('$addr, $kClinicCity')}&navigate=yes';
  }
}

class HomeRequest {
  HomeRequest({
    required this.id,
    required this.appointmentId,
    required this.clientId,
    required this.petIds,
    required this.addr,
    required this.date,
    required this.timeMinutes,
    required this.notes,
    required this.reason,
    required this.returnHome,
    required this.trip,
    this.companionName = '',
    this.carrier = CarrierSize.mediana,
    this.status = HomeStatus.porAsignar,
    this.driverId,
    this.lat,
    this.lng,
  });

  final String id;

  /// Folio de la cita a la que pertenece este servicio.
  final int appointmentId;
  final String clientId;

  /// Mascotas que recoge el chofer (checkboxes en la pantalla del cliente).
  final List<String> petIds;
  String addr;

  /// Fecha y hora a la que el chofer pasa por las mascotas (se calcula a partir
  /// de la hora de la cita en la clínica y el tiempo del viaje).
  DateTime date;
  int timeMinutes;

  /// "Notas al chofer": referencias del domicilio e indicaciones.
  String notes;

  /// Resumen de los servicios (ej. "Vacunación, Desparasitación").
  String reason;

  /// ¿Requiere regreso a domicilio? (Sí / No)
  bool returnHome;

  /// ¿Quién acompaña / recibe? Nombre de la persona; vacío = "No requiere".
  String companionName;

  /// Tamaño de transportadora que lleva el chofer.
  CarrierSize carrier;
  Trip trip; // distancia y tiempo desde la clínica
  HomeStatus status;
  String? driverId;

  /// Coordenadas del domicilio (ubicación actual o pegadas de Google Maps).
  /// null = solo se capturó la dirección escrita.
  double? lat;
  double? lng;

  static const String serviceType = 'Recolección a domicilio';

  int get qty => petIds.length;
  bool get hasCoordinates => lat != null && lng != null;
  bool get hasCompanion => companionName.trim().isNotEmpty;
  String get companionLabel => hasCompanion ? companionName.trim() : 'No requiere';

  /// Google Maps SIEMPRE con origen en la clínica (21.159356, -100.928450) y
  /// destino en el domicilio del cliente (punto exacto o dirección escrita).
  String get googleMapsUrl => MapLinks.googleFromClinic(addr, lat, lng);

  /// Ruta desde la clínica hasta el domicilio.
  String get routeFromClinicUrl => MapLinks.googleFromClinic(addr, lat, lng);

  /// Waze con el punto exacto o la dirección escrita.
  String get wazeUrl => MapLinks.waze(addr, lat, lng);
}

/// Lo ÚNICO que el chofer puede leer de un servicio a domicilio. No incluye
/// teléfono ni correo del cliente (regla de privacidad: el chofer no contacta
/// al cliente; cualquier aviso pasa por Recepción). En la base de datos es la
/// vista `v_rutas_chofer`.
class DriverRouteView {
  const DriverRouteView({
    required this.requestId,
    required this.folio,
    required this.status,
    required this.petName,
    required this.petSpecies,
    required this.clientFirstName,
    required this.address,
    required this.date,
    required this.timeMinutes,
    required this.reason,
    required this.qty,
    required this.returnHome,
    required this.companionLabel,
    required this.carrier,
    required this.notes,
    required this.trip,
    required this.googleMapsUrl,
    required this.routeFromClinicUrl,
    required this.wazeUrl,
    required this.hasCoordinates,
    this.windowLabel = '',
  });

  /// Tiempo que el chofer queda ocupado: ida + servicio + regreso.
  final String windowLabel;

  final String requestId;

  /// Folio de la cita, ya con texto ("Folio 0012").
  final String folio;
  final HomeStatus status;

  /// Nombres de las mascotas que recoge ("Rocco y Mimi").
  final String petName;
  final String petSpecies;

  /// Solo el nombre de pila, para saber a quién buscar en la puerta.
  final String clientFirstName;
  final String address;
  final DateTime date;
  final int timeMinutes;
  final String reason;
  final int qty;
  final bool returnHome;

  /// Quién acompaña / recibe (o "No requiere").
  final String companionLabel;
  final CarrierSize carrier;
  final String notes;
  final Trip trip;
  final String googleMapsUrl;
  final String routeFromClinicUrl;
  final String wazeUrl;
  final bool hasCoordinates;
}

// ======================= MÉTRICAS DEL ADMINISTRADOR =======================

/// Números del día para la pestaña Dashboard (se calculan de los datos
/// existentes; en Supabase serán una vista/consulta).
class DashboardMetrics {
  const DashboardMetrics({
    required this.day,
    required this.totalAppointments,
    required this.pending,
    required this.confirmed,
    required this.rescheduled,
    required this.concluded,
    required this.cancelled,
    required this.newPatients,
    required this.expectedRevenue,
    required this.collectedRevenue,
    required this.homeServicesToday,
    required this.homeServicesActive,
    required this.petsCount,
    required this.bookedMinutes,
  });

  final DateTime day;
  final int totalAppointments;
  final int pending;
  final int confirmed;
  final int rescheduled;
  final int concluded;
  final int cancelled;
  final int newPatients;

  /// Ingreso esperado: citas del día no canceladas.
  final int expectedRevenue;

  /// Ingreso cobrado: solo citas concluidas.
  final int collectedRevenue;
  final int homeServicesToday;

  /// Servicios a domicilio que no han concluido (para saber cuántos hay en curso).
  final int homeServicesActive;

  /// Mascotas que se atienden ese día (citas no canceladas).
  final int petsCount;

  /// Minutos de atención reservados ese día (citas no canceladas).
  final int bookedMinutes;

  factory DashboardMetrics.compute({
    required DateTime day,
    required List<Appointment> appointments,
    required List<HomeRequest> homeRequests,
  }) {
    final List<Appointment> today =
        appointments.where((Appointment a) => sameDay(a.scheduledAt, day)).toList();
    int count(ApptStatus s) => today.where((Appointment a) => a.status == s).length;
    int sum(Iterable<Appointment> list) =>
        list.fold<int>(0, (int total, Appointment a) => total + a.totalPrice);
    final List<Appointment> live =
        today.where((Appointment a) => a.status != ApptStatus.cancelada).toList();
    final List<HomeRequest> homeToday =
        homeRequests.where((HomeRequest r) => sameDay(r.date, day)).toList();
    return DashboardMetrics(
      day: day,
      totalAppointments: today.length,
      pending: count(ApptStatus.pendiente),
      confirmed: count(ApptStatus.confirmada),
      rescheduled: count(ApptStatus.reprogramada),
      concluded: count(ApptStatus.concluida),
      cancelled: count(ApptStatus.cancelada),
      newPatients: today.where((Appointment a) => a.isNewPatient).length,
      expectedRevenue: sum(today.where((Appointment a) => a.status != ApptStatus.cancelada)),
      collectedRevenue: sum(today.where((Appointment a) => a.status == ApptStatus.concluida)),
      homeServicesToday: homeToday.length,
      homeServicesActive: homeRequests
          .where((HomeRequest r) => r.status.isOpen)
          .length,
      petsCount: live.fold<int>(0, (int total, Appointment a) => total + a.petIds.length),
      bookedMinutes: live.fold<int>(0, (int total, Appointment a) => total + a.totalMinutes),
    );
  }
}

// ======================= NOTIFICACIONES IN-APP =======================

/// Aviso dentro de la app (campana del cliente). Recepción los genera con los
/// botones "Enviar recordatorios de hoy / de mañana". Con Supabase será la tabla
/// `notificaciones` (y un push opcional).
class AppNotification {
  AppNotification({
    required this.id,
    required this.clientId,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.apptId,
  });

  final String id;
  final String clientId;
  final String title;
  final String body;
  final DateTime createdAt;
  bool read;

  /// true = ya se mostró como notificación nativa del sistema.
  bool pushed = false;

  /// Folio de la cita a la que se refiere (si aplica).
  final int? apptId;
}
