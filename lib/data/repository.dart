import 'package:flutter/material.dart';

import '../models/models.dart';
import '../utils/formatters.dart';
import 'supabase_config.dart';

/// Capa de datos (patrón Repository). Hoy guarda todo en memoria con datos de
/// ejemplo (ver [useMockData] en supabase_config.dart); el día que se conecte
/// Supabase solo hay que cambiar esta clase.
class Repository {
  /// Con [useMockData] en `true` (por defecto) carga los datos de ejemplo. En
  /// `false` arranca vacío: listo para que una capa de Supabase lo llene.
  Repository.seed(DateTime now) {
    if (useMockData) _seed(now);
  }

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

  // Datos reales de la Clínica Veterinaria Innis. Se guardan con formato
  // visible; ContactLauncher deja solo los dígitos:
  //   Llamar / Urgencias -> tel:4186904279
  //   WhatsApp           -> https://wa.me/524181518499
  ClinicInfo clinic = ClinicInfo(
    phone: '(418) 690 4279',
    whatsapp: '+52 418 151 8499',
    email: 'innisvet@gmail.com',
    address: kClinicAddress,
  );

  /// Folio de cita autoincremental (SERIAL en PostgreSQL): 1, 2, 3...
  int _apptSeq = 0;
  int nextApptId() => ++_apptSeq;

  int _seq = 0;
  String newId(String prefix) {
    _seq++;
    return '$prefix${DateTime.now().millisecondsSinceEpoch % 100000}_$_seq';
  }

  Service serviceById(String id) => services.firstWhere((s) => s.id == id);

  Client? clientById(String id) {
    for (final Client c in clients) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _seed(DateTime now) {
    final DateTime today = dateOnly(now);
    final DateTime tomorrow = addDays(today, 1);

    // Fecha de nacimiento aproximada: "hace N años y M meses".
    DateTime born(int years, [int months = 0]) =>
        DateTime(today.year - years, today.month - months, today.day > 28 ? 28 : today.day);

    // Todos los dueños son clientes (los de mostrador también), con correo y teléfono.
    clients.addAll(<Client>[
      Client(id: 'cli1', name: 'Mariana López', email: 'mariana.lopez@correo.com', phone: '477 123 4567', password: 'Cliente123'),
      Client(id: 'ext-laura', name: 'Laura Díaz', email: 'laura.diaz@correo.com', phone: '477 100 2001'),
      Client(id: 'ext-jorge', name: 'Jorge Ramos', email: 'jorge.ramos@correo.com', phone: '477 100 2002'),
      Client(id: 'ext-luis', name: 'Luis Cano', email: 'luis.cano@correo.com', phone: '477 100 2003'),
      Client(id: 'ext-ana', name: 'Ana Torres', email: 'ana.torres@correo.com', phone: '477 100 2004'),
      Client(id: 'ext-carlos', name: 'Carlos Reyes', email: 'carlos.reyes@correo.com', phone: '477 100 2005'),
      Client(id: 'ext-pedro', name: 'Pedro Mena', email: 'pedro.mena@correo.com', phone: '477 555 0188'),
    ]);

    // Cuentas de demostración (la contraseña la ve la pantalla de acceso).
    staff.addAll(<AppUser>[
      AppUser(
        id: 'adm1',
        role: Role.admin,
        name: 'Diego',
        email: 'admin@vetinnis.example',
        phone: '418 690 4279',
        password: 'Admin1234',
      ),
      AppUser(
        id: 'rec1',
        role: Role.recepcion,
        name: 'Paola Ramírez',
        email: 'recepcion@vetinnis.example',
        phone: '418 690 4279',
        password: 'Recepcion1',
      ),
    ]);

    Pet pet(String id, String name, String species, String breed, String color, DateTime birth, String ownerId) {
      return Pet(
        id: id,
        name: name,
        species: species,
        category: categoryForSpecies(species),
        breed: breed,
        color: color,
        birthDate: birth,
        ownerId: ownerId,
      );
    }

    pets.addAll(<Pet>[
      pet('rocco', 'Rocco', 'Perro', 'Golden Retriever', 'Dorado', born(3), 'cli1'),
      pet('mimi', 'Mimi', 'Gato', 'Siamés', 'Crema y café', born(1, 2), 'cli1'),
      pet('p1010', 'Manchas', 'Perro', 'Criollo', 'Blanco con negro', born(4), 'ext-laura'),
      pet('p1011', 'Toby', 'Perro', 'Schnauzer', 'Gris', born(5), 'ext-jorge'),
      pet('p1012', 'Firulais', 'Perro', 'Mestizo', 'Café', born(6), 'ext-luis'),
      pet('p1013', 'Nube', 'Gato', 'Persa', 'Blanco', born(2), 'ext-ana'),
      pet('p1014', 'Canela', 'Perro', 'Labrador', 'Miel', born(3), 'ext-carlos'),
      // Segundo "Rocco": recepción los distingue por raza o dueño.
      pet('p1040', 'Rocco', 'Perro', 'Bóxer', 'Atigrado', born(4), 'ext-pedro'),
    ]);

    // Médicos de la clínica con el HORARIO SEMANAL de la hoja de turnos
    // (octubre 2026). Cada día puede ser distinto; la hora de comida (celdas
    // naranjas / grises / verdes de la hoja) bloquea citas y la guardia nocturna
    // termina a las 8:00 am del día siguiente. Especialidad, cédula, presentación
    // y horario se ajustan desde Administrador > Personal.
    int h(int hour, [int minute = 0]) => hour * 60 + minute;
    Shift t(int s, int e, [int? bs, int? be]) => Shift(s, e, breakStart: bs, breakEnd: be);
    const String esp = 'Médico veterinario';
    // Horarios y cédulas reales de la Clínica Veterinaria Innis (hoja de
    // turnos y banners oficiales de cada médico). Donde el banner no trae
    // cédula impresa se deja vacía ('') a propósito: nunca se inventa un
    // número; el Admin la captura cuando el médico la registre. Las fotos
    // (assets/doctors/<id>.jpg) vienen de los mismos banners, recortadas en
    // cuadrado y empacadas en la app: no dependen de internet.
    doctors.addAll(<Doctor>[
      Doctor(
        id: 'rebeca', name: 'Dra. Rebeca', especialidad: esp, cedula: '11781672',
        bio: 'Consulta general de perros y gatos, vacunación y medicina preventiva.',
        photoAsset: 'assets/doctors/rebeca.jpg',
        schedule: <int, Shift>{
          1: t(h(8), h(17, 30), h(14), h(15)),
          2: t(h(8), h(19), h(14), h(16)),
          3: t(h(9), h(20), h(15), h(17)),
          4: t(h(8), h(19), h(15), h(17)),
          5: t(h(10), h(20), h(15), h(16)),
        },
      ),
      Doctor(
        id: 'fer', name: 'Dr. Fer', especialidad: esp, cedula: '13096756',
        bio: 'Consulta general, seguimiento de pacientes y retiro de puntos.',
        photoAsset: 'assets/doctors/fer.jpg',
        schedule: <int, Shift>{
          1: t(h(9), h(19), h(14), h(15)),
          2: t(h(11), h(20), h(15), h(16)),
          4: t(h(9), h(18), h(14), h(15)),
          5: t(h(9), h(19), h(14), h(15)),
          6: t(h(9), h(17), h(14), h(15)),
          7: t(h(9), h(17), h(13), h(14)),
        },
      ),
      Doctor(
        id: 'ricardo', name: 'Dr. Ricardo', especialidad: esp, cedula: '13103144',
        bio: 'Grandes especies, perros y gatos; anestesiología y medicina interna felina.',
        photoAsset: 'assets/doctors/ricardo.jpg',
        schedule: <int, Shift>{
          1: t(h(9), h(20), h(14), h(15)),
          2: t(h(9), h(20), h(13), h(15)),
          5: t(h(9), h(20), h(14), h(16)),
          6: t(h(8), h(18), h(13), h(14)),
          7: t(h(9), h(17), h(13), h(14)),
        },
      ),
      Doctor(
        id: 'nataly', name: 'Dra. Nataly', especialidad: esp, cedula: '15304977',
        bio: 'Consulta general, desparasitación y control de cachorros y gatitos.',
        photoAsset: 'assets/doctors/nataly.jpg',
        schedule: <int, Shift>{
          1: t(h(9), h(20), h(14), h(15)),
          2: t(h(9), h(19), h(14), h(15)),
          3: t(h(10), h(20), h(14), h(16)),
          4: t(h(9), h(19), h(15), h(16)),
        },
        guards: <int, int>{6: h(23)},
      ),
      Doctor(
        id: 'leslie', name: 'Dra. Leslie', especialidad: esp, cedula: '',
        bio: 'Consulta general y atención de urgencias en el turno de noche.',
        photoAsset: 'assets/doctors/leslie.jpg',
        schedule: <int, Shift>{
          1: t(h(12), h(22), h(16), h(17)),
          4: t(h(9), h(19), h(14), h(15)),
          6: t(h(9), h(20), h(14), h(15)),
          7: t(h(13), h(22), h(17), h(18)),
        },
        guards: <int, int>{1: h(22)},
      ),
      Doctor(
        id: 'andrea', name: 'Dra. Andrea', especialidad: esp, cedula: '',
        bio: 'Consulta general, hospitalización y cuidado de pacientes internados.',
        photoAsset: 'assets/doctors/andrea.jpg',
        schedule: <int, Shift>{
          2: t(h(9), h(20), h(14), h(16)),
          3: t(h(12), h(22), h(16), h(17)),
          7: t(h(8), h(16), h(12), h(13)),
        },
        guards: <int, int>{3: h(23), 7: h(22)},
      ),
      Doctor(
        id: 'alma', name: 'Dra. Alma', especialidad: 'Atención en perros y gatos', cedula: '15136208',
        bio: 'Consulta general, especies exóticas y medicina preventiva.',
        photoAsset: 'assets/doctors/alma.jpg',
        schedule: <int, Shift>{
          2: t(h(12), h(22), h(17), h(18)),
          4: t(h(9), h(19), h(14), h(16)),
          5: t(h(8), h(19), h(14), h(15)),
          6: t(h(9), h(18), h(13), h(14)),
        },
        guards: <int, int>{2: h(23)},
      ),
      Doctor(
        id: 'wences', name: 'Dr. Wences', especialidad: esp, cedula: '',
        bio: 'Consulta general, grandes especies y atención de urgencias.',
        photoAsset: 'assets/doctors/wences.jpg',
        schedule: <int, Shift>{
          3: t(h(8), h(18), h(13), h(14)),
          4: t(h(12), h(22), h(16), h(17)),
          6: t(h(13), h(22), h(17), h(18)),
          7: t(h(10), h(18), h(14), h(15)),
        },
        guards: <int, int>{4: h(23)},
      ),
      Doctor(
        id: 'karen', name: 'Dra. Karen', especialidad: 'Atención en perros y gatos', cedula: '13794824',
        bio: 'Consulta general, limpieza dental y vacunación.',
        photoAsset: 'assets/doctors/karen.jpg',
        schedule: <int, Shift>{
          3: t(h(9), h(19), h(14), h(16)),
          4: t(h(9), h(19), h(14), h(16)),
          5: t(h(9), h(19), h(14), h(16)),
          6: t(h(9), h(19), h(14), h(15)),
          7: t(h(9), h(17), h(13), h(14)),
        },
      ),
      Doctor(
        id: 'cristina', name: 'MVZ. Esp. Cristina Guerrero',
        especialidad: 'Perros y gatos · Oftalmología y Anestesia',
        cedula: '8124114', cedulaEspecialidad: '10153475',
        bio: 'Especialista en oftalmología y anestesia; atiende por interconsulta. '
            'Horario ajustable desde Administrador.',
        photoAsset: 'assets/doctors/cristina.jpg',
        schedule: <int, Shift>{
          2: t(h(10), h(17), h(13), h(14)),
          4: t(h(10), h(17), h(13), h(14)),
        },
      ),
    ]);

    // Precios de ejemplo (no son los reales de la clínica).
    services.addAll(<Service>[
      Service(id: 'consulta', label: 'Consulta general', icon: Icons.medical_services_outlined, minutes: 30, price: 350, room: 'Consultorio 4'),
      Service(id: 'visita', label: 'Visita', icon: Icons.person_outline, minutes: 20, price: 200, room: 'Consultorio 4'),
      Service(id: 'puntos', label: 'Retiro de puntos', icon: Icons.content_cut, minutes: 15, price: 150, room: 'Consultorio 4'),
      Service(id: 'vacuna', label: 'Vacunación', icon: Icons.medication_outlined, minutes: 20, price: 280),
      Service(id: 'despara', label: 'Desparasitación', icon: Icons.shield_outlined, minutes: 15, price: 180),
      Service(id: 'rayosx', label: 'Rayos X', icon: Icons.photo_camera_outlined, minutes: 20, price: 450),
      Service(id: 'cirugia', label: 'Cirugía', icon: Icons.healing, minutes: 90, price: 2500),
      Service(id: 'hosp', label: 'Hospitalización', icon: Icons.bed_outlined, minutes: 0, price: 600),
      Service(id: 'limpieza', label: 'Limpieza dental', icon: Icons.cleaning_services_outlined, minutes: 45, price: 900),
    ]);

    drivers.addAll(<Driver>[
      Driver(
          id: 'drv1',
          name: 'Ricardo Peña',
          email: 'ricardo.pena@vetinnis.example',
          vehicle: 'Tsuru blanco',
          plates: 'ABC-123-A',
          phone: '477 200 3001',
          password: 'Chofer1234'),
      Driver(
          id: 'drv2',
          name: 'Lupita Sánchez',
          email: 'lupita.sanchez@vetinnis.example',
          vehicle: 'Nissan NP300 gris',
          plates: 'XYZ-456-B',
          phone: '477 200 3002',
          password: 'Chofer1234'),
    ]);

    // Cita de ejemplo. [items] = (mascota, servicio, médico?, consultorio?); si no
    // traen médico/consultorio, la cita queda "por asignar" para Recepción.
    // El folio se genera solo (1, 2, 3...), igual que un SERIAL de PostgreSQL.
    Appointment appt(
      String clientId,
      DateTime day,
      int h,
      int m,
      List<List<String?>> items, {
      ApptStatus status = ApptStatus.confirmada,
      bool checkedIn = false,
      bool isNew = false,
      int requestedDaysAgo = 3,
      DateTime? rescheduledFrom,
      String? homeRequestId,
    }) {
      final int id = nextApptId();
      final List<AppointmentDetail> details = <AppointmentDetail>[];
      for (int i = 0; i < items.length; i++) {
        final Service s = serviceById(items[i][1]!);
        details.add(AppointmentDetail(
          id: 'a$id-d${i + 1}',
          petId: items[i][0]!,
          serviceId: s.id,
          price: s.finalPrice(),
          minutes: s.effectiveMinutes,
          order: i,
          doctorId: items[i].length > 2 ? items[i][2] : null,
          room: items[i].length > 3 ? items[i][3] : null,
        ));
      }
      return Appointment(
        id: id,
        clientId: clientId,
        requestedAt: addDays(day, -requestedDaysAgo),
        scheduledAt: DateTime(day.year, day.month, day.day, h, m),
        details: details,
        status: status,
        checkedIn: checkedIn,
        isNewPatient: isNew,
        rescheduledFrom: rescheduledFrom,
        homeRequestId: homeRequestId,
      );
    }

    appointments.addAll(<Appointment>[
      // Historial del cliente (Folio 0001).
      appt('cli1', addDays(today, -35), 12, 0, [['rocco', 'despara', 'nataly', 'Consultorio 3']], status: ApptStatus.concluida),
      // Agenda de hoy (las dos de las 11:00 con la Dra. Ibarra se empalman a
      // propósito para demostrar la detección de conflictos).
      appt('ext-laura', today, 9, 0, [['p1010', 'consulta', 'rebeca', 'Consultorio 4']]),
      appt('ext-jorge', today, 9, 30, [['p1011', 'despara', 'ricardo', 'Consultorio 2']], checkedIn: true),
      appt('cli1', today, 11, 0, [['rocco', 'vacuna', 'rebeca', 'Consultorio 2']]),
      appt('ext-luis', today, 11, 0, [['p1012', 'cirugia', 'rebeca', 'Consultorio 2']]),
      appt('cli1', today, 12, 0, [['mimi', 'limpieza']], status: ApptStatus.pendiente),
      appt('ext-ana', today, 13, 0, [['p1013', 'consulta', 'ricardo', 'Consultorio 4']]),
      appt('ext-pedro', today, 14, 0, [['p1040', 'consulta', 'ricardo', 'Consultorio 4']], isNew: true),
      // Citas de mañana (alimentan los recordatorios de Recepción).
      // UNA cita (un solo folio) con DOS mascotas; Recepción las rota de consultorio.
      appt('cli1', tomorrow, 10, 0, [
        ['rocco', 'vacuna', 'rebeca', 'Consultorio 2'],
        ['rocco', 'despara', 'rebeca', 'Consultorio 2'],
        ['mimi', 'vacuna', 'nataly', 'Consultorio 3'],
      ]),
      appt('ext-carlos', tomorrow, 9, 30, [['p1014', 'consulta', 'ricardo', 'Consultorio 4']]),
      appt('ext-ana', tomorrow, 13, 0, [['p1013', 'consulta']],
          status: ApptStatus.reprogramada, rescheduledFrom: addDays(tomorrow, -1)),
      // Citas a domicilio: el chofer recoge a la mascota y la lleva a la clínica.
      appt('cli1', tomorrow, 13, 30, [['rocco', 'consulta', 'ricardo', 'Consultorio 4']], homeRequestId: 'h1'),
      appt('cli1', tomorrow, 16, 30, [['mimi', 'vacuna']], status: ApptStatus.pendiente, homeRequestId: 'h2'),
      // Otra cita futura del cliente.
      appt('cli1', addDays(today, 5), 9, 30, [['mimi', 'consulta']], status: ApptStatus.pendiente),
    ]);

    int folioOfHome(String homeId) =>
        appointments.firstWhere((Appointment a) => a.homeRequestId == homeId).id;

    homeRequests.addAll(<HomeRequest>[
      HomeRequest(
        id: 'h1', appointmentId: folioOfHome('h1'), clientId: 'cli1', petIds: <String>['rocco'],
        addr: 'Av. Hidalgo 214, Centro',
        date: tomorrow, timeMinutes: 750, notes: 'Rocco se pone nervioso con ruidos fuertes.',
        reason: 'Consulta general', returnHome: true, companionName: 'Mariana',
        carrier: CarrierSize.grande,
        trip: Trip.fromClinicTo(21.1569, -100.9321),
        status: HomeStatus.asignado, driverId: 'drv1', lat: 21.1569, lng: -100.9321,
      ),
      HomeRequest(
        id: 'h2', appointmentId: folioOfHome('h2'), clientId: 'cli1', petIds: <String>['mimi'],
        addr: 'Calle Reforma 88',
        date: tomorrow, timeMinutes: 960, notes: 'Portón azul, tocar timbre.',
        reason: 'Vacunación', returnHome: false,
        carrier: CarrierSize.chica,
        trip: Trip.unknown,
      ),
    ]);
  }
}
