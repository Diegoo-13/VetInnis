import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import 'admin_sheets.dart';

/// Pestaña 3 del Administrador: lista de servicios; ajustar duración, costo,
/// descuentos individuales y el DESCUENTO MASIVO (mismo % para todos, con
/// fecha límite) junto al ajuste porcentual de precios.
class AdminServicesTab extends StatelessWidget {
  const AdminServicesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    return TabPage(
      header: const RootBar(title: 'Servicios'),
      children: [
        if (state.activeDiscountCount > 0)
          AppBanner(
            icon: Icons.local_offer_outlined,
            bold: 'Promoción activa:',
            text: '${state.activeDiscountCount} servicio${state.activeDiscountCount == 1 ? '' : 's'} con descuento vigente. '
                'Se muestra el precio original tachado y el promocional.',
          ),
        Row(
          children: [
            Expanded(
              child: AppButton('Descuento masivo',
                  icon: Icons.local_offer_outlined,
                  kind: BtnKind.accent,
                  small: true,
                  onPressed: () => showAppSheet<void>(context, const BulkDiscountSheet())),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton('Ajuste de precios',
                  icon: Icons.trending_up,
                  kind: BtnKind.ghost,
                  small: true,
                  onPressed: () => showAppSheet<void>(context, const PriceSheet())),
            ),
          ],
        ),
        AdminSectionHeader('Servicios y costos', onAdd: () => showAppSheet<void>(context, const ServiceSheet())),
        for (final Service s in state.services)
          AdminRow(
            title: s.label,
            subtitle: s.minutes == 0 ? 'Duración variable (se agenda 30 min)' : '${s.minutes} min',
            badge: s.hasActiveDiscount()
                ? Pill('-${s.discountPct}% hasta ${formatDateShort(s.discountUntil!)}', kind: PillKind.good)
                : (s.discountPct != null ? const Pill('Descuento vencido', kind: PillKind.neutral) : null),
            // Precio original tachado + precio con descuento cuando está vigente.
            footer: ServicePrice(s, fontSize: 13),
            onEdit: () => showAppSheet<void>(context, ServiceSheet(service: s)),
            onDelete: () {
              final String? err = state.deleteService(s.id);
              toast(context, err ?? 'Servicio eliminado');
            },
          ),
      ],
    );
  }
}
