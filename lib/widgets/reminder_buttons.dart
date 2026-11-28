import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../utils/formatters.dart';
import 'common.dart';

/// Botones globales de Recepción: "Enviar recordatorios de hoy" y "de mañana".
/// Cada uno manda un aviso DENTRO de la app (campana del cliente) a todos los
/// clientes con cita ese día que tengan activados los recordatorios.
class ReminderBroadcastButtons extends StatelessWidget {
  const ReminderBroadcastButtons({super.key});

  void _send(BuildContext context, DateTime day, String label) {
    final state = AppScope.of(context, listen: false);
    final int pending = state.remindersFor(day).where((a) => !a.reminderSent).length;
    final int n = state.sendReminders(day);
    if (n == 0) {
      toast(context, pending == 0 ? 'No hay recordatorios por enviar $label' : 'No se pudo enviar');
    } else {
      toast(context, '$n recordatorio${n == 1 ? '' : 's'} enviado${n == 1 ? '' : 's'} $label (${formatDateShort(day)})');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final int today = state.remindersFor(state.today).where((a) => !a.reminderSent).length;
    final int tomorrow = state.remindersFor(state.reminderDay).where((a) => !a.reminderSent).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          'Enviar recordatorios de hoy ($today)',
          icon: Icons.notifications_active_outlined,
          kind: BtnKind.ghost,
          small: true,
          onPressed: () => _send(context, state.today, 'hoy'),
        ),
        const SizedBox(height: 8),
        AppButton(
          'Enviar recordatorios de mañana ($tomorrow)',
          icon: Icons.notifications_outlined,
          small: true,
          onPressed: () => _send(context, state.reminderDay, 'para mañana'),
        ),
      ],
    );
  }
}
