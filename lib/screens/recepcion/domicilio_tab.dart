import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/formatters.dart';
import '../../utils/geo_parser.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';

/// Recepción asigna chofer a las solicitudes de servicio a domicilio.
class RecepDomicilioTab extends StatefulWidget {
  const RecepDomicilioTab({super.key});

  @override
  State<RecepDomicilioTab> createState() => _RecepDomicilioTabState();
}

class _RecepDomicilioTabState extends State<RecepDomicilioTab> {
  final Map<String, String> _chosen = <String, String>{}; // solicitud -> chofer

  Widget _requestHeader(AppState state, HomeRequest r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${folioText(r.appointmentId)} · ${state.petsLabelFor(r.petIds)} · ${r.reason}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
            Pill(r.status.label,
                kind: r.status == HomeStatus.concluido
                    ? PillKind.good
                    : (r.status == HomeStatus.cancelado
                        ? PillKind.bad
                        : (r.status == HomeStatus.porAsignar ? PillKind.warn : PillKind.info))),
          ],
        ),
        const SizedBox(height: 4),
        Text('${formatDateShort(r.date)} · ${minutesLabel(r.timeMinutes)}', style: const TextStyle(fontSize: 12, color: C.inkSoft)),
        Text(r.addr, style: const TextStyle(fontSize: 12, color: C.muted)),
        Text(
          r.hasCoordinates
              ? 'Ubicación exacta (coordenadas) · ${r.trip.distanceLabel} · ${r.trip.durationLabel} desde la clínica'
              : 'Solo dirección escrita: distancia aproximada. Pide al cliente su ubicación de Google Maps.',
          style: TextStyle(fontSize: 11.5, color: r.hasCoordinates ? C.good : C.warn),
        ),
        Wrap(
          spacing: 12,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.map_outlined, size: 16),
              label: const Text('Ruta desde la clínica', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onPressed: () => runLaunch(
                  context, ContactLauncher.openUrl(r.routeFromClinicUrl), 'No se pudo abrir Google Maps'),
            ),
            if (r.status.isOpen)
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.edit_location_alt_outlined, size: 16),
                label: Text(r.hasCoordinates ? 'Corregir ubicación' : 'Agregar ubicación exacta',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                onPressed: () => _editLocation(state, r),
              ),
          ],
        ),
      ],
    );
  }

  /// Recepción pega el enlace de Google Maps (o "lat, lng") que el cliente le
  /// mandó; se guardan las coordenadas y se recalcula distancia y tiempo.
  void _editLocation(AppState state, HomeRequest r) {
    final TextEditingController link = TextEditingController();
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Ubicación exacta del domicilio',
          subtitle: 'Pega el enlace de Google Maps o las coordenadas (ej. 21.1569, -100.9321). '
              'El chofer navegará exactamente a ese punto.',
          children: [
            AppField(label: 'Enlace o coordenadas', controller: link, prefixIcon: Icons.link),
            AppButton('Guardar ubicación', onPressed: () {
              final List<double>? ll = GeoParser.parse(link.text);
              if (ll == null) {
                toast(ctx, GeoParser.isShortLink(link.text)
                    ? 'El enlace corto no trae coordenadas: ábrelo y copia las coordenadas del pin.'
                    : 'No encontramos coordenadas en ese texto.');
                return;
              }
              final String? err = state.setHomeCoordinates(r.id, ll[0], ll[1]);
              Navigator.pop(ctx);
              toast(context, err ?? 'Ubicación guardada · ${r.trip.distanceLabel} · ${r.trip.durationLabel}');
            }),
            AppButton('Cancelar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  /// Cliente: nombre, teléfono y botones de contacto (solo Recepción).
  Widget _clientBlock(AppState state, HomeRequest r) {
    final Client? c = state.clientById(r.clientId);
    final String? phone = state.clientPhoneForReception(r.clientId);
    if (c == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        Text('Cliente: ${c.name}${phone == null ? '' : ' · $phone'}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.inkSoft)),
        if (phone != null && phone.isNotEmpty)
          ContactButtons(
            callLabel: 'Llamar al cliente',
            phone: phone,
            message: ContactMessages.homeServiceToClient(
              clientFirstName: c.firstName,
              pet: state.petsLabelFor(r.petIds),
              statusText: state.homeStatusMessage(r),
              date: r.date,
              timeMinutes: r.timeMinutes,
            ),
          ),
      ], 8),
    );
  }

  Widget _pendingCard(BuildContext context, AppState state, HomeRequest r) {
    // Solo choferes LIBRES en la ventana real (ida + servicio + regreso):
    // se ocultan los que ya tienen una ruta activa o empalmada.
    final List<Driver> free = state.availableDriversFor(r);
    final int hidden = state.drivers.length - free.length;
    final String? chosenId = _chosen[r.id];
    Driver? driver;
    for (final Driver d in free) {
      if (d.id == chosenId) driver = d;
    }
    return AppCard(
      borderColor: C.warn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          _requestHeader(state, r),
          InfoList([
            InfoItem('Distancia estimada', r.trip.distanceLabel),
            InfoItem('Tiempo de ida / regreso', r.trip.durationLabel),
            InfoItem('Chofer ocupado', state.driverWindowLabel(r)),
            InfoItem('Transportadora', r.carrier.label),
            InfoItem('Regreso a domicilio', r.returnHome ? 'Sí' : 'No'),
            InfoItem('Acompaña / recibe', r.companionLabel),
          ]),
          if (r.notes.isNotEmpty) Text('Notas: ${r.notes}', style: const TextStyle(fontSize: 12, color: C.inkSoft)),
          _clientBlock(state, r),
          if (free.isEmpty)
            const AppBanner(
              warn: true,
              icon: Icons.no_transfer_outlined,
              text: 'Ningún chofer está libre en esa ventana. Espera a que concluyan su ruta o reprograma la cita.',
            )
          else
            AppDropdown<Driver>(
              label: 'Chofer disponible',
              value: driver,
              hint: 'Elige un chofer libre',
              items: free,
              labelOf: (Driver d) => '${d.name} · ${d.vehicleLabel}',
              onChanged: (Driver? d) => setState(() {
                if (d != null) _chosen[r.id] = d.id;
              }),
            ),
          if (hidden > 0)
            Text('$hidden chofer${hidden == 1 ? '' : 'es'} oculto${hidden == 1 ? '' : 's'}: ocupado${hidden == 1 ? '' : 's'} en ese horario o con la cuenta desactivada.',
                style: const TextStyle(fontSize: 11.5, color: C.muted)),
          AppButton('Asignar chofer', small: true, onPressed: driver == null
              ? null
              : () {
                  final Driver picked = driver!;
                  final String? err = state.assignDriver(r.id, picked.id);
                  if (err != null) {
                    toast(context, err);
                  } else {
                    _chosen.remove(r.id);
                    toast(context, 'Asignado a ${picked.name}');
                  }
                }),
        ], 10),
      ),
    );
  }

  Widget _assignedCard(AppState state, HomeRequest r) {
    final Driver? d = state.driverById(r.driverId);
    final String? driverPhone = state.driverPhoneForReception(r.driverId);
    final Client? c = state.clientById(r.clientId);
    final bool done = !r.status.isOpen;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          _requestHeader(state, r),
          if (d != null)
            Text('Chofer: ${d.name} · ${d.vehicleLabel}', style: const TextStyle(fontSize: 12, color: C.inkSoft)),
          Text(
            'Transportadora: ${r.carrier.label} · Regreso: ${r.returnHome ? 'Sí' : 'No'} · Recibe: ${r.companionLabel}',
            style: const TextStyle(fontSize: 12, color: C.inkSoft),
          ),
          if (!done)
            Text('Chofer ocupado: ${state.driverWindowLabel(r)}',
                style: const TextStyle(fontSize: 11.5, color: C.muted)),
          if (!done) _clientBlock(state, r),
          if (!done && d != null && driverPhone != null && driverPhone.isNotEmpty)
            ContactButtons(
              callLabel: 'Llamar al chofer',
              phone: driverPhone,
              message: ContactMessages.homeServiceToDriver(
                driverFirstName: d.name.split(' ').first,
                pet: state.petsLabelFor(r.petIds),
                clientFirstName: c?.firstName ?? '',
                address: r.addr,
                date: r.date,
                timeMinutes: r.timeMinutes,
                mapsUrl: r.googleMapsUrl,
              ),
            ),
          if (r.status == HomeStatus.asignado)
            AppButton('Cambiar chofer', small: true, kind: BtnKind.ghost, onPressed: () => _reassign(state, r)),
        ], 8),
      ),
    );
  }

  void _reassign(AppState state, HomeRequest r) {
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Cambiar chofer',
          subtitle: 'Solo se puede cambiar mientras el chofer no haya salido. '
              'Solo aparecen choferes libres de ${timeLabel(state.driverWindowStart(r))} a ${timeLabel(state.driverWindowEnd(r))}.',
          children: [
            if (state.availableDriversFor(r).isEmpty)
              const Text('No hay otro chofer libre en ese horario.', style: TextStyle(fontSize: 12.5, color: C.muted)),
            for (final Driver d in state.availableDriversFor(r))
              AppButton('${d.name} · ${d.vehicleLabel}',
                  kind: d.id == r.driverId ? BtnKind.primary : BtnKind.ghost, onPressed: () {
                final String? err = state.assignDriver(r.id, d.id);
                Navigator.pop(ctx);
                toast(context, err ?? 'Asignado a ${d.name}');
              }),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final List<HomeRequest> all = state.repo.homeRequests;
    final List<HomeRequest> pending = all.where((HomeRequest r) => r.status == HomeStatus.porAsignar).toList();
    final List<HomeRequest> active =
        all.where((HomeRequest r) => r.status != HomeStatus.porAsignar && r.status.isOpen).toList();
    final List<HomeRequest> done = all.where((HomeRequest r) => !r.status.isOpen).toList();

    return TabPage(
      header: const RootBar(title: 'Servicio a domicilio'),
      children: [
        if (all.isEmpty)
          const EmptyState(
            icon: Icons.local_shipping_outlined,
            title: 'Sin solicitudes a domicilio',
            message: 'Cuando un cliente agende una cita con recolección, aparecerá aquí para asignarle chofer.',
          ),
        if (pending.isNotEmpty) const SectionLabel('Por asignar'),
        for (final HomeRequest r in pending) _pendingCard(context, state, r),
        if (active.isNotEmpty) const SectionLabel('En curso'),
        for (final HomeRequest r in active) _assignedCard(state, r),
        if (done.isNotEmpty) const SectionLabel('Concluidas y canceladas'),
        for (final HomeRequest r in done) _assignedCard(state, r),
      ],
    );
  }
}
