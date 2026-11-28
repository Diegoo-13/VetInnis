import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';
import '../../widgets/pet_avatar.dart';

/// Detalle de una cita para Recepción (maestro-detalle).
///  - Maestro: cliente, fechas, estado, total de costo y de tiempo.
///  - Detalle: cada mascota + servicio con su médico y consultorio asignados.
///    El cliente NO ve el médico ni el consultorio: solo Recepción los asigna.
class RecepApptDetailScreen extends StatelessWidget {
  const RecepApptDetailScreen({super.key, required this.apptId});
  final int apptId;

  String _contactMessage(AppState state, Appointment a) {
    final String first = state.clientById(a.clientId)?.firstName ?? '';
    final String pets = state.petsLabel(a);
    if (a.status == ApptStatus.reprogramada) {
      return ContactMessages.apptRescheduled(clientFirstName: first, when: a.scheduledAt, pets: pets);
    }
    if (a.status == ApptStatus.confirmada) {
      return ContactMessages.apptConfirmed(clientFirstName: first, when: a.scheduledAt, pets: pets);
    }
    if (a.status == ApptStatus.pendiente) {
      return ContactMessages.apptReminder(clientFirstName: first, when: a.scheduledAt, pets: pets);
    }
    return ContactMessages.generalToClient(first);
  }

  void _confirmCancel(BuildContext context, Appointment a) {
    final AppState state = AppScope.of(context, listen: false);
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: '¿Cancelar esta cita?',
          subtitle: 'Es un estado final: el horario, los médicos y los consultorios quedan libres de inmediato.',
          children: [
            AppButton('Sí, cancelar', kind: BtnKind.danger, onPressed: () {
              final String? err = state.cancelAppointment(a.id);
              Navigator.pop(ctx);
              toast(context, err ?? 'Cita cancelada');
            }),
            AppButton('Volver', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  void _reschedule(BuildContext context, Appointment a) {
    final AppState state = AppScope.of(context, listen: false);
    showAppSheet<void>(
      context,
      _RescheduleSheet(
        apptId: a.id,
        onDone: (String message) => toast(context, message),
        state: state,
      ),
    );
  }

  Widget _detailCard(BuildContext context, AppState state, Appointment a, AppointmentDetail det, bool open) {
    final Pet? pet = state.petById(det.petId);
    final List<Doctor> freeDoctors = open ? state.availableDoctorsFor(a, det) : const <Doctor>[];
    final Doctor? assigned = state.doctorById(det.doctorId);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          Row(
            children: [
              PetAvatar.of(pet, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${pet?.name ?? 'Mascota'} · ${state.serviceLabel(det.serviceId)}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    Text(
                      '${timeLabel(a.detailStart(det))} – ${timeLabel(a.detailEnd(det))} · ${TotalsCard.durationLabel(det.minutes)}'
                      '${pet == null ? '' : ' · ${pet.breed}'}',
                      style: const TextStyle(fontSize: 11.5, color: C.muted),
                    ),
                  ],
                ),
              ),
              Text(money(det.price), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
            ],
          ),
          if (open) ...[
            AppDropdown<Doctor>(
              label: 'Médico (solo disponibles en ese horario)',
              hint: freeDoctors.isEmpty ? 'No hay médicos disponibles a esa hora' : 'Sin asignar',
              // Si el médico asignado dejó de estar disponible no aparece en la
              // lista: el campo queda vacío para que Recepción elija otro.
              value: assigned != null && freeDoctors.contains(assigned) ? assigned : null,
              items: freeDoctors,
              labelOf: (Doctor d) => '${d.name} · ${d.especialidad}',
              onChanged: (Doctor? d) {
                if (d == null) return;
                final String? err = state.assignDetail(a.id, det.id, doctorId: d.id);
                if (err != null) toast(context, err);
              },
            ),
            if (assigned != null && !freeDoctors.contains(assigned))
              Text(
                '${assigned.name} ya no está disponible en este horario. Elige otro médico.',
                style: const TextStyle(fontSize: 11.5, color: C.bad, fontWeight: FontWeight.w600),
              ),
            AppDropdown<String>(
              label: 'Consultorio',
              hint: 'Sin asignar',
              value: det.room,
              items: kRooms,
              labelOf: (String r) => r,
              onChanged: (String? r) {
                if (r == null) return;
                final String? err = state.assignDetail(a.id, det.id, room: r);
                if (err != null) toast(context, err);
              },
            ),
          ] else
            InfoList([
              InfoItem('Médico', state.doctorName(det.doctorId)),
              InfoItem('Consultorio', det.room ?? 'Sin asignar'),
            ]),
        ], 10),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final Appointment? a = state.appointmentById(apptId);
    if (a == null) {
      return const DetailScaffold(title: 'Cita', children: [Text('La cita ya no existe.')]);
    }
    final Client? client = state.clientById(a.clientId);
    // El teléfono solo llega si el rol es Recepción.
    final String? phone = state.clientPhoneForReception(a.clientId);
    final HomeRequest? home = state.homeRequestOf(a);
    final List<String> reasons = state.conflictReasons(a);
    final bool open = !a.isFinal;
    final bool needsAssign = open && !a.isFullyAssigned;

    return DetailScaffold(
      title: 'Detalle de cita',
      subtitle: 'Folio ${a.folio} · ${formatDateLong(a.scheduledAt)} · ${timeLabel(a.scheduledAt)}',
      bottom: AppButton('Salir a la agenda', kind: BtnKind.ghost, onPressed: () => Navigator.of(context).pop()),
      children: [
        if (reasons.isNotEmpty)
          AppBanner(
            warn: true,
            icon: Icons.warning_amber_rounded,
            bold: 'Conflicto de horario.',
            text: reasons.join(' '),
          ),
        if (needsAssign)
          const AppBanner(
            warn: true,
            icon: Icons.assignment_ind_outlined,
            bold: 'Falta asignar.',
            text: 'Elige médico y consultorio en cada servicio, o usa "Asignar automáticamente".',
          ),
        if (a.preferredDoctorId != null)
          AppBanner(
            warn: state.doctorDiffersFromPreferred(a),
            icon: Icons.favorite_border,
            bold: 'El cliente pidió con ${state.doctorName(a.preferredDoctorId)}.',
            text: state.doctorDiffersFromPreferred(a)
                ? 'Se asignó a otro médico y ya se le avisó. Si no le parece, propón otro horario con su médico.'
                : 'Respeta su elección; si no hay espacio, usa "Proponer otro horario".',
          ),
        if (a.hasPendingProposal)
          AppBanner(
            icon: Icons.schedule_send,
            bold: 'Propuesta enviada:',
            text: '${formatDateShort(a.proposedAt!)} · ${timeLabel(a.proposedAt!)}'
                '${a.proposedDoctorId == null ? '' : ' con ${state.doctorName(a.proposedDoctorId)}'}. '
                'Esperando respuesta del cliente.',
          ),
        if (a.isActive && a.proposalAnswer == ProposalAnswer.rechazada)
          const AppBanner(
            warn: true,
            icon: Icons.phone_callback_outlined,
            bold: 'El cliente rechazó el horario propuesto.',
            text: 'Llámale para acordar otro o propón uno nuevo.',
          ),
        if (a.proposalAnswer == ProposalAnswer.aceptada)
          const AppBanner(icon: Icons.thumb_up_alt_outlined, text: 'El cliente aceptó el horario propuesto.'),
        if (a.autoConcluded)
          const AppBanner(icon: Icons.task_alt, text: 'Concluida automáticamente al terminar su horario.'),
        // ---------- Cliente ----------
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: spaced([
              Row(
                children: [
                  InitialsAvatar(client?.initials ?? '?', size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(client?.name ?? 'Cliente', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        Text(phone ?? '', style: const TextStyle(fontSize: 12, color: C.muted)),
                      ],
                    ),
                  ),
                  if (a.isNewPatient) const Pill('Paciente nuevo', kind: PillKind.info),
                ],
              ),
              if (phone != null && phone.isNotEmpty) ContactButtons(phone: phone, message: _contactMessage(state, a)),
            ], 10),
          ),
        ),
        // ---------- Maestro ----------
        AppCard(
          child: InfoList([
            InfoItem('Folio', a.folio),
            InfoItem('Estado', a.status.label),
            InfoItem('Tipo', a.isHome ? 'A domicilio' : 'En clínica'),
            InfoItem('Canal', a.channel.longLabel),
            InfoItem('Médico que pidió', a.preferredDoctorId == null ? 'Sin preferencia' : state.doctorName(a.preferredDoctorId)),
            InfoItem('Fecha de la cita', formatDateLong(a.scheduledAt)),
            InfoItem('Horario', '${timeLabel(a.scheduledAt)} – ${timeLabel(a.end)}'),
            if (a.rescheduledFrom != null) InfoItem('Fecha anterior', formatDateShort(a.rescheduledFrom!)),
            InfoItem('Duración total', TotalsCard.durationLabel(a.totalMinutes)),
            InfoItem('Costo total', money(a.totalPrice)),
            InfoItem('Solicitada el', formatDateShort(a.requestedAt)),
            InfoItem('Llegada', a.checkedIn ? 'En sala' : 'Sin registrar'),
          ]),
        ),
        if (home != null)
          AppCard(
            child: InfoList([
              InfoItem('Recolección', home.status.label),
              InfoItem('Chofer', state.driverName(home.driverId)),
              InfoItem('Pasa por las mascotas', '${formatDateShort(home.date)} · ${minutesLabel(home.timeMinutes)}'),
              InfoItem('Dirección', home.addr),
              if (home.notes.isNotEmpty) InfoItem('Notas al chofer', home.notes),
            ]),
          ),
        // ---------- Detalle ----------
        const SectionLabel('Mascotas y servicios'),
        for (final AppointmentDetail det in a.sortedDetails) _detailCard(context, state, a, det, open),
        // ---------- Acciones ----------
        if (open) ...[
          AppButton('Asignar automáticamente', icon: Icons.auto_fix_high, kind: BtnKind.ghost, onPressed: () {
            final String? err = state.autoAssignAppointment(a.id);
            toast(context, err ?? 'Médicos y consultorios asignados');
          }),
          if (a.status != ApptStatus.confirmada)
            AppButton('Confirmar cita', icon: Icons.check, kind: BtnKind.success, onPressed: () {
              final String? err = state.confirmAppointment(a.id);
              toast(context, err ?? 'Cita confirmada');
            }),
          AppButton(a.checkedIn ? 'Quitar llegada' : 'Registrar llegada',
              icon: Icons.login, kind: BtnKind.ghost, onPressed: () => state.toggleCheckin(a.id)),
          AppButton('Proponer otro horario al cliente',
              icon: Icons.schedule_send, kind: BtnKind.ghost, onPressed: () {
            showAppSheet<void>(
              context,
              _ProposeSheet(state: state, apptId: a.id, onDone: (String m) => toast(context, m)),
            );
          }),
          AppButton('Reprogramar', icon: Icons.event_repeat, kind: BtnKind.ghost, onPressed: () => _reschedule(context, a)),
          AppButton('Concluir cita', icon: Icons.check_circle_outline, onPressed: () {
            final String? err = state.concludeAppointment(a.id);
            toast(context, err ?? 'Cita concluida');
          }),
          AppButton('Cancelar cita', kind: BtnKind.danger, onPressed: () => _confirmCancel(context, a)),
        ] else
          const AppBanner(text: 'Esta cita está en un estado final y ya no admite cambios.', icon: Icons.lock_outline),
      ],
    );
  }
}

/// Hoja para reprogramar: fecha + hora. Revisa la disponibilidad y, al mover la
/// cita, se borran las asignaciones anteriores (Recepción las vuelve a hacer).
class _RescheduleSheet extends StatefulWidget {
  const _RescheduleSheet({required this.apptId, required this.onDone, required this.state});
  final int apptId;
  final void Function(String message) onDone;
  final AppState state;

  @override
  State<_RescheduleSheet> createState() => _RescheduleSheetState();
}

class _RescheduleSheetState extends State<_RescheduleSheet> {
  DateTime? _date;
  int? _minutes;

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final Appointment? a = state.appointmentById(widget.apptId);
    if (a == null) return const SizedBox.shrink();
    final DateTime today = state.today;
    final List<int> times = <int>[];
    if (_date != null) {
      for (final int m in clinicSlotMinutes()) {
        final SlotState st = state.slotAvailability(
          date: _date!,
          minutes: m,
          totalMinutes: a.totalMinutes,
          ignoreApptId: a.id,
        );
        if (st == SlotState.ok) times.add(m);
      }
    }
    return SheetBody(
      title: 'Reprogramar cita',
      subtitle: 'Se liberan el horario, los médicos y los consultorios actuales. '
          'Después tendrás que asignarlos de nuevo.',
      children: [
        DatePickerField(
          label: 'Nueva fecha',
          value: _date,
          firstDate: today,
          lastDate: addDays(today, 90),
          onPicked: (DateTime d) => setState(() {
            _date = d;
            _minutes = null;
          }),
        ),
        if (_date != null && times.isEmpty)
          const Text('No hay horarios libres ese día. Prueba con otra fecha.',
              style: TextStyle(fontSize: 12.5, color: C.bad)),
        if (_date != null && times.isNotEmpty)
          AppDropdown<int>(
            label: 'Nueva hora',
            hint: 'Elige una hora',
            value: _minutes,
            items: times,
            labelOf: minutesLabel,
            onChanged: (int? m) => setState(() => _minutes = m),
          ),
        AppButton('Reprogramar', onPressed: (_date == null || _minutes == null)
            ? null
            : () {
                final String? err = state.rescheduleAppointment(a.id, _date!, _minutes!);
                Navigator.pop(context);
                widget.onDone(err ?? 'Cita reprogramada. Asigna médico y consultorio.');
              }),
        AppButton('Volver', kind: BtnKind.ghost, onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}


/// Hoja para PROPONER otro horario: el cliente lo acepta o lo rechaza en su app.
/// Si pidió médico, se ofrecen los huecos libres de ese médico (o de otro).
class _ProposeSheet extends StatefulWidget {
  const _ProposeSheet({required this.state, required this.apptId, required this.onDone});
  final AppState state;
  final int apptId;
  final void Function(String message) onDone;

  @override
  State<_ProposeSheet> createState() => _ProposeSheetState();
}

class _ProposeSheetState extends State<_ProposeSheet> {
  late DateTime _date = widget.state.appointmentById(widget.apptId)?.scheduledAt ?? widget.state.today;
  int? _minutes;
  late String _doctorId = widget.state.appointmentById(widget.apptId)?.preferredDoctorId ?? '';

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final Appointment? a = state.appointmentById(widget.apptId);
    if (a == null) return const SizedBox.shrink();
    final DateTime day = dateOnly(_date);
    final String? doctorId = _doctorId.isEmpty ? null : _doctorId;
    final List<int> times = state.proposalSlots(a, day, doctorId: doctorId);
    if (_minutes != null && !times.contains(_minutes)) _minutes = null;
    final Doctor? chosen = state.doctorById(doctorId);
    return SheetBody(
      title: 'Proponer otro horario',
      subtitle: 'Pidió ${formatDateShort(a.scheduledAt)} a las ${timeLabel(a.scheduledAt)}. '
          'Elige una opción libre; el cliente la acepta o la rechaza desde su app.',
      children: [
        DatePickerField(
          label: 'Fecha',
          value: day,
          firstDate: state.today,
          lastDate: addDays(state.today, 90),
          onPicked: (DateTime d) => setState(() {
            _date = d;
            _minutes = null;
          }),
        ),
        AppDropdown<String>(
          label: 'Médico',
          value: _doctorId.isEmpty || state.doctors.any((Doctor d) => d.id == _doctorId) ? _doctorId : '',
          items: <String>['', ...state.doctors.where((Doctor d) => d.schedule.isNotEmpty).map((Doctor d) => d.id)],
          labelOf: (String id) {
            if (id.isEmpty) return 'Cualquier médico disponible';
            final String mark = id == a.preferredDoctorId ? ' (el que pidió)' : '';
            return '${state.doctorName(id)}$mark';
          },
          onChanged: (String? v) => setState(() {
            _doctorId = v ?? '';
            _minutes = null;
          }),
        ),
        if (chosen != null)
          Text(state.doctorDayNote(chosen, day), style: const TextStyle(fontSize: 12, color: C.inkSoft)),
        if (times.isEmpty)
          const Text('No hay horarios libres con esa combinación. Cambia la fecha o el médico.',
              style: TextStyle(fontSize: 12.5, color: C.bad))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final int m in times)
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
        AppButton('Enviar propuesta al cliente', icon: Icons.send, onPressed: _minutes == null
            ? null
            : () {
                final String? err = state.proposeNewTime(a.id, day, _minutes!, doctorId: doctorId);
                Navigator.pop(context);
                widget.onDone(err ?? 'Propuesta enviada: el cliente la verá en "Mis citas".');
              }),
        AppButton('Volver', kind: BtnKind.ghost, onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}
