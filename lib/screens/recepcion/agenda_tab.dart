import 'dart:async';

import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/client_search_field.dart';
import '../../widgets/clinic_sheets.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';
import '../../widgets/doctor_widgets.dart';
import '../../widgets/pet_avatar.dart';
import '../../widgets/pet_form_widgets.dart';
import '../../widgets/reminder_buttons.dart';
import 'appt_detail_screen.dart';

/// Retraso de la búsqueda mientras se escribe (simula una consulta al servidor
/// y evita recalcular en cada tecla).
const Duration _kSearchDebounce = Duration(milliseconds: 350);

class RecepAgendaTab extends StatefulWidget {
  const RecepAgendaTab({super.key});

  @override
  State<RecepAgendaTab> createState() => _RecepAgendaTabState();
}

class _RecepAgendaTabState extends State<RecepAgendaTab> {
  DateTime? _day;
  String? _room;
  ApptMode _mode = ApptMode.todas;
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _shift(int delta) {
    // La clínica abre todos los días: se avanza día por día.
    setState(() => _day = addDays(_day!, delta));
  }

  /// Búsqueda universal con debounce: cliente, teléfono o nombre de mascota.
  void _onSearchChanged(String text) {
    _debounce?.cancel();
    if (text.trim().isEmpty) {
      setState(() {
        _query = '';
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(_kSearchDebounce, () {
      if (!mounted) return;
      setState(() {
        _query = text;
        _searching = false;
      });
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      _query = '';
      _searching = false;
    });
  }

  void _openAppt(BuildContext context, int id) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RecepApptDetailScreen(apptId: id)));
  }

  Widget _apptCard(BuildContext context, AppState state, Appointment a, {bool showDate = false}) {
    final Pet? pet = state.petById(a.petIds.isEmpty ? '' : a.petIds.first);
    final bool conflict = state.hasConflict(a);
    final bool unassigned = a.isActive && !a.isFullyAssigned;
    return AppCard(
      borderColor: conflict ? C.bad : null,
      onTap: () => _openAppt(context, a.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showDate)
                  Text(formatDateShort(a.scheduledAt), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: C.muted)),
                Text(timeLabel(a.scheduledAt), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.primaryDark)),
                Text('${a.totalMinutes} min', style: const TextStyle(fontSize: 10.5, color: C.muted)),
                const SizedBox(height: 2),
                Text('Folio ${a.folio}',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: C.inkSoft)),
              ],
            ),
          ),
          PetAvatar.of(pet, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${state.petsLabel(a)} · ${state.servicesLabel(a)}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text('${state.clientName(a.clientId)} · ${money(a.totalPrice)}',
                    style: const TextStyle(fontSize: 11.5, color: C.muted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Pill(a.status.label, kind: apptPillKind(a.status)),
                    if (unassigned) const Pill('Por asignar', kind: PillKind.warn),
                    if (conflict) const Pill('Conflicto', kind: PillKind.bad),
                    if (a.isHome) const Pill('A domicilio', kind: PillKind.info),
                    Pill(a.channel.label, kind: PillKind.neutral),
                    if (a.hasPendingProposal) const Pill('Propuesta enviada', kind: PillKind.info),
                    if (a.isActive && a.proposalAnswer == ProposalAnswer.rechazada)
                      const Pill('Rechazó propuesta', kind: PillKind.bad),
                    if (state.doctorDiffersFromPreferred(a)) const Pill('Otro médico', kind: PillKind.warn),
                    if (a.checkedIn && a.isActive) const Pill('En sala', kind: PillKind.good),
                    if (a.isNewPatient) const Pill('Paciente nuevo', kind: PillKind.info),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _surgeryCard(AppState state, Surgery s) {
    return AppCard(
      color: C.warnSoft,
      borderColor: C.warn,
      child: Row(
        children: [
          const Icon(Icons.healing, color: C.warn),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cirugía · ${state.doctorName(s.doctorId)}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                Text('${timeLabel(s.start)} – ${timeLabel(s.end)}', style: const TextStyle(fontSize: 12, color: C.inkSoft)),
              ],
            ),
          ),
          IconBtn(icon: Icons.close, color: C.bad, tooltip: 'Quitar bloqueo', onTap: () => state.removeSurgery(s.id)),
        ],
      ),
    );
  }

  Widget _blockCard(AppState state, TimeBlock b) {
    return AppCard(
      color: C.surface2,
      child: Row(
        children: [
          const Icon(Icons.block, color: C.inkSoft),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Apartado · ${b.reason}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                Text(
                  '${timeLabel(b.start)} – ${timeLabel(b.end)} · '
                  '${b.doctorId == null ? 'Ocupa un consultorio' : state.doctorName(b.doctorId)}',
                  style: const TextStyle(fontSize: 12, color: C.inkSoft),
                ),
              ],
            ),
          ),
          IconBtn(icon: Icons.close, color: C.bad, tooltip: 'Liberar horario', onTap: () => state.removeBlock(b.id)),
        ],
      ),
    );
  }

  // ---------------- Resultados de la búsqueda ----------------

  Widget _clientCard(BuildContext context, AppState state, Client c, DateTime day) {
    final List<Pet> pets = state.petsOfClient(c.id);
    final String? phone = state.clientPhoneForReception(c.id);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          Row(
            children: [
              UserAvatar(initials: c.initials, bytes: c.photoBytes, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    Text('${phone ?? ''} · ${c.email}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  ],
                ),
              ),
            ],
          ),
          if (pets.isNotEmpty)
            Text('Mascotas: ${pets.map((Pet p) => '${p.name} (${p.species}, ${p.breed})').join(', ')}',
                style: const TextStyle(fontSize: 12, color: C.inkSoft)),
          if (phone != null) ContactButtons(phone: phone, message: ContactMessages.generalToClient(c.firstName)),
          AppButton('Nueva cita para ${c.firstName}',
              icon: Icons.add, small: true,
              onPressed: () => showAppSheet<void>(context, ManualApptSheet(day: day, clientId: c.id))),
        ], 10),
      ),
    );
  }

  List<Widget> _searchResults(BuildContext context, AppState state, DateTime day) {
    if (_searching) {
      return const [
        AppCard(
          child: Row(
            children: [
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)),
              SizedBox(width: 12),
              Text('Buscando…', style: TextStyle(fontSize: 13, color: C.inkSoft)),
            ],
          ),
        ),
      ];
    }
    final SearchResults r = state.search(_query, mode: _mode);
    if (r.isEmpty) {
      return const [
        EmptyState(
          icon: Icons.search_off,
          title: 'Sin resultados',
          message: 'Revisa el folio (ej. 0012), el nombre, el teléfono o el nombre de la mascota.',
        ),
      ];
    }
    return [
      if (r.clients.isNotEmpty) SectionLabel('Clientes (${r.clients.length})'),
      for (final Client c in r.clients) _clientCard(context, state, c, day),
      if (r.appointments.isNotEmpty) SectionLabel('Citas (${r.appointments.length})'),
      for (final Appointment a in r.appointments) _apptCard(context, state, a, showDate: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    _day ??= state.firstOpenDate;
    final DateTime day = _day!;
    final bool searchMode = _search.text.trim().isNotEmpty;
    final List<Appointment> appts = state.agendaFor(day, room: _room, mode: _mode);
    final List<Surgery> surgeries = state.surgeriesOn(day);
    final List<TimeBlock> blocks = state.blocksOn(day);
    final int rejected = state.proposalAnswers.length;
    final int conflicts = state.conflictCountOn(day);

    return TabPage(
      header: RootBar(
        tag: 'Recepción',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBtn(icon: Icons.notifications_active_outlined, tooltip: 'Urgencias', onTap: () => showUrgenciasSheet(context)),
            const SizedBox(width: 8),
            IconBtn(
              icon: Icons.add,
              tooltip: 'Nueva cita',
              onTap: () => showAppSheet<void>(context, ManualApptSheet(day: day)),
            ),
          ],
        ),
      ),
      children: [
        AppField(
          label: '',
          controller: _search,
          hint: 'Buscar por folio, cliente, teléfono o mascota',
          prefixIcon: Icons.search,
          onChanged: _onSearchChanged,
        ),
        _modeChips(),
        if (searchMode) ...[
          Row(
            children: [
              Expanded(
                child: Text(_searching ? 'Buscando…' : 'Resultados para "${_query.trim()}"',
                    style: const TextStyle(fontSize: 12, color: C.muted)),
              ),
              GestureDetector(
                onTap: _clearSearch,
                child: const Text('Limpiar',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.primaryDark)),
              ),
            ],
          ),
          ..._searchResults(context, state, day),
        ] else ...[
          Row(
            children: [
              IconBtn(icon: Icons.chevron_left, onTap: () => _shift(-1)),
              Expanded(
                child: Column(
                  children: [
                    Text(formatDateLong(day), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(
                        sameDay(day, state.today)
                            ? 'Hoy · ${appts.length} cita${appts.length == 1 ? '' : 's'}'
                            : '${appts.length} cita${appts.length == 1 ? '' : 's'}',
                        style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  ],
                ),
              ),
              IconBtn(icon: Icons.chevron_right, onTap: () => _shift(1)),
            ],
          ),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _roomChip('Todos', null),
                for (final String r in kRooms) _roomChip(r, r),
              ],
            ),
          ),
          if (conflicts > 0)
            AppBanner(
              warn: true,
              icon: Icons.warning_amber_rounded,
              bold: '$conflicts cita${conflicts == 1 ? '' : 's'} en conflicto.',
              text: 'Abre las marcadas para reasignar médico o consultorio.',
            ),
          if (rejected > 0)
            AppBanner(
              warn: true,
              icon: Icons.phone_callback_outlined,
              bold: '$rejected cliente${rejected == 1 ? '' : 's'} rechazó el horario propuesto.',
              text: 'Búscalos con la etiqueta "Rechazó propuesta" y llámales.',
            ),
          for (final Surgery s in surgeries) _surgeryCard(state, s),
          for (final TimeBlock b in blocks) _blockCard(state, b),
          if (appts.isEmpty)
            const EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Sin citas con este filtro',
              message: 'Cambia el día, el consultorio o el filtro (En Clínica / A Domicilio / En sala) para ver más.',
            ),
          for (final Appointment a in appts) _apptCard(context, state, a),
          const ReminderBroadcastButtons(),
          AppButton('Apartar horario (paciente sin cita)',
              icon: Icons.block, kind: BtnKind.ghost, onPressed: () => showAppSheet<void>(context, _BlockSheet(day: day))),
          AppButton('Registrar cirugía',
              icon: Icons.healing, kind: BtnKind.ghost, onPressed: () => showAppSheet<void>(context, _SurgerySheet(day: day))),
        ],
      ],
    );
  }

  /// Filtros de tipo de cita: Todas | En Clínica | A Domicilio | En sala.
  Widget _modeChips() {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final ApptMode m in ApptMode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(m.label),
                selected: _mode == m,
                selectedColor: C.primary,
                backgroundColor: Colors.white,
                side: BorderSide(color: _mode == m ? C.primary : C.line),
                labelStyle: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700, color: _mode == m ? Colors.white : C.inkSoft),
                showCheckmark: false,
                onSelected: (_) => setState(() => _mode = m),
              ),
            ),
        ],
      ),
    );
  }

  Widget _roomChip(String label, String? value) {
    final bool sel = _room == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _room = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? C.primary : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? C.primary : C.line),
          ),
          child: Text(label,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : C.inkSoft)),
        ),
      ),
    );
  }
}

// ======================= HOJA: CITA MANUAL =======================

/// Nueva cita tomada por Recepción, en este orden:
///  1. Canal: Presencial (mostrador) o Digital (teléfono / WhatsApp).
///  2. Paciente existente (cliente + mascotas + servicios) o paciente nuevo.
///  3. Fecha.
///  4. MÉDICO: se muestra su presentación (especialidad, qué hace, turno y
///     comida de ese día). Solo se puede elegir a quien tiene turno.
///  5. HORARIOS: solo los huecos libres de ESE médico para toda la visita, así
///     nunca hay empalme con otra cita, su comida o una cirugía.
/// Sin médico elegido se conserva el modo anterior (asignación automática).
class ManualApptSheet extends StatefulWidget {
  const ManualApptSheet({super.key, required this.day, this.clientId, this.doctorId});
  final DateTime day;
  final String? clientId;

  /// Médico preseleccionado (desde Recepción > Médicos).
  final String? doctorId;

  @override
  State<ManualApptSheet> createState() => _ManualApptSheetState();
}

class _ManualApptSheetState extends State<ManualApptSheet> {
  int _mode = 0; // 0 = paciente existente, 1 = nuevo
  BookingChannel _channel = BookingChannel.presencial;
  Client? _client;
  List<BookingItem> _items = <BookingItem>[];
  bool _complete = false;
  int? _minutes;
  late DateTime _date = widget.day;
  late String? _doctorId = widget.doctorId;

  // Paciente nuevo
  String _species = 'Perro';
  String _breed = '';
  DateTime? _birth;
  final Set<String> _newServices = <String>{};
  final TextEditingController _cName = TextEditingController();
  final TextEditingController _cEmail = TextEditingController();
  final TextEditingController _cPhone = TextEditingController();
  final TextEditingController _pName = TextEditingController();
  final TextEditingController _pColor = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.clientId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _client = AppScope.of(context, listen: false).clientById(widget.clientId!));
      });
    }
  }

  @override
  void dispose() {
    _cName.dispose();
    _cEmail.dispose();
    _cPhone.dispose();
    _pName.dispose();
    _pColor.dispose();
    super.dispose();
  }

  void _save(AppState state) {
    if (_doctorId == null) {
      toast(context, 'Elige al médico');
      return;
    }
    if (_minutes == null) {
      toast(context, 'Elige un horario libre del médico');
      return;
    }
    String clientId;
    List<BookingItem> items;
    bool isNew = false;
    if (_mode == 0) {
      if (_client == null) {
        toast(context, 'Elige al cliente');
        return;
      }
      if (!_complete || _items.isEmpty) {
        toast(context, 'Elige mascota y al menos un servicio');
        return;
      }
      clientId = _client!.id;
      items = _items;
    } else {
      if (_newServices.isEmpty) {
        toast(context, 'Marca al menos un servicio');
        return;
      }
      // Se revisa el empalme ANTES de dar de alta al paciente nuevo.
      final Doctor? d = state.doctorById(_doctorId);
      final int need = state.itemsMinutes(<BookingItem>[BookingItem(petId: '', serviceIds: _newServices.toList())]);
      final String? problem = d == null ? 'Elige al médico' : state.doctorProblemAt(d, atMinutes(_date, _minutes!), need);
      if (problem != null) {
        toast(context, problem);
        return;
      }
      final PatientResult p = state.registerNewPatient(
        clientName: _cName.text,
        email: _cEmail.text,
        phone: _cPhone.text,
        petName: _pName.text,
        species: _species,
        breed: _breed,
        color: _pColor.text,
        birthDate: _birth,
      );
      if (p.error != null) {
        toast(context, p.error!);
        return;
      }
      clientId = p.client!.id;
      items = <BookingItem>[BookingItem(petId: p.pet!.id, serviceIds: _newServices.toList())];
      isNew = true;
    }
    final BookingResult r = state.createAppointmentByReception(
      clientId: clientId,
      items: items,
      date: _date,
      minutes: _minutes!,
      isNewPatient: isNew,
      doctorId: _doctorId,
      channel: _channel,
    );
    if (r.error != null) {
      toast(context, r.error!);
      return;
    }
    final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    msg.hideCurrentSnackBar();
    String text;
    if (r.conflict) {
      text = 'Cita registrada con conflicto: revísala en la agenda';
    } else if (r.assigned) {
      text = 'Cita confirmada con ${state.doctorName(_doctorId)} · ${_channel.label}';
    } else {
      text = 'Cita registrada con ${state.doctorName(_doctorId)}: falta asignar consultorio';
    }
    msg.showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _existing(AppState state) {
    final List<Pet> pets = _client == null ? <Pet>[] : state.petsOfClient(_client!.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        ClientSearchField(
          selected: _client,
          onSelected: (Client? c) => setState(() {
            _client = c;
            _items = <BookingItem>[];
            _complete = false;
            _minutes = null;
          }),
        ),
        if (_client != null)
          PetServicesPicker(
            key: ValueKey<String>(_client!.id),
            pets: pets,
            services: state.services,
            onChanged: (List<BookingItem> items, bool complete) => setState(() {
              _items = items;
              _complete = complete;
              _minutes = null; // cambió la duración: se vuelve a elegir hora
            }),
          ),
      ], 12),
    );
  }

  Widget _newPatient(AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        const SectionLabel('Cliente (todo obligatorio)'),
        AppField(label: 'Nombre completo', controller: _cName),
        AppField(label: 'Correo', controller: _cEmail, keyboardType: TextInputType.emailAddress),
        AppField(label: 'Teléfono (10 dígitos)', controller: _cPhone, keyboardType: TextInputType.phone),
        const SectionLabel('Mascota (todo obligatorio)'),
        AppField(label: 'Nombre', controller: _pName),
        AppDropdown<String>(
          label: 'Especie',
          value: _species,
          items: kSpecies,
          labelOf: (String s) => s,
          onChanged: (String? v) => setState(() {
            if (v != null && v != _species) _breed = '';
            _species = v ?? _species;
          }),
        ),
        BreedPicker(
          key: ValueKey<String>('recep-breed-$_species'),
          species: _species,
          label: 'Raza',
          onChanged: (String b) => _breed = b,
        ),
        AppField(label: 'Color', controller: _pColor),
        DatePickerField(
          label: 'Fecha de nacimiento',
          icon: Icons.cake_outlined,
          value: _birth,
          helper: _birth == null ? null : 'Edad: ${ageLabelFor(_birth!)}',
          onPicked: (DateTime d) => setState(() => _birth = d),
        ),
        const SectionLabel('Servicios'),
        for (final Service s in state.services)
          CheckboxListTile(
            value: _newServices.contains(s.id),
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeColor: C.primary,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(s.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            secondary: ServicePrice(s, suffix: ' · ${s.minutes == 0 ? 'variable' : '${s.minutes} min'}'),
            onChanged: (bool? v) => setState(() {
              if (v == true) {
                _newServices.add(s.id);
              } else {
                _newServices.remove(s.id);
              }
              _minutes = null;
            }),
          ),
      ], 12),
    );
  }

  /// Paso 4: presentación de los médicos con turno ese día.
  List<Widget> _doctorStep(AppState state, int minutes) {
    final List<Doctor> working = state.doctorsWorkingOn(_date);
    return <Widget>[
      const SectionLabel('Médico'),
      if (working.isEmpty)
        const AppBanner(warn: true, icon: Icons.event_busy, text: 'Ningún médico tiene turno ese día. Elige otra fecha.'),
      for (final Doctor d in working)
        DoctorPresentationCard(
          doctor: d,
          state: state,
          day: _date,
          selected: d.id == _doctorId,
          freeSlots: minutes > 0 ? state.doctorFreeSlots(d, _date, minutes).length : null,
          onTap: () => setState(() {
            _doctorId = d.id;
            _minutes = null;
          }),
        ),
    ];
  }

  /// Paso 5: horarios libres del médico elegido (sin empalmes).
  List<Widget> _slotStep(AppState state, Doctor d, int minutes) {
    if (minutes <= 0) {
      return const <Widget>[
        Text('Elige mascota y servicios para calcular los horarios libres.',
            style: TextStyle(fontSize: 12, color: C.muted)),
      ];
    }
    final List<int> free = state.doctorFreeSlots(d, _date, minutes);
    if (_minutes != null && !free.contains(_minutes)) _minutes = null;
    return <Widget>[
      SectionLabel('Horarios libres de ${d.name} · visita de $minutes min'),
      if (free.isEmpty)
        AppBanner(
          warn: true,
          icon: Icons.event_busy,
          text: '${d.name} no tiene espacio para $minutes min ese día '
              '(turno ${d.hoursOn(_date)}${d.shiftOn(_date)?.hasBreak == true ? ', comida ${d.shiftOn(_date)!.breakLabel}' : ''}). '
              'Elige otro médico u otra fecha.',
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final int m in free)
              ChoiceChip(
                label: Text(minutesLabel(m)),
                selected: _minutes == m,
                selectedColor: C.primary,
                backgroundColor: Colors.white,
                side: BorderSide(color: _minutes == m ? C.primary : C.line),
                labelStyle: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700, color: _minutes == m ? Colors.white : C.inkSoft),
                showCheckmark: false,
                onSelected: (_) => setState(() => _minutes = m),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final List<BookingItem> totalsItems = _mode == 0
        ? _items
        : <BookingItem>[BookingItem(petId: '', serviceIds: _newServices.toList())];
    final int price = state.itemsPrice(totalsItems);
    final int minutes = state.itemsMinutes(totalsItems);
    final Doctor? doctor = state.doctorById(_doctorId);
    final bool doctorWorks = doctor != null && doctor.worksOn(_date);
    return SheetBody(
      title: 'Nueva cita',
      subtitle: 'Elige el canal, el paciente, el médico y por último un horario libre de ese médico.',
      children: [
        const SectionLabel('Canal de la cita'),
        AppSegmented(
          options: const ['Presencial', 'Digital'],
          index: _channel == BookingChannel.presencial ? 0 : 1,
          onChanged: (int i) =>
              setState(() => _channel = i == 0 ? BookingChannel.presencial : BookingChannel.digital),
        ),
        Text(_channel.longLabel, style: const TextStyle(fontSize: 11.5, color: C.muted)),
        AppSegmented(
          options: const ['Paciente existente', 'Paciente nuevo'],
          index: _mode,
          onChanged: (int i) => setState(() {
            _mode = i;
            _minutes = null;
          }),
        ),
        if (_mode == 0) _existing(state) else _newPatient(state),
        DatePickerField(
          label: 'Fecha de la cita',
          icon: Icons.calendar_today,
          value: _date,
          firstDate: state.today,
          lastDate: addDays(state.today, 180),
          onPicked: (DateTime d) => setState(() {
            _date = d;
            _minutes = null;
          }),
        ),
        ..._doctorStep(state, minutes),
        if (doctor != null && doctorWorks) ..._slotStep(state, doctor, minutes),
        if (doctor != null && !doctorWorks)
          AppBanner(warn: true, icon: Icons.event_busy, text: '${doctor.name} descansa ese día. Elige otro médico.'),
        if (minutes > 0) TotalsCard(price: price, minutes: minutes),
        AppButton('Guardar cita', onPressed: () => _save(state)),
      ],
    );
  }
}

// ======================= HOJA: CIRUGÍA =======================

class _SurgerySheet extends StatefulWidget {
  const _SurgerySheet({required this.day});
  final DateTime day;

  @override
  State<_SurgerySheet> createState() => _SurgerySheetState();
}

class _SurgerySheetState extends State<_SurgerySheet> {
  Doctor? _doctor;
  int _start = 600;
  int _end = 660;

  /// Horas posibles de inicio (8:00 am – 8:30 pm) y de fin (hasta 9:00 pm).
  List<int> get _startOptions => clinicSlotMinutes();
  List<int> get _endOptions => <int>[
        for (int m = _start + 30; m <= kClinicCloseH * 60; m += 30) m,
      ];

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    if (!_endOptions.contains(_end)) _end = _endOptions.first;
    final String? problem = _doctor == null ? null : state.surgeryProblem(_doctor!.id, widget.day, _start, _end);
    final List<Appointment> affected = (_doctor == null || problem != null)
        ? <Appointment>[]
        : state.surgeryAffected(_doctor!.id, widget.day, _start, _end - _start);
    final List<Surgery> doctorSurgeries = _doctor == null
        ? <Surgery>[]
        : state.surgeriesOn(widget.day).where((Surgery s) => s.doctorId == _doctor!.id).toList();
    return SheetBody(
      title: 'Registrar cirugía',
      subtitle: '${formatDateLong(widget.day)}. Durante el rango inicio–fin el médico queda bloqueado: '
          'no se le puede asignar otra cirugía ni citas normales.',
      children: [
        AppDropdown<Doctor>(
          label: 'Médico',
          value: _doctor,
          hint: 'Elige al médico',
          items: state.doctors,
          labelOf: (Doctor d) => d.name,
          onChanged: (Doctor? d) => setState(() => _doctor = d),
        ),
        if (doctorSurgeries.isNotEmpty)
          Text(
            'Cirugías de ${_doctor!.name} ese día: '
            '${doctorSurgeries.map((Surgery s) => '${timeLabel(s.start)}–${timeLabel(s.end)}').join(', ')}',
            style: const TextStyle(fontSize: 12, color: C.inkSoft),
          ),
        Row(
          children: [
            Expanded(
              child: AppDropdown<int>(
                label: 'Inicio',
                value: _start,
                items: _startOptions,
                labelOf: (int m) => minutesLabel(m),
                onChanged: (int? m) => setState(() {
                  _start = m ?? _start;
                  if (_end <= _start) _end = _start + 60 <= kClinicCloseH * 60 ? _start + 60 : _start + 30;
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppDropdown<int>(
                label: 'Fin',
                value: _end,
                items: _endOptions,
                labelOf: (int m) => minutesLabel(m),
                onChanged: (int? m) => setState(() => _end = m ?? _end),
              ),
            ),
          ],
        ),
        Text('Duración: ${_end - _start} min', style: const TextStyle(fontSize: 12, color: C.muted)),
        if (problem != null) AppBanner(warn: true, icon: Icons.block, text: problem),
        if (affected.isNotEmpty)
          AppBanner(
            warn: true,
            icon: Icons.warning_amber_rounded,
            bold: 'Se cancelarán ${affected.length} cita${affected.length == 1 ? '' : 's'}:',
            text: affected.map((Appointment a) => '${state.petsLabel(a)} (${timeLabel(a.scheduledAt)})').join(', '),
          ),
        AppButton('Registrar cirugía', onPressed: (_doctor == null || problem != null)
            ? null
            : () {
                final SurgeryResult r = state.registerSurgery(_doctor!.id, widget.day, _start, _end);
                if (r.error != null) {
                  toast(context, r.error!);
                  return;
                }
                final int n = r.cancelled;
                final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
                Navigator.pop(context);
                msg.hideCurrentSnackBar();
                msg.showSnackBar(SnackBar(
                  content: Text(n == 0 ? 'Cirugía registrada' : 'Cirugía registrada · $n cita${n == 1 ? '' : 's'} cancelada${n == 1 ? '' : 's'}'),
                ));
              }),
      ],
    );
  }
}

// ======================= HOJA: APARTAR HORARIO =======================

/// Recepción aparta un horario para alguien que llegó SIN CITA (o una llamada
/// en curso). Al guardarlo, la app del cliente deja de ofrecer ese espacio al
/// instante, así nadie más lo agenda al mismo tiempo.
class _BlockSheet extends StatefulWidget {
  const _BlockSheet({required this.day});
  final DateTime day;

  @override
  State<_BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<_BlockSheet> {
  String _doctorId = '';
  int? _start;
  int _duration = 30;
  final TextEditingController _reason = TextEditingController(text: 'Paciente sin cita');

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final List<Doctor> working = state.doctorsWorkingOn(widget.day);
    if (_doctorId.isNotEmpty && !working.any((Doctor d) => d.id == _doctorId)) _doctorId = '';
    // Solo los bloques realmente disponibles: dentro del turno real del médico
    // (o de la clínica, sin médico), sin horas pasadas, comida, cirugías ni
    // citas ya ocupadas.
    final List<int> starts = state.blockStartOptions(widget.day, _doctorId.isEmpty ? null : _doctorId, _duration);
    if (_start == null || !starts.contains(_start)) {
      _start = starts.isEmpty ? null : starts.first;
    }
    return SheetBody(
      title: 'Apartar horario',
      subtitle: '${formatDateLong(widget.day)}. Mientras esté apartado, ese espacio ya no aparece libre en la app '
          'del cliente. Puedes liberarlo con la X en la agenda.',
      children: [
        AppDropdown<String>(
          label: 'Médico (opcional)',
          value: _doctorId,
          items: <String>['', ...working.map((Doctor d) => d.id)],
          labelOf: (String id) => id.isEmpty ? 'Sin médico (ocupa un consultorio)' : state.doctorName(id),
          onChanged: (String? v) => setState(() {
            _doctorId = v ?? '';
            _start = null; // se recalcula con el turno del nuevo médico
          }),
        ),
        Row(
          children: [
            Expanded(
              child: AppDropdown<int>(
                label: 'Desde',
                value: _start,
                items: starts,
                labelOf: minutesLabel,
                onChanged: (int? m) => setState(() => _start = m ?? _start),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppDropdown<int>(
                label: 'Duración',
                value: _duration,
                items: const <int>[30, 60, 90, 120],
                labelOf: (int m) => '$m min',
                onChanged: (int? m) => setState(() {
                  _duration = m ?? _duration;
                  _start = null; // se recalcula: la duración cambia qué cabe
                }),
              ),
            ),
          ],
        ),
        if (starts.isEmpty)
          AppBanner(
            warn: true,
            icon: Icons.event_busy,
            text: _doctorId.isEmpty
                ? 'No hay horarios libres ese día para $_duration min.'
                : '${state.doctorName(_doctorId)} no tiene horarios libres ese día para $_duration min.',
          ),
        AppField(label: 'Motivo', controller: _reason),
        AppButton('Apartar', icon: Icons.block, onPressed: _start == null ? null : () {
          final int start = _start!;
          final String? err = state.blockSlot(
            widget.day,
            start,
            start + _duration,
            doctorId: _doctorId.isEmpty ? null : _doctorId,
            reason: _reason.text,
          );
          if (err != null) {
            toast(context, err);
            return;
          }
          final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
          Navigator.pop(context);
          msg.showSnackBar(const SnackBar(content: Text('Horario apartado: ya no aparece libre en la app')));
        }),
      ],
    );
  }
}
