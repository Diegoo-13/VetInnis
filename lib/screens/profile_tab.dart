import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../logic/app_scope.dart';
import '../logic/app_state.dart';
import '../models/models.dart';
import '../services/camera_permission.dart';
import '../theme.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import '../widgets/clinic_sheets.dart';
import '../widgets/common.dart';
import '../widgets/contact_widgets.dart';
import 'forgot_password_screen.dart';

/// UN SOLO perfil para todos los roles: foto circular, nombre, correo,
/// teléfono, "Cambiar contraseña" y cerrar sesión. Según el rol se agregan
/// bloques extra (recordatorios del cliente, llamar a Recepción del chofer, o
/// los [extras] que pase el Administrador con los datos de la clínica).
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key, this.extras = const <Widget>[]});

  /// Bloques adicionales que se muestran antes de "Cuenta" (p. ej. datos de la clínica).
  final List<Widget> extras;

  bool get _hasCamera =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _pick(BuildContext context, ImageSource source) async {
    final AppState state = AppScope.of(context, listen: false);
    // Permiso explícito de cámara (Android) ANTES de abrir image_picker.
    if (source == ImageSource.camera && !await ensureCameraPermission(context)) return;
    if (!context.mounted) return;
    try {
      final XFile? file = await ImagePicker().pickImage(source: source, maxWidth: 800, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      state.setPhoto(bytes);
      if (context.mounted) toast(context, 'Foto de perfil actualizada');
    } catch (_) {
      if (context.mounted) toast(context, 'No se pudo abrir la ${source == ImageSource.camera ? 'cámara' : 'galería'}');
    }
  }

  void _photoSheet(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Foto de perfil',
          children: [
            if (_hasCamera)
              AppButton('Tomar foto', icon: Icons.photo_camera_outlined, onPressed: () {
                Navigator.pop(ctx);
                _pick(context, ImageSource.camera);
              }),
            AppButton('Elegir de la galería',
                icon: Icons.photo_library_outlined, kind: _hasCamera ? BtnKind.ghost : BtnKind.primary, onPressed: () {
              Navigator.pop(ctx);
              _pick(context, ImageSource.gallery);
            }),
            if (state.currentUser?.photoBytes != null)
              AppButton('Quitar foto', icon: Icons.delete_outline, kind: BtnKind.danger, onPressed: () {
                state.setPhoto(null);
                Navigator.pop(ctx);
              }),
            AppButton('Cancelar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  Widget _switchRow(String title, String desc, bool value, ValueChanged<bool> onChanged) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              Text(desc, style: const TextStyle(fontSize: 11.5, color: C.muted)),
            ],
          ),
        ),
        Switch(value: value, activeColor: C.primary, onChanged: onChanged),
      ],
    );
  }

  IconData _roleIcon(Role r) {
    switch (r) {
      case Role.cliente:
        return Icons.pets;
      case Role.recepcion:
        return Icons.support_agent;
      case Role.chofer:
        return Icons.local_shipping_outlined;
      case Role.admin:
        return Icons.admin_panel_settings_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final AppUser? u = state.currentUser;
    if (u == null) return const SizedBox.shrink();
    final Role role = u.role;

    return TabPage(
      header: const RootBar(title: 'Perfil'),
      children: [
        Center(
          child: GestureDetector(
            onTap: () => _photoSheet(context),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                UserAvatar(initials: u.initials, bytes: u.photoBytes, size: 96),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: C.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.photo_camera, size: 16, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Nombre completo + badge "Diego · Administrador".
        Column(
          children: [
            Text(
              u.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.ink),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: C.primarySoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: C.primary.withAlpha(90)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_roleIcon(role), size: 14, color: C.primaryDark),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${u.firstName} · ${role.label}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.primaryDark),
                    ),
                  ),
                ],
              ),
            ),
            if (role == Role.cliente) ...[
              const SizedBox(height: 6),
              Text(
                '${state.clientPets.length} mascota${state.clientPets.length == 1 ? '' : 's'} registrada${state.clientPets.length == 1 ? '' : 's'}',
                style: const TextStyle(fontSize: 12, color: C.muted),
              ),
            ],
          ],
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoList([
                InfoItem('Nombre', u.name),
                InfoItem('Correo', u.email),
                InfoItem('Teléfono', u.phone.isEmpty ? '—' : u.phone),
              ]),
              const SizedBox(height: 12),
              AppButton('Editar mis datos',
                  icon: Icons.edit_outlined,
                  kind: BtnKind.ghost,
                  small: true,
                  onPressed: () => showAppSheet<void>(context, const _EditProfileSheet())),
            ],
          ),
        ),
        if (role == Role.cliente) ...[
          const SectionLabel('Preferencias'),
          AppCard(
            child: _switchRow(
              'Recibir recordatorios',
              kReminderNotice,
              state.currentClient.receiveReminders,
              state.setReceiveReminders,
            ),
          ),
        ],
        ...extras,
        const SectionLabel('Cuenta'),
        AppButton('Cambiar contraseña',
            icon: Icons.lock_outline,
            kind: BtnKind.ghost,
            onPressed: () => showAppSheet<void>(context, const _PasswordSheet())),
        if (role == Role.cliente)
          AppButton('Contactar a la clínica',
              icon: Icons.phone_outlined, kind: BtnKind.ghost, onPressed: () => showClinicContactSheet(context)),
        if (role == Role.chofer) const ReceptionCallButton(),
        AppButton('Cerrar sesión', small: true, kind: BtnKind.danger, onPressed: state.logout),
      ],
    );
  }
}

// ======================= EDITAR DATOS =======================

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  TextEditingController? _name;
  TextEditingController? _email;
  TextEditingController? _phone;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name == null) {
      final AppUser u = AppScope.of(context, listen: false).currentUser!;
      _name = TextEditingController(text: u.name);
      _email = TextEditingController(text: u.email);
      _phone = TextEditingController(text: phoneDigits10(u.phone));
    }
  }

  @override
  void dispose() {
    _name?.dispose();
    _email?.dispose();
    _phone?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Editar mis datos',
      children: [
        AppField(label: 'Nombre', controller: _name),
        AppField(label: 'Correo', controller: _email, keyboardType: TextInputType.emailAddress),
        AppField(label: 'Teléfono', controller: _phone, keyboardType: TextInputType.phone),
        AppButton('Guardar', onPressed: () {
          final String? err = state.updateProfile(name: _name!.text, email: _email!.text, phone: _phone!.text);
          if (err != null) {
            toast(context, err);
            return;
          }
          final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
          Navigator.pop(context);
          msg.hideCurrentSnackBar();
          msg.showSnackBar(const SnackBar(content: Text('Datos actualizados')));
        }),
      ],
    );
  }
}

// ======================= CAMBIAR CONTRASEÑA =======================

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet();

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Cambiar contraseña',
      subtitle: Validators.passwordRule,
      children: [
        AppField(label: 'Contraseña actual', controller: _current, obscure: true),
        AppField(label: 'Nueva contraseña', controller: _next, obscure: true),
        AppField(label: 'Confirmar nueva contraseña', controller: _confirm, obscure: true),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            onPressed: () {
              final String email = state.currentUser?.email ?? '';
              final NavigatorState nav = Navigator.of(context);
              nav.pop(); // cierra la hoja
              nav.push(MaterialPageRoute<void>(
                builder: (_) => ForgotPasswordScreen(initialEmail: email),
              ));
            },
            child: const Text('¿Olvidaste tu contraseña actual?',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.primaryDark)),
          ),
        ),
        AppButton('Actualizar contraseña', onPressed: () {
          final String? err = state.changePassword(current: _current.text, next: _next.text, confirm: _confirm.text);
          if (err != null) {
            toast(context, err);
            return;
          }
          final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
          Navigator.pop(context);
          msg.hideCurrentSnackBar();
          msg.showSnackBar(const SnackBar(content: Text('Contraseña actualizada')));
        }),
      ],
    );
  }
}
