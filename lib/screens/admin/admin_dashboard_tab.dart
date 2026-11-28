import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/stats.dart';

/// Pestaña 1 del Administrador: métricas del día del negocio.
class AdminDashboardTab extends StatefulWidget {
  const AdminDashboardTab({super.key});

  @override
  State<AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<AdminDashboardTab> {
  DateTime? _day;

  void _shift(int delta) => setState(() => _day = addDays(_day!, delta));

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    _day ??= state.today;
    final DateTime day = _day!;
    final DashboardMetrics m = state.metricsFor(day);
    final int maxStatus = <int>[m.pending, m.confirmed, m.rescheduled, m.concluded, m.cancelled]
        .fold<int>(1, (int a, int b) => b > a ? b : a);

    final List<Widget> tiles = <Widget>[
      StatTile(label: 'Citas del día', value: '${m.totalAppointments}', icon: Icons.event_note_outlined,
          sub: '${m.petsCount} mascota${m.petsCount == 1 ? '' : 's'} por atender'),
      StatTile(label: 'Pacientes nuevos', value: '${m.newPatients}', icon: Icons.person_add_alt_1_outlined,
          tint: C.accentSoft, iconColor: C.accent),
      StatTile(label: 'Ingreso esperado', value: money(m.expectedRevenue), icon: Icons.trending_up,
          tint: C.warnSoft, iconColor: C.warn, sub: 'Citas no canceladas'),
      StatTile(label: 'Ingreso cobrado', value: money(m.collectedRevenue), icon: Icons.payments_outlined,
          tint: C.goodSoft, iconColor: C.good, sub: 'Citas concluidas'),
    ];

    return TabPage(
      header: const RootBar(tag: 'Administrador'),
      children: [
        Row(
          children: [
            IconBtn(icon: Icons.chevron_left, onTap: () => _shift(-1)),
            Expanded(
              child: Column(
                children: [
                  Text(formatDateLong(day), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text(sameDay(day, state.today) ? 'Hoy' : 'Resumen del día',
                      style: const TextStyle(fontSize: 11.5, color: C.muted)),
                ],
              ),
            ),
            IconBtn(icon: Icons.chevron_right, onTap: () => _shift(1)),
          ],
        ),
        // GridView.builder con ancho máximo por tarjeta y alto fijo: se adapta a
        // cualquier pantalla y tamaño de letra sin desbordarse (overflow).
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: tiles.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: 128,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemBuilder: (BuildContext context, int i) => tiles[i],
        ),
        const SectionLabel('Citas por estado'),
        AppCard(
          child: Column(
            children: [
              BarRow(label: 'Pendientes', value: m.pending, max: maxStatus, color: C.warn),
              BarRow(label: 'Confirmadas', value: m.confirmed, max: maxStatus, color: C.good),
              BarRow(label: 'Reprogramadas', value: m.rescheduled, max: maxStatus, color: C.primary),
              BarRow(label: 'Concluidas', value: m.concluded, max: maxStatus, color: C.muted),
              BarRow(label: 'Canceladas', value: m.cancelled, max: maxStatus, color: C.bad),
            ],
          ),
        ),
        const SectionLabel('Operación'),
        AppCard(
          child: InfoList([
            InfoItem('Tiempo de atención reservado', TotalsCard.durationLabel(m.bookedMinutes)),
            InfoItem('Servicios a domicilio del día', '${m.homeServicesToday}'),
            InfoItem('Domicilios en curso (todos los días)', '${m.homeServicesActive}'),
            InfoItem('Médicos / Choferes', '${state.doctors.length} / ${state.drivers.length}'),
          ]),
        ),
      ],
    );
  }
}
