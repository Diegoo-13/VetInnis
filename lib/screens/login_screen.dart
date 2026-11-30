import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../theme.dart';
import '../utils/validators.dart';
import '../widgets/common.dart';
import '../widgets/innis_logo.dart';
import '../widgets/vet_loading_skeleton.dart';
import 'forgot_password_screen.dart';

/// Acceso por correo y contraseña. NO hay selector de rol: la cuenta ya trae su
/// rol y la app abre el panel correspondiente (Cliente, Recepción, Chofer o
/// Administrador). El registro de la app solo crea clientes.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int _mode = 0; // 0 = iniciar sesión, 1 = registrarme
  bool _busy = false; // anti-spam: bloquea el botón mientras se valida

  /// true después del primer intento de registro: se muestran los errores
  /// debajo de cada campo (correo, teléfono y contraseña).
  bool _regTried = false;

  final TextEditingController _email = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  final TextEditingController _regName = TextEditingController();
  final TextEditingController _regEmail = TextEditingController();
  final TextEditingController _regPhone = TextEditingController();
  final TextEditingController _regPass = TextEditingController();
  final TextEditingController _regPass2 = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _regName.dispose();
    _regEmail.dispose();
    _regPhone.dispose();
    _regPass.dispose();
    _regPass2.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _busy = true);
    final String? err = await state.login(_email.text, _pass.text);
    if (!mounted) return;
    // Si entró bien, _Root cambia de pantalla según el rol (la cuenta ya trae su rol).
    setState(() => _busy = false);
    if (err != null) toast(context, err);
  }

  // Validaciones del registro (la misma regla vuelve a revisarse en AppState).
  String? get _emailErr => Validators.isEmail(_regEmail.text) ? null : 'Correo no válido (ej. nombre@dominio.com)';
  String? get _phoneErr => Validators.isPhone(_regPhone.text) ? null : 'Escribe exactamente 10 dígitos';
  String? get _passErr => Validators.passwordError(_regPass.text);
  String? get _pass2Err => _regPass2.text == _regPass.text ? null : 'Las contraseñas no coinciden';

  Future<void> _doRegister() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _regTried = true);
    if (_regName.text.trim().isEmpty || _emailErr != null || _phoneErr != null || _passErr != null || _pass2Err != null) {
      toast(context, 'Revisa los campos marcados en rojo');
      return;
    }
    setState(() => _busy = true);
    final String? err = await state.register(_regName.text, _regEmail.text, _regPhone.text, _regPass.text, _regPass2.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      toast(context, err);
      // Con "Confirmar correo" activo, el aviso pide revisar el correo: vuelve a Iniciar sesión.
      if (err.startsWith('Cuenta creada')) setState(() => _mode = 0);
    }
  }

  /// "Continuar con Google" (Supabase OAuth). Abre el navegador; al volver por el
  /// enlace io.vetinnis://login-callback la sesión se abre sola. Una cuenta nueva
  /// siempre es Cliente: el rol lo asigna el servidor.
  Future<void> _doGoogle() async {
    if (_busy) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _busy = true);
    final String? err = await state.signInWithGoogle();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) toast(context, err);
  }

  Widget _googleButton() {
    return OutlinedButton(
      onPressed: _busy ? null : _doGoogle,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: C.line),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 20, height: 20, child: CustomPaint(painter: _GoogleGPainter())),
          SizedBox(width: 10),
          Flexible(
            child: Text('Continuar con Google',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.ink)),
          ),
        ],
      ),
    );
  }

  Widget _orDivider() {
    return const Row(
      children: [
        Expanded(child: Divider(color: C.line)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 10),
          child: Text('o', style: TextStyle(fontSize: 12, color: C.muted)),
        ),
        Expanded(child: Divider(color: C.line)),
      ],
    );
  }

  /// Encabezado: logo oficial vectorizado (CustomPainter) centrado + nombre.
  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: C.line)),
      ),
      child: Column(
        children: [
          const Center(child: InnisLogoWidget(size: 104)),
          const SizedBox(height: 14),
          Text.rich(
            const TextSpan(children: [
              TextSpan(text: 'Vet', style: TextStyle(color: C.primary)),
              TextSpan(text: 'Innis', style: TextStyle(color: InnisColors.navy)),
            ]),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Inicia sesión y te llevamos directo a tu panel.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: C.inkSoft, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _loginPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        AppField(label: 'Correo electrónico', controller: _email, hint: 'correo@ejemplo.com', keyboardType: TextInputType.emailAddress),
        AppField(label: 'Contraseña', controller: _pass, hint: '••••••••', obscure: true),
        AppButton(_busy ? 'Entrando…' : 'Iniciar sesión', loading: _busy, onPressed: _busy ? null : _doLogin),
        _orDivider(),
        _googleButton(),
        const Text('Con Google las cuentas nuevas se crean como Cliente (dueño de mascota).',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: C.muted)),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ForgotPasswordScreen()),
            ),
            child: const Text('¿Olvidaste tu contraseña?',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.primaryDark)),
          ),
        ),
        const Text(
          'El sistema reconoce tu rol y abre el panel que te corresponde.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: C.muted),
        ),
      ], 12),
    );
  }

  /// Refresca los mensajes de error mientras escribe (solo tras el 1er intento).
  void _onRegChanged(String _) {
    if (_regTried) setState(() {});
  }

  Widget _registerPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        const AppBanner(
          text: 'El registro es solo para dueños de mascota. Recepción, Chofer y Administrador reciben su acceso de la clínica.',
        ),
        _googleButton(),
        _orDivider(),
        AppField(
          label: 'Nombre completo',
          controller: _regName,
          hint: 'Ej. Mariana López',
          errorText: _regTried && _regName.text.trim().isEmpty ? 'Escribe tu nombre' : null,
          onChanged: _onRegChanged,
        ),
        AppField(
          label: 'Correo electrónico',
          controller: _regEmail,
          hint: 'correo@ejemplo.com',
          keyboardType: TextInputType.emailAddress,
          errorText: _regTried ? _emailErr : null,
          onChanged: _onRegChanged,
        ),
        AppField(
          label: 'Teléfono (10 dígitos)',
          controller: _regPhone,
          hint: 'Ej. 4186904279',
          keyboardType: TextInputType.phone, // solo dígitos, máximo 10
          errorText: _regTried ? _phoneErr : null,
          onChanged: _onRegChanged,
        ),
        AppField(
          label: 'Contraseña',
          controller: _regPass,
          hint: 'Mínimo 8 caracteres',
          obscure: true,
          errorText: _regTried ? _passErr : null,
          onChanged: _onRegChanged,
        ),
        const Text(Validators.passwordRule, style: TextStyle(fontSize: 11, color: C.muted)),
        AppField(
          label: 'Confirmar contraseña',
          controller: _regPass2,
          hint: 'Repite tu contraseña',
          obscure: true,
          errorText: _regTried ? _pass2Err : null,
          onChanged: _onRegChanged,
        ),
        AppButton(_busy ? 'Creando cuenta…' : 'Crear cuenta', loading: _busy, onPressed: _busy ? null : _doRegister),
        if (_busy) const VetLoadingSkeleton(lines: 2),
        const Text(
          'Al crear tu cuenta aceptas recibir recordatorios de tus citas dentro de la app.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: C.muted),
        ),
      ], 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _hero(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: spaced([
                    AppSegmented(
                      options: const ['Iniciar sesión', 'Registrarme'],
                      index: _mode,
                      onChanged: (int i) => setState(() => _mode = i),
                    ),
                    _mode == 0 ? _loginPane() : _registerPane(),
                  ], 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "G" multicolor de Google dibujada con código (sin imágenes).
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final Rect r = Rect.fromLTWH(w * 0.1, w * 0.1, w * 0.8, w * 0.8);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.18;
    const double d = 3.14159265 / 180;
    canvas.drawArc(r, -40 * d, -95 * d, false, arc(const Color(0xFFEA4335))); // rojo
    canvas.drawArc(r, -135 * d, -90 * d, false, arc(const Color(0xFFFBBC05))); // amarillo
    canvas.drawArc(r, 135 * d, -95 * d, false, arc(const Color(0xFF34A853))); // verde
    canvas.drawArc(r, 40 * d, -40 * d, false, arc(const Color(0xFF4285F4))); // azul
    canvas.drawLine(
      Offset(w * 0.5, w * 0.5),
      Offset(w * 0.9, w * 0.5),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = w * 0.18,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
