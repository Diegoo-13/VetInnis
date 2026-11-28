import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../profile_tab.dart';
import 'admin_sheets.dart';

/// Pestaña 4 del Administrador: el MISMO perfil universal + una tarjeta con los
/// datos de contacto de la clínica (que ven Cliente y Chofer para llamar).
class AdminProfileTab extends StatelessWidget {
  const AdminProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final ClinicInfo c = state.clinic;
    return ProfileTab(extras: [
      const SectionLabel('Contacto de la clínica'),
      AppCard(
        child: InfoList([
          InfoItem('Nombre', c.name),
          InfoItem('Dirección', c.address.isEmpty ? '—' : c.address),
          InfoItem('Teléfono (Recepción)', c.phone),
          InfoItem('WhatsApp', c.whatsapp),
          InfoItem('Correo', c.email),
          const InfoItem('Horario', kClinicHoursLabel),
        ]),
      ),
      const AppBanner(
        text: 'Cliente y Chofer llaman a este teléfono cuando necesitan a Recepción.',
        icon: Icons.support_agent,
      ),
      AppButton('Editar datos de la clínica',
          icon: Icons.edit_outlined, kind: BtnKind.ghost, onPressed: () => showAppSheet<void>(context, const ClinicSheet())),
    ]);
  }
}
