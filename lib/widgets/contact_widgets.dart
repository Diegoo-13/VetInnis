import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../theme.dart';
import '../utils/contact_launcher.dart';
import 'common.dart';

// =============================================================================
// Widgets de contacto.
//  - Cliente y Chofer: SOLO [ReceptionCallButton] ("Llamar a Recepción").
//  - Recepción: [ContactButtons] / [showContactSheet] para llamar o escribir
//    por WhatsApp (mensaje prellenado) al cliente y al chofer.
// =============================================================================

/// Ejecuta una acción de url_launcher y avisa si no se pudo abrir.
Future<void> runLaunch(BuildContext context, Future<bool> action, String failMessage) async {
  final bool ok = await action;
  if (!ok && context.mounted) toast(context, failMessage);
}

Future<void> callPhone(BuildContext context, String phone) =>
    runLaunch(context, ContactLauncher.call(phone), 'No se pudo abrir el teléfono. Marca $phone');

Future<void> openWhatsApp(BuildContext context, String phone, String message) =>
    runLaunch(context, ContactLauncher.whatsapp(phone, message), 'No se pudo abrir WhatsApp');

/// Botón "Llamar a Recepción": lo único que ven el Cliente y el Chofer para
/// pedir ayuda. Marca al teléfono de la clínica.
class ReceptionCallButton extends StatelessWidget {
  const ReceptionCallButton({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) {
    final String phone = AppScope.of(context).receptionPhone;
    return AppButton(
      'Llamar a Recepción',
      icon: Icons.support_agent,
      kind: BtnKind.ghost,
      small: small,
      onPressed: () => callPhone(context, phone),
    );
  }
}

/// Dos botones: Llamar y WhatsApp (con mensaje prellenado). Solo se usa en
/// pantallas de Recepción.
class ContactButtons extends StatelessWidget {
  const ContactButtons({super.key, required this.phone, required this.message, this.callLabel = 'Llamar'});
  final String phone;
  final String message;
  final String callLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: AppButton(callLabel,
              icon: Icons.phone_outlined, kind: BtnKind.ghost, small: true, onPressed: () => callPhone(context, phone)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AppButton('WhatsApp',
              icon: Icons.chat_outlined, kind: BtnKind.success, small: true, onPressed: () => openWhatsApp(context, phone, message)),
        ),
      ],
    );
  }
}

/// Hoja de contacto de Recepción hacia un cliente o chofer.
void showContactSheet(
  BuildContext context, {
  required String title,
  required String name,
  required String phone,
  required String message,
  String? detail,
}) {
  showAppSheet<void>(
    context,
    Builder(builder: (BuildContext ctx) {
      return SheetBody(
        title: title,
        subtitle: detail,
        children: [
          AppCard(
            child: InfoList([
              InfoItem('Nombre', name),
              InfoItem('Teléfono', phone),
            ]),
          ),
          const Text('Mensaje de WhatsApp (prellenado)',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.muted)),
          Text(message, style: const TextStyle(fontSize: 12.5, height: 1.4, color: C.inkSoft)),
          AppButton('Llamar', icon: Icons.phone_outlined, onPressed: () {
            callPhone(context, phone);
            Navigator.pop(ctx);
          }),
          AppButton('WhatsApp', icon: Icons.chat_outlined, kind: BtnKind.accent, onPressed: () {
            openWhatsApp(context, phone, message);
            Navigator.pop(ctx);
          }),
          AppButton('Cerrar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
        ],
      );
    }),
  );
}
