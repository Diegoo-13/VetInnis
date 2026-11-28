import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';

/// Primer inicio de sesión de un empleado creado por el Administrador: debe
/// cambiar la contraseña provisional antes de entrar a su panel.
class ForcePasswordScreen extends StatefulWidget {
  const ForcePasswordScreen({super.key});

  @override
  State<ForcePasswordScreen> createState() => _ForcePasswordScreenState();
}

class _ForcePasswordScreenState extends State<ForcePasswordScreen> {
  bool _busy = false;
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

  Future<void> _save() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    final String? err = state.changePassword(current: _current.text, next: _next.text, confirm: _confirm.text);
    if (err != null) {
      setState(() => _busy = false);
      toast(context, err);
    }
    // Si salió bien, mustChangePassword queda en false y _Root abre el panel.
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return DetailScaffold(
      title: 'Crea tu contraseña',
      subtitle: 'Es tu primer acceso',
      showBack: false,
      children: [
        const AppBanner(
          text: 'El Administrador te dio una contraseña provisional. Cámbiala por una propia para continuar.',
          icon: Icons.lock_reset,
        ),
        AppField(label: 'Contraseña provisional', controller: _current, obscure: true),
        AppField(label: 'Nueva contraseña', controller: _next, hint: 'Mínimo 8 caracteres', obscure: true),
        const Text(Validators.passwordRule, style: TextStyle(fontSize: 11, color: Color(0xFF6B7690))),
        AppField(label: 'Confirmar nueva contraseña', controller: _confirm, obscure: true),
        AppButton(_busy ? 'Guardando…' : 'Guardar y continuar', loading: _busy, onPressed: _busy ? null : _save),
        AppButton('Cerrar sesión', kind: BtnKind.ghost, small: true, onPressed: state.logout),
      ],
    );
  }
}
