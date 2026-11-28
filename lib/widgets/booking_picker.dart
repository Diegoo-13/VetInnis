import 'package:flutter/material.dart';

import '../logic/app_state.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/formatters.dart';
import 'common.dart';
import 'pet_avatar.dart';

/// Selector de "Mascotas + Servicios" de una cita.
///
///  - Primero se marcan con casillas (checkbox) las mascotas que vienen. La lista
///    es dinámica: sale de las mascotas registradas del cliente.
///  - Debajo de cada mascota marcada aparecen las casillas de servicios para ella.
///  - Sigue siendo UNA sola cita (un solo folio); cada mascota + servicio será una
///    línea del detalle.
///
/// Lo usan el Cliente (agendar) y Recepción (nueva cita).
class PetServicesPicker extends StatefulWidget {
  const PetServicesPicker({
    super.key,
    required this.pets,
    required this.services,
    required this.onChanged,
    this.initialPetId,
  });

  final List<Pet> pets;
  final List<Service> services;

  /// Devuelve las selecciones completas y si TODAS las mascotas marcadas ya
  /// tienen al menos un servicio.
  final void Function(List<BookingItem> items, bool complete) onChanged;
  final String? initialPetId;

  @override
  State<PetServicesPicker> createState() => _PetServicesPickerState();
}

class _PetServicesPickerState extends State<PetServicesPicker> {
  /// mascota marcada -> servicios marcados para ella.
  final Map<String, Set<String>> _selected = <String, Set<String>>{};

  @override
  void initState() {
    super.initState();
    final String? first = widget.initialPetId ?? (widget.pets.length == 1 ? widget.pets.first.id : null);
    if (first != null && widget.pets.any((Pet p) => p.id == first)) {
      _selected[first] = <String>{};
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _emit());
  }

  bool get _complete =>
      _selected.isNotEmpty && _selected.values.every((Set<String> ids) => ids.isNotEmpty);

  void _emit() {
    final List<BookingItem> items = <BookingItem>[];
    for (final Pet p in widget.pets) {
      final Set<String>? ids = _selected[p.id];
      if (ids == null || ids.isEmpty) continue;
      // Se conserva el orden del catálogo para que la visita sea predecible.
      final List<String> ordered = widget.services
          .where((Service s) => ids.contains(s.id))
          .map((Service s) => s.id)
          .toList();
      items.add(BookingItem(petId: p.id, serviceIds: ordered));
    }
    widget.onChanged(items, _complete);
  }

  void _update(VoidCallback change) {
    setState(change);
    _emit();
  }

  Widget _petRow(Pet p) {
    final bool on = _selected.containsKey(p.id);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _update(() {
        if (on) {
          _selected.remove(p.id);
        } else {
          _selected[p.id] = <String>{};
        }
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: on,
              activeColor: C.primary,
              visualDensity: VisualDensity.compact,
              onChanged: (bool? v) => _update(() {
                if (v == true) {
                  _selected[p.id] = <String>{};
                } else {
                  _selected.remove(p.id);
                }
              }),
            ),
            PetAvatar.of(p, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  Text('${p.species} · ${p.breed}', style: const TextStyle(fontSize: 11.5, color: C.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _servicesCard(Pet p) {
    final Set<String> ids = _selected[p.id]!;
    return AppCard(
      borderColor: ids.isEmpty ? C.warn : C.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Servicios para ${p.name}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          if (ids.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('Marca al menos un servicio.', style: TextStyle(fontSize: 11.5, color: C.warn)),
            ),
          const SizedBox(height: 6),
          for (final Service s in widget.services)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _update(() {
                if (!ids.add(s.id)) ids.remove(s.id);
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Checkbox(
                      value: ids.contains(s.id),
                      activeColor: C.primary,
                      visualDensity: VisualDensity.compact,
                      onChanged: (bool? v) => _update(() {
                        if (v == true) {
                          ids.add(s.id);
                        } else {
                          ids.remove(s.id);
                        }
                      }),
                    ),
                    Icon(s.icon, size: 16, color: C.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    ServicePrice(s, suffix: ' · ${s.minutes == 0 ? 'variable' : '${s.minutes} min'}'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pets.isEmpty) {
      return const EmptyState(
        icon: Icons.pets,
        title: 'Aún no tienes mascotas registradas',
        message: 'Ve a la pestaña Mascotas, registra a tu compañero y regresa para agendar su cita.',
      );
    }
    final List<Pet> chosen = widget.pets.where((Pet p) => _selected.containsKey(p.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('¿Qué mascotas vienen?'),
        const SizedBox(height: 6),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(children: [for (final Pet p in widget.pets) _petRow(p)]),
        ),
        if (chosen.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Marca una o varias mascotas para elegir sus servicios.',
                style: TextStyle(fontSize: 11.5, color: C.muted)),
          ),
        for (final Pet p in chosen) ...[
          const SizedBox(height: 12),
          _servicesCard(p),
        ],
      ],
    );
  }
}

/// Resumen de costo y tiempo total de una selección.
class TotalsCard extends StatelessWidget {
  const TotalsCard({super.key, required this.price, required this.minutes, this.note});
  final int price;
  final int minutes;
  final String? note;

  static String durationLabel(int minutes) {
    if (minutes < 60) return '$minutes min';
    final int h = minutes ~/ 60;
    final int m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: C.primarySoft,
      borderColor: C.primarySoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Costo total', style: TextStyle(fontSize: 11.5, color: C.inkSoft)),
                    Text(money(price), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.primaryDark)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tiempo total', style: TextStyle(fontSize: 11.5, color: C.inkSoft)),
                    Text(durationLabel(minutes),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.primaryDark)),
                  ],
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 6),
            Text(note!, style: const TextStyle(fontSize: 11.5, color: C.inkSoft)),
          ],
        ],
      ),
    );
  }
}
