import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';
import '../../widgets/pet_avatar.dart';
import '../../widgets/reminder_buttons.dart';

/// Recordatorios de las citas de hoy y del siguiente día hábil.
///  - Botones globales: mandan el aviso dentro de la app a todos los clientes.
///  - En cada fila: WhatsApp o llamada uno por uno (mensaje prellenado).
class RecepRemindersTab extends StatelessWidget {
  const RecepRemindersTab({super.key});

  List<Widget> _section(String title, DateTime day, List<Appointment> list) {
    final int pending = list.where((Appointment a) => !a.reminderSent).length;
    return [
      SectionLabel('$title · ${formatDateLong(day)}'),
      if (list.isEmpty)
        const EmptyState(
          icon: Icons.notifications_off_outlined,
          title: 'Sin recordatorios',
          message: 'No hay citas con recordatorio activo para ese día.',
        )
      else ...[
        Text(
          pending == 0 ? 'Todos enviados.' : '$pending por enviar de ${list.length}',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.inkSoft),
        ),
        for (final Appointment a in list) _ReminderCard(appt: a),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final DateTime today = state.today;
    final DateTime tomorrow = state.reminderDay;
    return TabPage(
      header: const RootBar(title: 'Avisos', tag: null),
      children: [
        const AppBanner(
          bold: 'Notificaciones dentro de la app.',
          text: 'Los avisos le llegan al cliente a su campana de la app. Solo se envían a quienes tienen '
              'activado "Recibir recordatorios". La clínica abre todos los días (8:00 am – 9:00 pm).',
          icon: Icons.chat_bubble_outline,
        ),
        const ReminderBroadcastButtons(),
        ..._section('Hoy', today, state.remindersFor(today)),
        ..._section('Mañana', tomorrow, state.remindersFor(tomorrow)),
      ],
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.appt});
  final Appointment appt;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final Client? client = state.clientById(appt.clientId);
    final String? phone = state.clientPhoneForReception(appt.clientId);
    final Pet? firstPet = state.petById(appt.sortedDetails.first.petId);
    final String message = ContactMessages.apptReminder(
      clientFirstName: client?.firstName ?? '',
      when: appt.scheduledAt,
      pets: state.petsLabel(appt),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          Row(
            children: [
              PetAvatar.of(firstPet, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Folio ${appt.folio} · ${state.petsLabel(appt)} · ${timeLabel(appt.scheduledAt)}',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    Text('${client?.name ?? ''} · ${phone ?? ''}',
                        style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  ],
                ),
              ),
              Pill(appt.reminderSent ? 'Enviado' : 'Pendiente',
                  kind: appt.reminderSent ? PillKind.good : PillKind.warn),
            ],
          ),
          if (phone != null && phone.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: AppButton('Llamar',
                      icon: Icons.phone_outlined, kind: BtnKind.ghost, small: true, onPressed: () => callPhone(context, phone)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(appt.reminderSent ? 'Reenviar' : 'Enviar WhatsApp',
                      icon: Icons.send, kind: BtnKind.success, small: true, onPressed: () async {
                    await openWhatsApp(context, phone, message);
                    state.markReminderSent(appt.id);
                  }),
                ),
              ],
            ),
        ], 10),
      ),
    );
  }
}
