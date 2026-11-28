import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/contact_launcher.dart';
import '../utils/formatters.dart';
import 'common.dart';
import 'contact_widgets.dart';

/// Hoja de "Urgencias y guardia": médicos de guardia y contacto directo a la clínica.
void showUrgenciasSheet(BuildContext context) {
  final state = AppScope.of(context, listen: false);
  final DateTime now = DateTime.now();
  final guardNow = state.guardDoctorNow;
  final guardTonight = state.guardDoctorOn(now);
  final List<Doctor> guards = <Doctor>[
    if (guardNow != null) guardNow,
    if (guardTonight != null && guardTonight.id != guardNow?.id) guardTonight,
  ];
  showAppSheet<void>(
    context,
    Builder(builder: (BuildContext ctx) {
      return SheetBody(
        title: 'Urgencias y guardia',
        subtitle: 'Atendemos todos los días de 8:00 am a 9:00 pm. Guardia nocturna (hasta las 8:00 am):',
        children: [
          if (guards.isEmpty)
            const Text('Hoy no hay médico de guardia registrado.', style: TextStyle(fontSize: 12.5, color: C.muted)),
          for (final d in guards)
            AppCard(
              child: Row(
                children: [
                  const Icon(Icons.medical_services_outlined, color: C.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        Text('${d.especialidad} · ${d.id == guardNow?.id ? 'De guardia ahora' : 'Guardia de esta noche'} (${d.guardsLabel})', style: const TextStyle(fontSize: 12, color: C.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          AppButton(
            'Llamar a urgencias · ${state.clinic.phone}',
            icon: Icons.phone_outlined,
            onPressed: () {
              callPhone(context, state.clinic.phone);
              Navigator.pop(ctx);
            },
          ),
          AppButton(
            'WhatsApp · ${state.clinic.whatsapp}',
            icon: Icons.chat_outlined,
            kind: BtnKind.accent,
            onPressed: () {
              openWhatsApp(context, state.clinic.whatsapp, 'Hola, tengo una urgencia con mi mascota.');
              Navigator.pop(ctx);
            },
          ),
          AppButton('Cerrar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
        ],
      );
    }),
  );
}

/// Hoja con teléfono, WhatsApp y correo de la clínica (editables desde Administrador).
void showClinicContactSheet(BuildContext context) {
  final state = AppScope.of(context, listen: false);
  showAppSheet<void>(
    context,
    Builder(builder: (BuildContext ctx) {
      return SheetBody(
        title: 'Contactar a la clínica',
        children: [
          AppCard(
            child: InfoList([
              InfoItem('Teléfono', state.clinic.phone),
              InfoItem('WhatsApp', state.clinic.whatsapp),
              InfoItem('Correo', state.clinic.email),
              const InfoItem('Horario', kClinicHoursLabel),
              if (state.clinic.address.isNotEmpty) InfoItem('Dirección', state.clinic.address),
            ]),
          ),
          AppButton('Llamar', icon: Icons.phone_outlined, onPressed: () {
            callPhone(context, state.clinic.phone);
            Navigator.pop(ctx);
          }),
          AppButton('WhatsApp', icon: Icons.chat_outlined, kind: BtnKind.accent, onPressed: () {
            openWhatsApp(context, state.clinic.whatsapp, ContactMessages.toReception(state.currentFirstName));
            Navigator.pop(ctx);
          }),
          AppButton('Enviar correo', kind: BtnKind.ghost, onPressed: () {
            runLaunch(context, ContactLauncher.email(state.clinic.email, subject: 'Consulta VetInnis'),
                'No se pudo abrir el correo');
            Navigator.pop(ctx);
          }),
          AppButton('Cerrar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
        ],
      );
    }),
  );
}
