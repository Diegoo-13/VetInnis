import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/doctor_widgets.dart';
import 'booking_screen.dart';

/// Cliente > "Nuestros médicos": perfil de cada médico (foto, especialidad,
/// presentación), su horario de la semana y un aviso claro si hoy descansa o
/// salió a comer. Desde aquí agenda directamente con el médico que quiere.
class ClienteDoctorsScreen extends StatelessWidget {
  const ClienteDoctorsScreen({super.key});

  void _open(BuildContext context, AppState state, Doctor d) {
    final DateTime today = state.today;
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: d.name,
          subtitle: d.especialidad,
          children: [
            DoctorPresentationCard(doctor: d, state: state, day: today, showLiveStatus: false),
            AppBanner(icon: Icons.schedule, text: state.doctorDayNote(d, today)),
            const SectionLabel('Horario de la semana'),
            AppCard(child: WeeklyScheduleTable(doctor: d, highlightDay: today.weekday)),
            if (d.schedule.isNotEmpty)
              AppButton('Agendar cita con ${d.name}', icon: Icons.event_available, onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => BookingScreen(doctorId: d.id)),
                );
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
    final DateTime today = state.today;
    final List<Doctor> withShifts = state.doctors.where((Doctor d) => d.schedule.isNotEmpty).toList();
    return DetailScaffold(
      title: 'Nuestros médicos',
      subtitle: 'Elige con quién quieres tu cita',
      children: [
        const Text(
          'Toca un médico para ver su horario de la semana y agendar con él. '
          'Si no tiene espacio a la hora que quieres, te mostramos sus horarios libres.',
          style: TextStyle(fontSize: 12, color: C.muted),
        ),
        for (final Doctor d in withShifts) ...[
          DoctorPresentationCard(
            doctor: d,
            state: state,
            day: today,
            showLiveStatus: false,
            disableWhenOff: false,
            onTap: () => _open(context, state, d),
            trailing: const Icon(Icons.chevron_right, color: C.muted),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 2),
            child: Text(state.doctorDayNote(d, today), style: const TextStyle(fontSize: 11.5, color: C.inkSoft)),
          ),
        ],
      ],
    );
  }
}
