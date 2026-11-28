import 'dart:math';

/// Validaciones con expresiones regulares (RegExp) para correo, teléfono y
/// contraseñas. Se usan en el registro, el perfil, "Olvidé mi contraseña" y la
/// creación de empleados.
class Validators {
  const Validators._();

  static final RegExp _email = RegExp(r'^[\w.+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$');

  /// Mínimo 8 caracteres, con al menos una letra y un número.
  static final RegExp _password = RegExp(r'^(?=.*[A-Za-z])(?=.*\d).{8,}$');

  static const String passwordRule = 'Mínimo 8 caracteres, con al menos una letra y un número.';

  static bool isEmail(String value) => _email.hasMatch(value.trim());

  static bool isStrongPassword(String value) => _password.hasMatch(value);

  /// Teléfono a 10 dígitos (se ignoran espacios y guiones).
  static bool isPhone(String value) => value.replaceAll(RegExp(r'[^0-9]'), '').length == 10;

  /// Mensaje de error para una contraseña nueva, o null si cumple la regla.
  static String? passwordError(String value) {
    if (value.isEmpty) return 'Escribe una contraseña';
    if (!isStrongPassword(value)) return 'La contraseña es débil. $passwordRule';
    return null;
  }

  /// Contraseña aleatoria segura (Random.secure) de [length] caracteres con al
  /// menos una mayúscula, una minúscula, un número y un símbolo. Se omiten
  /// caracteres que se confunden al dictarlos (0/O, 1/l/I).
  static String generatePassword({int length = 10}) {
    const String upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const String lower = 'abcdefghijkmnpqrstuvwxyz';
    const String digits = '23456789';
    const String symbols = '#\$%&*?!@';
    const String all = upper + lower + digits + symbols;
    final Random rng = Random.secure();
    String pick(String set) => set[rng.nextInt(set.length)];
    final List<String> chars = <String>[pick(upper), pick(lower), pick(digits), pick(symbols)];
    while (chars.length < length) {
      chars.add(pick(all));
    }
    chars.shuffle(rng);
    return chars.join();
  }
}
