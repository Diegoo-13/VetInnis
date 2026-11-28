import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/doctor_widgets.dart';
import 'agenda_tab.dart';

/// Recepción > Médicos: presentación de cada médico (especialidad y qué hace),
/// su horario del día y de la semana, hora de comida, guardia y sus citas.
/// Desde aquí se puede agendar directo con un médico.
class RecepDoctorsTab extends StatefulWidget {
  const RecepDoctorsTab({super.key});

  @override
  State<RecepDoctorsTab> createState() => _RecepDoctorsTabState();
}

class _RecepDoctorsTabState extends State<RecepDoctorsTab> {
  DateTime? _day;

  void _openDoctor(BuildContext context, AppState state, Doctor d, DateTime day) {
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        final List<Appointment> appts = state.doctorAppointmentsOn(d, day);
        return SheetBody(
          title: d.name,
          subtitle: d.especialidad,
          children: [
            DoctorPresentationCard(doctor: d, state: state, day: day),
            const SectionLabel('Horario semanal'),
            AppCard(child: WeeklyScheduleTable(doctor: d, highlightDay: day.weekday)),
            SectionLabel('Citas de ${formatDateShort(day)} (${appts.length})'),
            if (appts.isEmpty)
              const Text('Sin citas asignadas ese día.', style: TextStyle(fontSize: 12.5, color: C.muted)),
            for (final Appointment a in appts)
              Text(
                '${timeLabel(a.scheduledAt)} – ${timeLabel(a.end)} · ${state.petsLabel(a)} · ${state.servicesLabel(a)}',
                style: const TextStyle(fontSize: 12.5, color: C.inkSoft),
              ),
            if (d.worksOn(day))
              AppButton('Agendar cita con ${d.name}', icon: Icons.add, onPressed: () {
                Navigator.pop(ctx);
                showAppSheet<void>(context, ManualApptSheet(day: day, doctorId: d.id));
              }),
            AppButton('Cerrar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    _day ??= state.today;
    final DateTime day = _day!;
    final List<Doctor> working = state.doctorsWorkingOn(day);
    final List<Doctor> resting = state.doctors.where((Doctor d) => !d.worksOn(day)).toList();
    final Doctor? guard = state.guardDoctorOn(day);

    return TabPage(
      header: const RootBar(title: 'Médicos'),
      children: [
        Row(
          children: [
            IconBtn(icon: Icons.chevron_left, onTap: () => setState(() => _day = addDays(day, -1))),
            Expanded(
              child: Column(
                children: [
                  Text(formatDateLong(day), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text('${working.length} médico${working.length == 1 ? '' : 's'} con turno',
                      style: const TextStyle(fontSize: 11.5, color: C.muted)),
                ],
              ),
            ),
            IconBtn(icon: Icons.chevron_right, onTap: () => setState(() => _day = addDays(day, 1))),
          ],
        ),
        AppBanner(
          warn: guard == null,
          icon: Icons.local_hospital_outlined,
          bold: guard == null ? 'Sin guardia nocturna registrada.' : 'Guardia nocturna: ${guard.name}',
          text: guard == null
              ? 'Asígnala en Administración > Personal.'
              : 'De ${minutesLabel(guard.guards[day.weekday]!)} a 8:00 am (solo urgencias).',
        ),
        const Text(
          'Toca un médico para ver su presentación, horario semanal y sus citas. '
          'Las horas de comida no se pueden agendar.',
          style: TextStyle(fontSize: 12, color: C.muted),
        ),
        if (working.isNotEmpty) const SectionLabel('Con turno'),
        for (final Doctor d in working)
          DoctorPresentationCard(
            doctor: d,
            state: state,
            day: day,
            onTap: () => _openDoctor(context, state, d, day),
          ),
        if (resting.isNotEmpty) const SectionLabel('Descansan este día'),
        for (final Doctor d in resting)
          AppCard(
            onTap: () => _openDoctor(context, state, d, day),
            child: Row(
              children: [
                DoctorAvatar(d, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(d.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
                Pill(d.hasGuardOn(day) ? 'Solo guardia' : 'Descansa',
                    kind: d.hasGuardOn(day) ? PillKind.bad : PillKind.neutral),
              ],
            ),
          ),
      ],
    );
  }
}
