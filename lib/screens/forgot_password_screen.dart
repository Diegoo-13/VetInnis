import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../theme.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';

/// "Olvidé mi contraseña": 1) se pide el correo, 2) se escribe el código OTP
/// y la nueva contraseña. Como todavía no hay servidor de correo, el código se
/// muestra en pantalla (SOLO en el prototipo).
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
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    final String? err = state.requestPasswordReset(_email.text);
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
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    final String? err = state.resetPasswordWithOtp(
      email: _email.text,
      code: _code.text,
      next: _pass.text,
      confirm: _pass2.text,
    );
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
    final state = AppScope.of(context);
    final String? preview = _step == 1 ? state.otpPreviewFor(_email.text) : null;
    return DetailScaffold(
      title: 'Recuperar contraseña',
      subtitle: 'Paso ${_step + 1} de 2',
      children: _step == 0
          ? [
              const AppBanner(
                text: 'Escribe el correo de tu cuenta. Te enviaremos un código de 6 dígitos para crear una contraseña nueva.',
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
                text: 'Si el correo está registrado, te enviamos un código. El código vence en 10 minutos.',
                icon: Icons.mark_email_read_outlined,
              ),
              if (preview != null)
                AppCard(
                  color: C.warnSoft,
                  borderColor: C.warn,
                  child: Column(
                    children: [
                      const Text('Código de prueba (simulado)', style: TextStyle(fontSize: 11.5, color: C.inkSoft)),
                      const SizedBox(height: 4),
                      Text(preview,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 6, color: C.ink)),
                      const SizedBox(height: 4),
                      const Text('En la versión real este código llega por correo.',
                          style: TextStyle(fontSize: 11, color: C.muted)),
                    ],
                  ),
                ),
              AppField(label: 'Código de 6 dígitos', controller: _code, hint: '123456', keyboardType: TextInputType.number),
              AppField(label: 'Nueva contraseña', controller: _pass, hint: 'Mínimo 8 caracteres', obscure: true),
              const Text(Validators.passwordRule, style: TextStyle(fontSize: 11, color: C.muted)),
              AppField(label: 'Confirmar contraseña', controller: _pass2, obscure: true),
              AppButton(_busy ? 'Guardando…' : 'Restablecer contraseña', loading: _busy, onPressed: _busy ? null : _reset),
              AppButton('Usar otro correo', kind: BtnKind.ghost, small: true, onPressed: () => setState(() => _step = 0)),
            ],
    );
  }
}
