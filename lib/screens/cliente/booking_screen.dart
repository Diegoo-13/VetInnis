import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/doctor_widgets.dart';
import '../../widgets/home_widgets.dart';
import '../../widgets/vet_loading_skeleton.dart';

/// Duración mínima que se revisa al elegir horario, antes de saber los servicios.
const int _kFirstCheckMinutes = 30;

/// Agendar una cita en 3 pasos:
///   1. Médico (opcional), fecha y hora  ->  2. Mascotas y servicios  ->  3. Resumen.
/// Si el cliente elige médico, solo ve los horarios libres de ESE médico y un
/// aviso si ese día descansa o sale a comer. Sin preferencia, Recepción asigna.
/// En el paso 2 puede pedir la recolección a domicilio (con "Notas al chofer").
///
/// Con [rescheduleId] solo cambia la fecha/hora de una cita existente
/// (pasos: Fecha y hora -> Confirmar) y libera el horario anterior.
class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, this.petId, this.rescheduleId, this.startWithHome = false, this.doctorId});
  final String? petId;
  final int? rescheduleId;

  /// Médico preseleccionado (desde "Nuestros médicos").
  final String? doctorId;

  /// Abre el agendado con la recolección a domicilio ya activada.
  final bool startWithHome;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  int _step = 0;
  bool _done = false;
  DateTime? _date;
  int? _minutes;
  List<BookingItem> _items = <BookingItem>[];
  bool _complete = false;
  Appointment? _created;
  bool _submitting = false; // anti-spam: bloquea el botón mientras se envía
  late bool _home = widget.startWithHome;

  /// Médico que pidió el cliente (null = sin preferencia).
  late String? _doctorId = widget.doctorId;
  HomePickup? _homeData;

  bool get _isReschedule => widget.rescheduleId != null;
  int get _lastStep => _isReschedule ? 1 : 2;
  List<String> get _stepNames =>
      _isReschedule ? const ['Fecha y hora', 'Confirmar'] : const ['Médico, fecha y hora', 'Mascotas y servicios', 'Resumen'];

  Appointment? _appt(AppState state) =>
      _isReschedule ? state.appointmentById(widget.rescheduleId!) : null;

  int _totalMinutes(AppState state) {
    if (_isReschedule) return _appt(state)?.totalMinutes ?? _kFirstCheckMinutes;
    return _items.isEmpty ? _kFirstCheckMinutes : state.itemsMinutes(_items);
  }

  Doctor? _doctor(AppState state) => _isReschedule ? null : state.doctorById(_doctorId);

  /// ¿El horario elegido alcanza para [minutes]? Con médico se revisa SU agenda.
  bool _fits(AppState state, int minutes) {
    if (_date == null || _minutes == null) return false;
    final Doctor? d = _doctor(state);
    if (d != null) {
      final DateTime start = atMinutes(_date!, _minutes!);
      return start.isAfter(DateTime.now()) && state.doctorProblemAt(d, start, minutes) == null;
    }
    return state.slotAvailability(date: _date!, minutes: _minutes!, totalMinutes: minutes) == SlotState.ok;
  }

  /// Selector de médico (opcional) con su presentación y aviso del día.
  List<Widget> _doctorPicker(AppState state) {
    final List<Doctor> list = state.doctors.where((Doctor d) => d.schedule.isNotEmpty).toList();
    final Doctor? d = _doctor(state);
    final DateTime day = _date ?? state.today;
    return [
      const SectionLabel('Médico (opcional)'),
      AppDropdown<String>(
        label: '¿Con quién quieres tu cita?',
        value: list.any((Doctor x) => x.id == _doctorId) ? _doctorId! : '',
        items: <String>['', ...list.map((Doctor x) => x.id)],
        labelOf: (String id) {
          if (id.isEmpty) return 'Sin preferencia (el primero disponible)';
          final Doctor? x = state.doctorById(id);
          return x == null ? 'Médico' : '${x.name} · ${x.especialidad}';
        },
        onChanged: (String? v) => setState(() {
          _doctorId = (v == null || v.isEmpty) ? null : v;
          _minutes = null;
        }),
      ),
      if (d != null) ...[
        DoctorPresentationCard(doctor: d, state: state, day: day, showLiveStatus: false),
        AppBanner(
          icon: d.worksOn(day) ? Icons.schedule : Icons.event_busy,
          warn: !d.worksOn(day),
          text: state.doctorDayNote(d, day),
        ),
      ],
    ];
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _goTo(int step) => setState(() => _step = step);

  /// Envía la solicitud. El botón muestra un CircularProgressIndicator y queda
  /// bloqueado hasta que termina (así un doble toque no crea dos citas).
  Future<void> _confirm() async {
    if (_submitting) return;
    final AppState state = AppScope.of(context, listen: false);
    setState(() => _submitting = true);
    // Simula el viaje al servidor; con Supabase aquí va el await real.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (_isReschedule) {
      final String? err = state.rescheduleAppointment(widget.rescheduleId!, _date!, _minutes!);
      if (err != null) {
        toast(context, err);
        setState(() {
          _submitting = false;
          _minutes = null;
          _step = 0;
        });
        return;
      }
      setState(() {
        _submitting = false;
        _done = true;
      });
      return;
    }
    final BookingResult r = state.bookAppointment(
      items: _items,
      date: _date!,
      minutes: _minutes!,
      home: _home ? _homeData : null,
      preferredDoctorId: _doctorId,
    );
    if (r.error != null) {
      toast(context, r.error!);
      setState(() {
        _submitting = false;
        if (r.error!.contains('horario') || r.error!.contains('hora más tarde')) {
          _minutes = null;
          _step = 0;
        }
      });
      return;
    }
    setState(() {
      _submitting = false;
      _created = r.appointment;
      _done = true;
    });
  }

  // ---------------- Paso 1: fecha y hora ----------------

  Widget _stepIndicator() {
    final int n = _stepNames.length;
    return Row(
      children: [
        for (int i = 0; i < n; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i <= _step ? C.primary : C.line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          if (i < n - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }

  /// El cliente solo ve si hay lugar o no; nunca por qué (médicos, descansos,
  /// cirugías son información interna de la clínica).
  String _slotSub(SlotState s) {
    if (s == SlotState.ok) return 'Libre';
    if (s == SlotState.past) return 'Pasado';
    return 'No disponible';
  }

  List<Widget> _stepDateTime(BuildContext context) {
    final AppState state = AppScope.of(context);
    final int total = _totalMinutes(state);
    final List<Widget> cells = <Widget>[];
    int free = 0;
    final Doctor? doc = _doctor(state);
    if (_date != null && doc != null) {
      // Solo el turno de ESE médico; libre = sin cita, comida, cirugía ni bloqueo.
      final Shift? sh = doc.shiftOn(_date!);
      final List<int> ok = state.doctorFreeSlots(doc, _date!, total);
      if (sh != null) {
        for (int m = sh.start; m + 30 <= sh.end; m += 30) {
          final bool isFree = ok.contains(m);
          final bool lunch = sh.touchesBreak(m, m + 30);
          if (isFree) free++;
          cells.add(ChipSelect(
            label: minutesLabel(m),
            sub: isFree ? 'Libre' : (lunch ? 'Comida' : 'Ocupado'),
            subColor: isFree ? C.good : C.muted,
            selected: _minutes == m,
            disabled: !isFree,
            onTap: () => setState(() => _minutes = m),
          ));
        }
      }
    } else if (_date != null) {
      for (final int m in clinicSlotMinutes()) {
        final SlotState st = state.slotAvailability(
          date: _date!,
          minutes: m,
          totalMinutes: total,
          ignoreApptId: widget.rescheduleId,
        );
        final bool ok = st == SlotState.ok;
        if (ok) free++;
        cells.add(ChipSelect(
          label: minutesLabel(m),
          sub: _slotSub(st),
          subColor: ok ? C.good : C.muted,
          selected: _minutes == m,
          disabled: !ok,
          onTap: () => setState(() => _minutes = m),
        ));
      }
    }
    final SlotSuggestion? sug = (_date != null && free == 0 && doc == null)
        ? state.nextAvailable(totalMinutes: total, from: addDays(_date!, 1), ignoreApptId: widget.rescheduleId)
        : null;
    final Appointment? current = _appt(state);
    return [
      if (current != null)
        AppBanner(
          text: 'Tu cita actual: ${formatDateLong(current.scheduledAt)} · ${timeLabel(current.scheduledAt)}. '
              'Al reprogramar, ese horario queda libre.',
          icon: Icons.event_repeat,
        ),
      if (!_isReschedule) ..._doctorPicker(state),
      const SectionLabel('Fecha'),
      MonthCalendar(
        selected: _date,
        onPick: (DateTime d) => setState(() {
          _date = d;
          _minutes = null;
        }),
      ),
      if (_date != null) ...[
        const SectionLabel('Hora'),
        if (free == 0)
          AppBanner(
            warn: true,
            icon: Icons.event_busy,
            text: doc != null
                ? '${state.doctorDayNote(doc, _date!)} No tiene horarios libres ese día: elige otra fecha u otro médico.'
                : sug == null
                ? 'No hay horarios libres ese día. Elige otra fecha.'
                : 'No hay horarios libres ese día. El siguiente espacio es ${formatDateShort(sug.date)} a las ${minutesLabel(sug.minutes)}.',
          ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.7,
          children: cells,
        ),
        if (!_isReschedule)
          const Text('Al elegir tus servicios confirmamos que el horario alcance para toda la visita.',
              style: TextStyle(fontSize: 11.5, color: C.muted)),
      ],
    ];
  }

  // ---------------- Paso 2: mascotas y servicios ----------------

  List<Widget> _stepPets(BuildContext context) {
    final AppState state = AppScope.of(context);
    final int minutes = state.itemsMinutes(_items);
    final bool fitsNow = _items.isEmpty || _date == null || _minutes == null || _fits(state, minutes);
    return [
      AppCard(
        child: Row(
          children: [
            const Icon(Icons.event, color: C.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${formatDateLong(_date!)} · ${minutesLabel(_minutes!)}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            GestureDetector(
              onTap: () => _goTo(0),
              child: const Text('Cambiar',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.primaryDark)),
            ),
          ],
        ),
      ),
      PetServicesPicker(
        pets: state.clientPets,
        services: state.services,
        initialPetId: widget.petId,
        onChanged: (List<BookingItem> items, bool complete) => setState(() {
          _items = items;
          _complete = complete;
        }),
      ),
      if (_items.isNotEmpty) TotalsCard(price: state.itemsPrice(_items), minutes: minutes),
      AppCard(
        child: Row(
          children: [
            const Icon(Icons.local_shipping_outlined, color: C.primary, size: 22),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Recolección a domicilio',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  Text('Un chofer recoge a tus mascotas y las lleva a la clínica',
                      style: TextStyle(fontSize: 11.5, color: C.muted)),
                ],
              ),
            ),
            Switch(value: _home, activeColor: C.primary, onChanged: (bool v) => setState(() => _home = v)),
          ],
        ),
      ),
      if (_home)
        HomePickupForm(
          initial: _homeData,
          onChanged: (HomePickup h) => setState(() => _homeData = h),
        ),
      if (_home && _homeData != null && (_homeData!.address.trim().isEmpty || _homeData!.carrier == null))
        const AppBanner(
          icon: Icons.info_outline,
          text: 'Para continuar escribe tu dirección y elige el tamaño de transportadora.',
        ),
      if (!fitsNow)
        AppBanner(
          warn: true,
          icon: Icons.schedule,
          text: 'Con ${TotalsCard.durationLabel(minutes)} de atención este horario no alcanza'
              '${_doctor(state) == null ? '' : ' en la agenda de ${_doctor(state)!.name}'}. '
              'Elige otro horario o quita algún servicio.',
        ),
    ];
  }

  // ---------------- Paso 3: resumen ----------------

  List<Widget> _stepSummary(BuildContext context) {
    final AppState state = AppScope.of(context);
    final Appointment? current = _appt(state);
    final List<Widget> lines = <Widget>[];

    void addLines(List<AppointmentDetail> details) {
      for (final String petId in <String>{for (final AppointmentDetail d in details) d.petId}) {
        lines.add(Text(state.petName(petId), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)));
        for (final AppointmentDetail d in details.where((AppointmentDetail x) => x.petId == petId)) {
          lines.add(Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Expanded(child: Text(state.serviceLabel(d.serviceId), style: const TextStyle(fontSize: 13))),
                Text('${money(d.price)} · ${d.minutes} min', style: const TextStyle(fontSize: 12, color: C.muted)),
              ],
            ),
          ));
        }
        lines.add(const SizedBox(height: 10));
      }
    }

    int price;
    int minutes;
    if (current != null) {
      addLines(current.sortedDetails);
      price = current.totalPrice;
      minutes = current.totalMinutes;
    } else {
      final List<AppointmentDetail> preview = <AppointmentDetail>[];
      for (final BookingItem it in _items) {
        for (final String sid in it.serviceIds) {
          final Service? s = state.serviceById(sid);
          if (s == null) continue;
          preview.add(AppointmentDetail.fromService(id: 'preview', petId: it.petId, service: s));
        }
      }
      addLines(preview);
      price = state.itemsPrice(_items);
      minutes = state.itemsMinutes(_items);
    }

    return [
      AppCard(
        child: InfoList([
          InfoItem('Fecha', formatDateLong(_date!)),
          InfoItem('Hora', '${minutesLabel(_minutes!)} – ${minutesLabel(_minutes! + minutes)}'),
          if (!_isReschedule)
            InfoItem('Médico', _doctor(state)?.name ?? 'Sin preferencia (lo asigna Recepción)'),
          if (current != null)
            InfoItem('Antes', '${formatDateShort(current.scheduledAt)} · ${timeLabel(current.scheduledAt)}'),
        ]),
      ),
      AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lines)),
      TotalsCard(price: price, minutes: minutes),
      if (!_isReschedule && _home && _homeData != null)
        AppCard(
          child: InfoList([
            const InfoItem('Recolección', 'A domicilio'),
            InfoItem('Dirección', _homeData!.address.trim()),
            InfoItem('Transportadora', _homeData!.carrier?.label ?? 'Sin elegir'),
            InfoItem('Regreso a domicilio', _homeData!.returnHome ? 'Sí' : 'No'),
            InfoItem('Acompaña / recibe',
                _homeData!.companionName.trim().isEmpty ? 'No requiere' : _homeData!.companionName.trim()),
            InfoItem(
              'Distancia desde la clínica',
              () {
                final Trip t = state.tripFor(_homeData!.lat, _homeData!.lng);
                return '${t.distanceLabel} · ${t.durationLabel}';
              }(),
            ),
            if (_homeData!.notes.trim().isNotEmpty) InfoItem('Notas al chofer', _homeData!.notes.trim()),
          ]),
        ),
      AppBanner(
        text: _isReschedule
            ? 'Tu cita pasará a "Reprogramada" y Recepción volverá a confirmarla.'
            : (_doctor(state) == null
                ? 'Recepción revisará tu solicitud, asignará médico y consultorio y te confirmará la cita.'
                : 'Recepción confirmará tu cita con ${_doctor(state)!.name} y te asignará consultorio.'),
        icon: Icons.info_outline,
      ),
      const AppBanner(text: kPaymentNotice, icon: Icons.storefront_outlined),
    ];
  }

  Widget _success(BuildContext context) {
    final AppState state = AppScope.of(context);
    final Appointment? a = _isReschedule ? state.appointmentById(widget.rescheduleId!) : _created;
    return DetailScaffold(
      title: _isReschedule ? 'Cita reprogramada' : 'Solicitud enviada',
      showBack: false,
      bottom: AppButton('Listo', onPressed: () => Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst)),
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: C.goodSoft, shape: BoxShape.circle),
            child: const Icon(Icons.check, size: 38, color: C.good),
          ),
        ),
        Text(
          _isReschedule ? '¡Tu cita fue reprogramada!' : '¡Recibimos tu solicitud!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink),
        ),
        if (a != null) Center(child: FolioBadge(a.folio, large: true)),
        const Text(
          'Guarda tu folio: con él Recepción encuentra tu cita al instante.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: C.inkSoft),
        ),
        if (a != null)
          AppCard(
            child: InfoList([
              InfoItem('Mascotas', state.petsLabel(a)),
              InfoItem('Servicios', state.servicesLabel(a)),
              InfoItem('Fecha', formatDateLong(a.scheduledAt)),
              InfoItem('Hora', '${timeLabel(a.scheduledAt)} – ${timeLabel(a.end)}'),
              InfoItem('Costo total', money(a.totalPrice)),
              InfoItem('Estado', a.status.label),
              if (a.isHome) const InfoItem('Recolección', 'A domicilio'),
            ]),
          ),
        const AppBanner(
          text: 'Recepción te confirmará la cita. $kReminderNotice',
          icon: Icons.chat_bubble_outline,
        ),
        const AppBanner(text: kPaymentNotice, icon: Icons.storefront_outlined),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return _success(context);
    final AppState state = AppScope.of(context);

    bool canContinue;
    String label = 'Continuar';
    List<Widget> body;
    if (_step == 0) {
      canContinue = _date != null && _minutes != null;
      body = _stepDateTime(context);
    } else if (_step == 1 && !_isReschedule) {
      final bool fits = _items.isNotEmpty && _fits(state, state.itemsMinutes(_items));
      final bool homeOk = !_home ||
          (_homeData != null && _homeData!.address.trim().isNotEmpty && _homeData!.carrier != null);
      canContinue = _complete && fits && homeOk;
      body = _stepPets(context);
    } else {
      canContinue = true;
      label = _isReschedule ? 'Confirmar nuevo horario' : 'Enviar solicitud de cita';
      body = _stepSummary(context);
    }

    return DetailScaffold(
      title: _isReschedule ? 'Reprogramar cita' : 'Agendar cita',
      subtitle: 'Paso ${_step + 1} de ${_stepNames.length} · ${_stepNames[_step]}',
      onBack: _back,
      bottom: AppButton(
        _submitting ? 'Enviando…' : label,
        loading: _submitting,
        onPressed: canContinue && !_submitting
            ? () {
                if (_step < _lastStep) {
                  setState(() => _step++);
                } else {
                  _confirm();
                }
              }
            : null,
      ),
      children: [
        _stepIndicator(),
        // Carga ligera mientras se envía la solicitud (sin archivos pesados).
        if (_submitting) ...const <Widget>[VetLoadingSkeleton.card(), VetLoadingSkeleton(lines: 2)],
        ...body,
      ],
    );
  }
}
