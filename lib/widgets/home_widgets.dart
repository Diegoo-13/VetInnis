import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../logic/app_state.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../utils/contact_launcher.dart';
import '../utils/formatters.dart';
import '../utils/geo_parser.dart';
import 'common.dart';
import 'contact_widgets.dart';

// =============================================================================
// Widgets del servicio a domicilio (recolección con chofer).
//  - [HomePickupForm]: datos que captura el cliente al agendar (dirección,
//    coordenadas, transportadora, regreso, quién acompaña y "Notas al chofer").
//  - [HomeStepper]: seguimiento visual del chofer (Stepper de 4 pasos).
// =============================================================================

/// Formulario de la recolección a domicilio. Avisa cada cambio con [onChanged].
/// Captura: dirección + coordenadas (ubicación actual o pegadas de Google Maps),
/// tamaño de transportadora, regreso a domicilio, quién acompaña / recibe y
/// "Notas al chofer". Con coordenadas calcula distancia y tiempo desde la
/// clínica (Calz. Mariano Balleza #3-A).
class HomePickupForm extends StatefulWidget {
  const HomePickupForm({super.key, required this.onChanged, this.initial});
  final ValueChanged<HomePickup> onChanged;

  /// Datos ya capturados: si el formulario se vuelve a crear (cambio de paso
  /// del asistente), se restauran en lugar de empezar en blanco.
  final HomePickup? initial;

  @override
  State<HomePickupForm> createState() => _HomePickupFormState();
}

class _HomePickupFormState extends State<HomePickupForm> {
  final TextEditingController _addr = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _mapsLink = TextEditingController();
  final TextEditingController _companion = TextEditingController();
  bool _returnHome = true;
  bool _hasCompanion = false;
  CarrierSize? _carrier;
  double? _lat;
  double? _lng;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final HomePickup? h = widget.initial;
    if (h != null) {
      _addr.text = h.address;
      _notes.text = h.notes;
      _companion.text = h.companionName;
      _hasCompanion = h.companionName.trim().isNotEmpty;
      _returnHome = h.returnHome;
      _carrier = h.carrier;
      _lat = h.lat;
      _lng = h.lng;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emit();
    });
  }

  @override
  void dispose() {
    _addr.dispose();
    _notes.dispose();
    _mapsLink.dispose();
    _companion.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(HomePickup(
      address: _addr.text,
      lat: _lat,
      lng: _lng,
      returnHome: _returnHome,
      companionName: _hasCompanion ? _companion.text.trim() : '',
      carrier: _carrier,
      notes: _notes.text,
    ));
  }

  /// "Usar mi ubicación actual": hoy devuelve coordenadas simuladas; con
  /// geolocator será el GPS real (ver services/location_service.dart).
  Future<void> _useLocation() async {
    final AppState state = AppScope.of(context, listen: false);
    setState(() => _locating = true);
    final GeoPoint? p = await state.locateMe();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null) {
        _lat = p.lat;
        _lng = p.lng;
        if (_addr.text.trim().isEmpty) _addr.text = 'Mi ubicación actual (${p.label})';
      }
    });
    _emit();
    if (p == null) toast(context, 'No pudimos obtener tu ubicación. Escribe tu dirección.');
  }

  /// Toma las coordenadas del enlace de Google Maps (o "lat, lng") pegado.
  void _applyMapsLink() {
    final String text = _mapsLink.text;
    final List<double>? ll = GeoParser.parse(text);
    if (ll == null) {
      toast(
        context,
        GeoParser.isShortLink(text)
            ? 'Ese enlace corto no trae coordenadas. Ábrelo, toca el pin y copia las coordenadas (ej. 21.1569, -100.9321).'
            : 'No encontramos coordenadas. Pega el enlace completo de Google Maps o "latitud, longitud".',
      );
      return;
    }
    setState(() {
      _lat = ll[0];
      _lng = ll[1];
      _mapsLink.clear();
    });
    _emit();
    toast(context, 'Ubicación exacta guardada');
  }

  Widget _question(String text) =>
      Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink));

  Widget _carrierChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final CarrierSize c in CarrierSize.values)
          ChoiceChip(
            label: Text(c.label),
            selected: _carrier == c,
            selectedColor: C.primary,
            backgroundColor: Colors.white,
            side: BorderSide(color: _carrier == c ? C.primary : C.line),
            labelStyle: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _carrier == c ? Colors.white : C.inkSoft,
            ),
            showCheckmark: false,
            onSelected: (_) {
              setState(() => _carrier = c);
              _emit();
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasCoords = _lat != null && _lng != null;
    final Trip? trip = hasCoords ? Trip.fromClinicTo(_lat!, _lng!) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        const AppBanner(
          text: 'Un chofer de la clínica pasará por tus mascotas unos minutos antes de la hora de tu cita.',
          icon: Icons.local_shipping_outlined,
        ),
        AppField(
          label: 'Dirección *',
          controller: _addr,
          hint: 'Calle, número, colonia',
          prefixIcon: Icons.place_outlined,
          onChanged: (_) => _emit(),
        ),
        AppButton(
          _locating ? 'Buscando tu ubicación…' : 'Usar mi ubicación actual',
          icon: Icons.my_location,
          kind: BtnKind.ghost,
          small: true,
          loading: _locating,
          onPressed: _locating ? null : _useLocation,
        ),
        AppField(
          label: 'O pega tu ubicación de Google Maps (opcional)',
          controller: _mapsLink,
          hint: 'Enlace de Google Maps o 21.1569, -100.9321',
          prefixIcon: Icons.link,
          suffix: IconButton(
            tooltip: 'Usar esta ubicación',
            icon: const Icon(Icons.check_circle_outline, color: C.primary),
            onPressed: _applyMapsLink,
          ),
        ),
        if (hasCoords)
          AppCard(
            color: C.goodSoft,
            borderColor: C.good,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle, size: 16, color: C.good),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Ubicación exacta: ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.good)),
                    ),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _lat = null;
                          _lng = null;
                        });
                        _emit();
                      },
                      child: const Text('Quitar',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.bad)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Desde la clínica: ${trip?.distanceLabel ?? ''} · ${trip?.durationLabel ?? ''} aprox.',
                    style: const TextStyle(fontSize: 12, color: C.inkSoft)),
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: () => runLaunch(
                    context,
                    ContactLauncher.openUrl(MapLinks.googleFromClinic(_addr.text, _lat, _lng)),
                    'No se pudo abrir Google Maps',
                  ),
                  child: const Text('Ver en Google Maps',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.primaryDark)),
                ),
              ],
            ),
          ),
        _question('Tamaño de transportadora *'),
        _carrierChips(),
        _question('¿Requiere regreso a domicilio?'),
        AppSegmented(
          options: const ['Sí', 'No'],
          index: _returnHome ? 0 : 1,
          onChanged: (int i) {
            setState(() => _returnHome = i == 0);
            _emit();
          },
        ),
        _question('¿Quién acompaña / recibe a la mascota?'),
        AppSegmented(
          options: const ['Una persona', 'No requiere'],
          index: _hasCompanion ? 0 : 1,
          onChanged: (int i) {
            setState(() => _hasCompanion = i == 0);
            _emit();
          },
        ),
        if (_hasCompanion)
          AppField(
            label: 'Nombre de quien acompaña / recibe',
            controller: _companion,
            hint: 'Ej. Mariana López',
            prefixIcon: Icons.person_outline,
            onChanged: (_) => _emit(),
          ),
        AppField(
          label: 'Notas al chofer (opcional)',
          controller: _notes,
          hint: 'Referencias del domicilio, portón, indicaciones…',
          maxLines: 3,
          onChanged: (_) => _emit(),
        ),
      ], 12),
    );
  }
}

/// Seguimiento visual del servicio a domicilio, en 4 pasos:
/// Solicitud enviada -> Chofer asignado -> En camino -> Concluido.
class HomeStepper extends StatelessWidget {
  const HomeStepper({super.key, required this.request});
  final HomeRequest request;

  Widget _stepRow(int n, String label, int progress, {String? sub, bool last = false}) {
    final bool done = n < progress || (n == progress && progress == 4);
    final bool current = n == progress && !done;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? C.good : (current ? C.primary : C.surface2),
                border: Border.all(color: done ? C.good : (current ? C.primary : C.line)),
              ),
              child: done
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
                  : Text('$n',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: current ? Colors.white : C.muted)),
            ),
            if (!last) Container(width: 2, height: 22, color: done ? C.good : C.line),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700, color: (done || current) ? C.ink : C.muted)),
                if (sub != null) Text(sub, style: const TextStyle(fontSize: 11.5, color: C.muted)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final HomeRequest r = request;
    if (r.status == HomeStatus.cancelado) {
      return const AppBanner(
        warn: true,
        icon: Icons.cancel_outlined,
        text: 'La recolección a domicilio fue cancelada junto con la cita.',
      );
    }
    final int p = r.status.progress;
    String step3 = 'En camino';
    String step3Sub = 'El chofer irá hacia tu domicilio';
    if (r.status == HomeStatus.enCamino) {
      step3Sub = 'El chofer va hacia tu domicilio';
    } else if (r.status == HomeStatus.enServicio) {
      step3 = 'El chofer llegó a tu domicilio';
      step3Sub = 'Tus mascotas están siendo recogidas';
    } else if (r.status == HomeStatus.regresando) {
      step3 = 'Regresando a la clínica';
      step3Sub = 'Tus mascotas vienen de regreso a la clínica';
    }
    final bool hasDriver = r.driverId != null;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_shipping_outlined, size: 18, color: C.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Seguimiento del chofer',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.ink)),
              ),
              Pill(r.status.label, kind: r.status == HomeStatus.concluido ? PillKind.good : PillKind.info),
            ],
          ),
          const SizedBox(height: 4),
          Text('Pasa por tus mascotas ${formatDateShort(r.date)} · ${minutesLabel(r.timeMinutes)}',
              style: const TextStyle(fontSize: 12, color: C.inkSoft)),
          const SizedBox(height: 14),
          _stepRow(1, 'Solicitud enviada', p, sub: 'Recepción la está revisando'),
          _stepRow(2, 'Chofer asignado', p,
              sub: hasDriver ? '${state.driverName(r.driverId)} · ${state.vehicleOf(r.driverId)}' : 'Pendiente'),
          _stepRow(3, step3, p, sub: step3Sub),
          _stepRow(4, 'Concluido', p, sub: 'Tus mascotas llegaron a la clínica', last: true),
        ],
      ),
    );
  }
}
