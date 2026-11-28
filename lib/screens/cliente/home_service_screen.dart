import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';
import '../../widgets/home_widgets.dart';
import 'appt_detail_screen.dart';
import 'booking_screen.dart';

/// Servicio a domicilio del cliente: seguimiento del chofer de cada recolección
/// y acceso para solicitar una nueva. Una recolección SIEMPRE va ligada a una
/// cita (tiene su folio): se pide al agendar, con la opción "Recolección a
/// domicilio".
class HomeServiceScreen extends StatelessWidget {
  const HomeServiceScreen({super.key, this.petId});
  final String? petId;

  void _request(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => BookingScreen(petId: petId, startWithHome: true)),
    );
  }

  Widget _requestCard(BuildContext context, AppState state, HomeRequest r) {
    final Appointment? a = state.appointmentById(r.appointmentId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        AppCard(
          onTap: a == null
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => ClienteApptDetailScreen(apptId: a.id)),
                  ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.petsLabelFor(r.petIds),
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                    Text(r.reason, style: const TextStyle(fontSize: 12, color: C.inkSoft)),
                    Text(r.addr, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  ],
                ),
              ),
              FolioBadge(folioLabel(r.appointmentId)),
            ],
          ),
        ),
        HomeStepper(request: r),
      ], 10),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final List<HomeRequest> list = state.clientHomeRequests();
    return DetailScaffold(
      title: 'Servicio a domicilio',
      subtitle: 'Seguimiento de tus recolecciones',
      bottom: AppButton('Solicitar recolección', icon: Icons.add, onPressed: () => _request(context)),
      children: [
        if (list.isEmpty)
          EmptyState(
            icon: Icons.local_shipping_outlined,
            title: 'Aún no tienes recolecciones',
            message: 'Cuando agendes una cita con "Recolección a domicilio", aquí verás en qué va el chofer.',
            action: AppButton('Solicitar recolección', small: true, onPressed: () => _request(context)),
          ),
        for (final HomeRequest r in list) _requestCard(context, state, r),
        if (list.any((HomeRequest r) => r.status.isOpen)) const ReceptionCallButton(),
      ],
    );
  }
}
