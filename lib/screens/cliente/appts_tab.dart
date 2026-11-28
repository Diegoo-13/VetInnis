import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/pet_avatar.dart';
import 'appt_detail_screen.dart';
import 'booking_screen.dart';

/// Tarjeta de cita reutilizable (lista de citas y detalle de mascota).
/// Muestra mascotas, servicios, fecha, costo y estado. Nunca médico ni consultorio.
class ApptListCard extends StatelessWidget {
  const ApptListCard({super.key, required this.appt});
  final Appointment appt;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final Pet? pet = state.petById(appt.petIds.isEmpty ? '' : appt.petIds.first);
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ClienteApptDetailScreen(apptId: appt.id)),
      ),
      child: Row(
        children: [
          PetAvatar.of(pet, size: 42, square: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(state.petsLabel(appt),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.ink)),
                Text(state.servicesLabel(appt),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: C.inkSoft)),
                const SizedBox(height: 6),
                // Wrap (no Row): Folio + A domicilio + Estado bajan de línea en
                // pantallas chicas en lugar de desbordarse (RenderFlex overflow).
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FolioBadge(appt.folio),
                    if (appt.isHome)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.local_shipping_outlined, size: 15, color: C.primary),
                          SizedBox(width: 3),
                          Text('A domicilio', style: TextStyle(fontSize: 11, color: C.primaryDark)),
                        ],
                      ),
                    Pill(appt.status.label, kind: apptPillKind(appt.status)),
                    if (appt.hasPendingProposal) const Pill('Nuevo horario propuesto', kind: PillKind.warn),
                  ],
                ),
                const SizedBox(height: 6),
                Text('${formatDateShort(appt.scheduledAt)} · ${timeLabel(appt.scheduledAt)} · ${money(appt.totalPrice)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: C.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ClienteApptsTab extends StatefulWidget {
  const ClienteApptsTab({super.key});

  @override
  State<ClienteApptsTab> createState() => _ClienteApptsTabState();
}

class _ClienteApptsTabState extends State<ClienteApptsTab> {
  int _seg = 0; // 0 = próximas, 1 = historial

  /// El historial nunca borra citas concluidas (es el expediente médico): para
  /// no cargar listas largas de golpe, se agrupa por Mes/Año y se pagina de
  /// 30 en 30 registros con "Ver más".
  static const int _historyPageSize = 30;
  int _historyShown = _historyPageSize;

  /// Tarjetas de [items] con un encabezado "Mes Año" cada vez que cambia el
  /// mes (vienen ordenadas del más reciente al más antiguo).
  List<Widget> _groupedByMonth(List<Appointment> items) {
    final List<Widget> out = <Widget>[];
    String? lastKey;
    for (final Appointment a in items) {
      final String key = '${a.scheduledAt.year}-${a.scheduledAt.month}';
      if (key != lastKey) {
        lastKey = key;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 2),
          child: Text(monthYearLabel(a.scheduledAt),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: C.inkSoft)),
        ));
      }
      out.add(ApptListCard(appt: a));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final bool isHistory = _seg == 1;
    final List<Appointment> list = state.clientAppointments(upcoming: _seg == 0);
    final List<Appointment> visible = isHistory ? list.take(_historyShown).toList() : list;
    final int remaining = list.length - visible.length;
    return TabPage(
      header: const RootBar(title: 'Mis citas'),
      children: [
        AppSegmented(
          options: const ['Próximas', 'Historial'],
          index: _seg,
          onChanged: (int i) => setState(() {
            _seg = i;
            _historyShown = _historyPageSize;
          }),
        ),
        if (list.isEmpty)
          EmptyState(
            icon: _seg == 0 ? Icons.event_available_outlined : Icons.history,
            title: _seg == 0 ? 'No tienes citas próximas' : 'Aún no tienes historial',
            message: _seg == 0
                ? 'Agenda la primera visita de tu mascota. Te daremos un folio para que lo tengas a la mano.'
                : 'Aquí aparecerán tus citas concluidas o canceladas.',
            action: _seg == 0
                ? AppButton('Agendar una cita', small: true, onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BookingScreen()));
                  })
                : null,
          )
        else if (isHistory)
          ..._groupedByMonth(visible)
        else
          for (final Appointment a in visible) ApptListCard(appt: a),
        if (isHistory && remaining > 0)
          AppButton(
            'Ver más ($remaining)',
            icon: Icons.expand_more,
            kind: BtnKind.ghost,
            small: true,
            onPressed: () => setState(() => _historyShown += _historyPageSize),
          ),
        if (list.isNotEmpty && _seg == 1)
          Text(
            'Total atendido: ${money(list.where((Appointment a) => a.status == ApptStatus.concluida).fold<int>(0, (int s, Appointment a) => s + a.totalPrice))}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: C.muted),
          ),
        if (list.isNotEmpty && _seg == 0)
          Text(
            'Tiempo reservado: ${TotalsCard.durationLabel(list.fold<int>(0, (int s, Appointment a) => s + a.totalMinutes))}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, color: C.muted),
          ),
      ],
    );
  }
}
