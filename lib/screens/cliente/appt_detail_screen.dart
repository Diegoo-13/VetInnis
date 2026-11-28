import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/booking_picker.dart';
import '../../widgets/common.dart';
import '../../widgets/contact_widgets.dart';
import '../../widgets/home_widgets.dart';
import '../../widgets/pet_avatar.dart';
import 'booking_screen.dart';

/// Detalle de una cita para el CLIENTE: mascotas, servicios, costo y tiempo
/// total, estado, y los botones Cancelar / Reprogramar. No muestra médico ni
/// consultorio (los asigna Recepción internamente).
class ClienteApptDetailScreen extends StatelessWidget {
  const ClienteApptDetailScreen({super.key, required this.apptId});
  final int apptId;

  void _confirmCancel(BuildContext context) {
    final state = AppScope.of(context, listen: false);
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: '¿Cancelar esta cita?',
          subtitle: 'El horario quedará libre para otros pacientes. Podrás agendar una nueva cuando quieras.',
          children: [
            AppButton('Sí, cancelar cita', kind: BtnKind.danger, onPressed: () {
              final String? err = state.cancelAppointment(apptId);
              Navigator.pop(ctx);
              toast(context, err ?? 'Cita cancelada. El horario quedó libre.');
            }),
            AppButton('Mantener cita', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  /// Recepción propuso otro horario: el cliente lo acepta o lo rechaza.
  Widget _proposalCard(BuildContext context, AppState state, Appointment a) {
    final DateTime when = a.proposedAt!;
    return AppCard(
      color: C.warnSoft,
      borderColor: C.warn,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          const Text('Recepción te propone otro horario',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.ink)),
          Text(
            'No hay espacio a las ${timeLabel(a.scheduledAt)}. Nueva opción: '
            '${formatDateLong(when)} a las ${timeLabel(when)}'
            '${a.proposedDoctorId == null ? '' : ' con ${state.doctorName(a.proposedDoctorId)}'}.',
            style: const TextStyle(fontSize: 12.5, color: C.inkSoft),
          ),
          Row(
            children: [
              Expanded(
                child: AppButton('Rechazar', kind: BtnKind.ghost, small: true, onPressed: () {
                  final String? err = state.rejectProposal(a.id);
                  toast(context, err ?? 'Avisamos a Recepción: te contactarán para otro horario.');
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton('Aceptar', small: true, onPressed: () {
                  final String? err = state.acceptProposal(a.id);
                  toast(context, err ?? 'Listo: tu cita quedó el ${formatDateShort(when)} a las ${timeLabel(when)}.');
                }),
              ),
            ],
          ),
        ], 8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final Appointment? a = state.appointmentById(apptId);
    if (a == null) {
      return const DetailScaffold(title: 'Cita', children: [Text('La cita ya no existe.')]);
    }
    final Pet? firstPet = state.petById(a.petIds.isEmpty ? '' : a.petIds.first);
    final bool editable = a.isActive && a.end.isAfter(DateTime.now());
    // Regla de cancelación: con el chofer "En camino" o la mascota "En sala de
    // espera" el cliente ya no puede cancelar ni reprogramar.
    final String? lock = editable ? state.clientLockReason(a) : null;
    final HomeRequest? home = state.homeRequestOf(a);

    final List<Widget> perPet = <Widget>[];
    for (final String petId in a.petIds) {
      final Pet? p = state.petById(petId);
      perPet.add(AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                PetAvatar.of(p, size: 30),
                const SizedBox(width: 10),
                Text(p?.name ?? 'Mascota', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            for (final AppointmentDetail d in a.detailsForPet(petId))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_outline, size: 15, color: C.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(state.serviceLabel(d.serviceId), style: const TextStyle(fontSize: 13))),
                    Text('${money(d.price)} · ${d.minutes} min', style: const TextStyle(fontSize: 12, color: C.muted)),
                  ],
                ),
              ),
          ],
        ),
      ));
    }

    return DetailScaffold(
      title: 'Detalle de la cita',
      subtitle: formatDateLong(a.scheduledAt),
      bottom: editable
          ? Row(
              children: [
                Expanded(
                  child: AppButton('Cancelar cita',
                      kind: BtnKind.danger, onPressed: lock != null ? null : () => _confirmCancel(context)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton('Reprogramar', onPressed: lock != null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => BookingScreen(rescheduleId: a.id)),
                          );
                        }),
                ),
              ],
            )
          : null,
      children: [
        // Folio: lo más importante para el cliente (Recepción busca la cita con él).
        AppCard(
          color: C.primarySoft,
          borderColor: C.primary,
          child: Column(
            children: [
              const Text('Tu folio de cita', style: TextStyle(fontSize: 12, color: C.inkSoft)),
              const SizedBox(height: 4),
              Text('Folio ${a.folio}',
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: C.primaryDark, letterSpacing: 1)),
              const SizedBox(height: 4),
              const Text('Guárdalo: con este número Recepción encuentra tu cita al instante.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: C.inkSoft)),
            ],
          ),
        ),
        if (lock != null) AppBanner(text: lock, warn: true, icon: Icons.lock_outline),
        if (a.hasPendingProposal) _proposalCard(context, state, a),
        if (a.isActive && a.proposalAnswer == ProposalAnswer.rechazada)
          const AppBanner(
            icon: Icons.info_outline,
            text: 'Rechazaste el horario propuesto. Recepción te contactará para acordar otro.',
          ),
        if (a.preferredDoctorId != null)
          AppBanner(
            icon: Icons.medical_services_outlined,
            warn: state.doctorDiffersFromPreferred(a),
            text: state.doctorDiffersFromPreferred(a)
                ? 'Pediste con ${state.doctorName(a.preferredDoctorId)}, pero no tenía espacio: '
                    'te atenderá otro médico. Si prefieres esperar a tu médico, llama a Recepción.'
                : 'Médico que elegiste: ${state.doctorName(a.preferredDoctorId)}.',
          ),
        if (a.autoConcluded)
          const AppBanner(icon: Icons.task_alt, text: 'La cita se concluyó automáticamente al terminar su horario.'),
        HeroCard(
          child: Row(
            children: [
              PetAvatar.of(firstPet, size: 52, square: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.petsLabel(a),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(state.servicesLabel(a),
                        style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5)),
                  ],
                ),
              ),
              Pill(a.status.label, kind: apptPillKind(a.status)),
            ],
          ),
        ),
        AppCard(
          child: InfoList([
            InfoItem('Fecha', formatDateLong(a.scheduledAt)),
            InfoItem('Hora', '${timeLabel(a.scheduledAt)} – ${timeLabel(a.end)}'),
            InfoItem('Solicitada', formatDateShort(a.requestedAt)),
            if (a.rescheduledFrom != null)
              InfoItem('Reprogramada desde', formatDateShort(a.rescheduledFrom!)),
          ]),
        ),
        const SectionLabel('Servicios'),
        ...perPet,
        TotalsCard(price: a.totalPrice, minutes: a.totalMinutes),
        const AppBanner(text: kPaymentNotice, icon: Icons.storefront_outlined),
        if (home != null) ...[
          const SectionLabel('Recolección a domicilio'),
          HomeStepper(request: home),
          AppCard(
            child: InfoList([
              InfoItem('Dirección', home.addr),
              InfoItem('Transportadora', home.carrier.label),
              InfoItem('Regreso a domicilio', home.returnHome ? 'Sí' : 'No'),
              InfoItem('Acompaña / recibe', home.companionLabel),
              if (home.notes.isNotEmpty) InfoItem('Notas al chofer', home.notes),
            ]),
          ),
          if (home.status.isOpen) const ReceptionCallButton(),
        ],
        if (a.status == ApptStatus.pendiente || a.status == ApptStatus.reprogramada)
          const AppBanner(text: 'Recepción está revisando tu cita y pronto te la confirmará.', icon: Icons.hourglass_top),
        if (editable)
          AppCard(
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Recordarme esta cita', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      Text(kReminderNotice, style: TextStyle(fontSize: 11.5, color: C.muted)),
                    ],
                  ),
                ),
                Switch(
                  value: a.reminderOn,
                  activeColor: C.primary,
                  onChanged: (bool v) => state.setApptReminder(a.id, v),
                ),
              ],
            ),
          ),
        if (!editable)
          AppBanner(
            text: a.status == ApptStatus.cancelada
                ? 'Esta cita fue cancelada. Puedes agendar una nueva cuando quieras.'
                : 'Esta cita ya no admite cambios.',
            icon: Icons.info_outline,
          ),
      ],
    );
  }
}
