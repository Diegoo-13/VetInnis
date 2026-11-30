import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../theme.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';

/// "Olvidé mi contraseña": 1) se pide el correo (Supabase envía el correo con la
/// plantilla de INNIS), 2) se escribe el código de 8 dígitos del correo y la
/// nueva contraseña.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  /// Correo ya escrito (cuando se llega desde Perfil > Cambiar contraseña).
  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _step = 0; // 0 = correo, 1 = código + nueva contraseña
  bool _busy = false;
  late final TextEditingController _email = TextEditingController(text: widget.initialEmail ?? '');
  final TextEditingController _code = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  final TextEditingController _pass2 = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _busy = true);
    final String? err = await state.requestPasswordReset(_email.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err == null) _step = 1;
    });
    if (err != null) toast(context, err);
  }

  Future<void> _reset() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _busy = true);
    final String? err = await state.resetPasswordWithOtp(
      email: _email.text,
      code: _code.text,
      next: _pass.text,
      confirm: _pass2.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _busy = false);
      toast(context, err);
      return;
    }
    final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    msg.hideCurrentSnackBar();
    msg.showSnackBar(SnackBar(
      content: Text(widget.initialEmail == null
          ? 'Contraseña actualizada. Ya puedes iniciar sesión.'
          : 'Contraseña actualizada.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: 'Recuperar contraseña',
      subtitle: 'Paso ${_step + 1} de 2',
      children: _step == 0
          ? [
              const AppBanner(
                text: 'Escribe el correo de tu cuenta. Te enviaremos un código de 8 dígitos para crear una contraseña nueva.',
                icon: Icons.mark_email_unread_outlined,
              ),
              AppField(
                label: 'Correo electrónico',
                controller: _email,
                hint: 'correo@ejemplo.com',
                keyboardType: TextInputType.emailAddress,
              ),
              AppButton(_busy ? 'Enviando…' : 'Enviar código', loading: _busy, onPressed: _busy ? null : _sendCode),
            ]
          : [
              const AppBanner(
                text: 'Si el correo está registrado, te enviamos un código de 8 dígitos. Revisa también tu carpeta de spam.',
                icon: Icons.mark_email_read_outlined,
              ),
              AppField(label: 'Código de 8 dígitos', controller: _code, hint: '12345678', keyboardType: TextInputType.number),
              AppField(label: 'Nueva contraseña', controller: _pass, hint: 'Mínimo 8 caracteres', obscure: true),
              const Text(Validators.passwordRule, style: TextStyle(fontSize: 11, color: C.muted)),
              AppField(label: 'Confirmar contraseña', controller: _pass2, obscure: true),
              AppButton(_busy ? 'Guardando…' : 'Restablecer contraseña', loading: _busy, onPressed: _busy ? null : _reset),
              AppButton('Usar otro correo', kind: BtnKind.ghost, small: true, onPressed: () => setState(() => _step = 0)),
            ],
    );
  }
}
