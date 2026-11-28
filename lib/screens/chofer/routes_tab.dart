import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';

PillKind _driverPillKind(HomeStatus s) {
  if (s == HomeStatus.concluido) return PillKind.good;
  if (s == HomeStatus.asignado) return PillKind.warn;
  return PillKind.info;
}

/// Pestaña "Rutas" del chofer. Arriba elige "Asignadas" (abiertas) o
/// "Completadas" (historial). Solo lee [DriverRouteView]: nunca ve teléfono ni
/// correo del cliente. Para cualquier duda usa "Llamar a Recepción".
class ChoferRoutesTab extends StatefulWidget {
  const ChoferRoutesTab({super.key});

  @override
  State<ChoferRoutesTab> createState() => _ChoferRoutesTabState();
}

class _ChoferRoutesTabState extends State<ChoferRoutesTab> {
  int _seg = 0; // 0 = asignadas, 1 = completadas

  /// Filtro por día: null = todos los días.
  DateTime? _day;

  List<DriverRouteView> _byDay(List<DriverRouteView> list) =>
      _day == null ? list : list.where((DriverRouteView r) => sameDay(r.date, _day!)).toList();

  Widget _dayChip(String label, DateTime? value) {
    final bool sel = (_day == null && value == null) || (_day != null && value != null && sameDay(_day!, value));
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: sel,
        selectedColor: C.primary,
        backgroundColor: Colors.white,
        side: BorderSide(color: sel ? C.primary : C.line),
        labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : C.inkSoft),
        showCheckmark: false,
        onSelected: (_) => setState(() => _day = value),
      ),
    );
  }

  Future<void> _pickDay() async {
    final DateTime today = dateOnly(DateTime.now());
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: addDays(today, -365),
      lastDate: addDays(today, 180),
      helpText: 'Ver rutas del día',
    );
    if (d != null) setState(() => _day = d);
  }

  Widget _card(BuildContext context, DriverRouteView r) {
    final bool done = r.status == HomeStatus.concluido;
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ChoferRouteDetailScreen(reqId: r.requestId)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: done ? C.goodSoft : C.primarySoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(done ? Icons.check_circle_outline : Icons.local_shipping_outlined,
                color: done ? C.good : C.primaryDark),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r.folio} · ${r.petName} · ${r.reason}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text('${formatDateShort(r.date)} · ${minutesLabel(r.timeMinutes)} · ${r.trip.distanceLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: C.inkSoft)),
                Text(r.address, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: C.muted)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Pill(r.status.driverLabel, kind: _driverPillKind(r.status)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    // Activas (en camino / en el domicilio / regresando) primero, luego por hora.
    final List<DriverRouteView> assigned = _byDay(state.driverAssignedRoutes)
      ..sort((DriverRouteView a, DriverRouteView b) {
        if (a.status.isOnTheRoad != b.status.isOnTheRoad) return a.status.isOnTheRoad ? -1 : 1;
        return atMinutes(a.date, a.timeMinutes).compareTo(atMinutes(b.date, b.timeMinutes));
      });
    // Historial: la más reciente arriba.
    final List<DriverRouteView> completed = _byDay(state.driverCompletedRoutes)
      ..sort((DriverRouteView a, DriverRouteView b) =>
          atMinutes(b.date, b.timeMinutes).compareTo(atMinutes(a.date, a.timeMinutes)));
    final DateTime today = dateOnly(DateTime.now());
    final List<DriverRouteView> list = _seg == 0 ? assigned : completed;
    final double km = completed.fold<double>(0, (double t, DriverRouteView r) => t + r.trip.distanceKm);

    return TabPage(
      header: RootBar(tag: 'Chofer', trailing: Text(state.currentDriver.name, style: const TextStyle(fontSize: 12, color: C.muted))),
      children: [
        const Text('Mis rutas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: C.ink)),
        // Historial de rutas: arriba, dentro de "Rutas" (ya no en Perfil).
        AppSegmented(
          options: <String>['Asignadas (${assigned.length})', 'Completadas (${completed.length})'],
          index: _seg,
          onChanged: (int i) => setState(() => _seg = i),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _dayChip('Todos', null),
              _dayChip('Hoy', today),
              _dayChip('Mañana', addDays(today, 1)),
              _dayChip('Ayer', addDays(today, -1)),
              ActionChip(
                avatar: const Icon(Icons.calendar_today, size: 15),
                label: Text(_day == null ? 'Elegir día' : formatDateShort(_day!)),
                onPressed: _pickDay,
              ),
            ],
          ),
        ),
        if (_seg == 1 && completed.isNotEmpty)
          Text(
            '${completed.length} completada${completed.length == 1 ? '' : 's'} · '
            '${km.toStringAsFixed(1)} km recorridos (ida)',
            style: const TextStyle(fontSize: 12, color: C.inkSoft),
          ),
        if (list.isEmpty)
          EmptyState(
            icon: _seg == 0 ? Icons.local_shipping_outlined : Icons.history,
            title: _seg == 0 ? 'No tienes rutas asignadas' : 'Aún no completas rutas',
            message: _seg == 0
                ? 'Cuando Recepción te asigne un servicio a domicilio, aparecerá aquí.'
                : 'Las rutas que concluyas quedarán aquí como historial.',
            action: _day == null
                ? null
                : AppButton('Ver todos los días', small: true, kind: BtnKind.ghost, onPressed: () => setState(() => _day = null)),
          ),
        for (final DriverRouteView r in list) _card(context, r),
        const ReceptionCallButton(),
      ],
    );
  }
}

/// Barra de avance: Asignado -> En camino -> Llegué al domicilio -> Regresando a clínica.
class _RouteSteps extends StatelessWidget {
  const _RouteSteps(this.status);
  final HomeStatus status;

  static const List<String> _labels = <String>[
    'Asignado',
    'En camino',
    'Llegué al domicilio',
    'Regresando a clínica',
  ];

  int get _current {
    if (status == HomeStatus.asignado) return 0;
    if (status == HomeStatus.enCamino) return 1;
    if (status == HomeStatus.enServicio) return 2;
    if (status == HomeStatus.regresando) return 3;
    return 4; // concluido: todos listos
  }

  @override
  Widget build(BuildContext context) {
    final int cur = _current;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < _labels.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < cur ? C.good : (i == cur ? C.primary : C.surface2),
                      border: Border.all(color: i < cur ? C.good : (i == cur ? C.primary : C.line)),
                    ),
                    child: i < cur
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : Text('${i + 1}',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w800, color: i == cur ? Colors.white : C.muted)),
                  ),
                  const SizedBox(width: 12),
                  Text(_labels[i],
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: i == cur ? FontWeight.w800 : FontWeight.w600,
                          color: i <= cur ? C.ink : C.muted)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ChoferRouteDetailScreen extends StatelessWidget {
  const ChoferRouteDetailScreen({super.key, required this.reqId});
  final String reqId;

  /// Botón "Navegar al domicilio": el chofer elige Google Maps o Waze y se abre
  /// la app externa con la dirección (o las coordenadas). No hay GPS en vivo.
  void _navigate(BuildContext context, DriverRouteView r) {
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Navegar al domicilio',
          subtitle: r.hasCoordinates
              ? '${r.address}\nSe abrirá el punto exacto que compartió el cliente.'
              : '${r.address}\nSin coordenadas: el mapa buscará la dirección escrita.',
          children: [
            AppButton('Abrir en Google Maps', icon: Icons.map_outlined, onPressed: () {
              runLaunch(context, ContactLauncher.openUrl(r.googleMapsUrl), 'No se pudo abrir Google Maps');
              Navigator.pop(ctx);
            }),
            AppButton('Abrir en Waze', icon: Icons.navigation_outlined, kind: BtnKind.accent, onPressed: () {
              runLaunch(context, ContactLauncher.openUrl(r.wazeUrl), 'No se pudo abrir Waze');
              Navigator.pop(ctx);
            }),
            AppButton('Ver ruta desde la clínica', icon: Icons.alt_route, kind: BtnKind.ghost, onPressed: () {
              runLaunch(context, ContactLauncher.openUrl(r.routeFromClinicUrl), 'No se pudo abrir Google Maps');
              Navigator.pop(ctx);
            }),
            AppButton('Cancelar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final DriverRouteView? r = state.driverRouteView(reqId);
    if (r == null) {
      return const DetailScaffold(title: 'Ruta', children: [Text('La ruta ya no existe.')]);
    }
    final bool finished = !r.status.isOpen;
    // Bloqueo de rutas: no se puede salir "En camino" a un viaje nuevo si hay
    // otro que todavía no está concluido.
    final String? blocked = state.driverBlockReason(r.requestId);

    return DetailScaffold(
      title: 'Ruta a domicilio',
      subtitle: '${r.folio} · ${formatDateShort(r.date)} · ${minutesLabel(r.timeMinutes)}',
      bottom: AppButton(
        r.status.driverActionLabel,
        icon: finished ? Icons.check_circle_outline : (blocked != null ? Icons.lock_outline : Icons.arrow_forward),
        onPressed: (finished || blocked != null)
            ? null
            : () {
                final String? err = state.advanceHomeStatus(r.requestId);
                if (err != null) toast(context, err);
              },
      ),
      children: [
        if (blocked != null) AppBanner(text: blocked, warn: true, icon: Icons.lock_outline),
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(r.petName,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  Pill(r.status.driverLabel, kind: _driverPillKind(r.status)),
                ],
              ),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.place_outlined, size: 15, color: Colors.white),
                const SizedBox(width: 6),
                Expanded(child: Text(r.address, style: const TextStyle(color: Colors.white, fontSize: 13))),
              ]),
              if (r.clientFirstName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.person_outline, size: 15, color: Colors.white),
                  const SizedBox(width: 6),
                  Text('Pregunta por ${r.clientFirstName}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                ]),
              ],
            ],
          ),
        ),
        if (!finished)
          AppButton('Navegar al domicilio', icon: Icons.navigation, kind: BtnKind.accent, onPressed: () => _navigate(context, r)),
        const SectionLabel('Avance del servicio'),
        _RouteSteps(r.status),
        const SectionLabel('Detalles del viaje'),
        AppCard(
          child: InfoList([
            InfoItem('Motivo', r.reason),
            InfoItem('Mascotas', '${r.qty}'),
            InfoItem('Transportadora', r.carrier.label),
            InfoItem('Distancia desde la clínica', r.trip.distanceLabel),
            InfoItem('Tiempo de ida', r.trip.durationLabel),
            InfoItem('Tiempo de regreso', r.trip.durationLabel),
            if (r.windowLabel.isNotEmpty) InfoItem('Ocupado (ida + servicio + regreso)', r.windowLabel),
            InfoItem('Regreso a domicilio', r.returnHome ? 'Sí' : 'No'),
            InfoItem('Acompaña / recibe', r.companionLabel),
            InfoItem('Ubicación', r.hasCoordinates ? 'Punto exacto (coordenadas)' : 'Solo dirección escrita'),
            InfoItem('Vehículo', state.currentDriver.vehicleLabel),
            if (r.notes.isNotEmpty) InfoItem('Notas', r.notes),
          ]),
        ),
        const AppBanner(
          text: 'Si necesitas hablar con el cliente, llama a Recepción: ellos se comunican con él.',
          icon: Icons.support_agent,
        ),
        const ReceptionCallButton(),
      ],
    );
  }
}
