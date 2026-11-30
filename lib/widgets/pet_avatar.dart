import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';

/// Tipos de avatar ilustrado. Cada especie común tiene su dibujo; el resto
/// usa una huella.
enum _Kind { perro, gato, conejo, tortuga, hamster, cuyo, ave, reptil, erizo, caballo, burro, cerdo, vaca, otro }

_Kind _kindFor(String species) {
  final String s = species.toLowerCase();
  if (s.startsWith('perr')) return _Kind.perro;
  if (s.startsWith('gat')) return _Kind.gato;
  if (s.startsWith('conej')) return _Kind.conejo;
  if (s.startsWith('tortug')) return _Kind.tortuga;
  if (s.startsWith('hám') || s.startsWith('ham')) return _Kind.hamster;
  if (s.startsWith('cuy') || s.startsWith('cobay')) return _Kind.cuyo;
  if (s.startsWith('eriz') || s.startsWith('hur')) return _Kind.erizo;
  if (s.startsWith('ave') || s.contains('perico') || s.contains('loro') || s.contains('pájaro')) return _Kind.ave;
  if (s.startsWith('burr') || s.startsWith('asn') || s.startsWith('mul')) return _Kind.burro;
  if (s.startsWith('caball') || s.startsWith('yegu') || s.startsWith('pon')) return _Kind.caballo;
  if (s.startsWith('cerd') || s.startsWith('puerc') || s.startsWith('marran') || s.startsWith('cochin')) {
    return _Kind.cerdo;
  }
  if (s.startsWith('rept') ||
      s.startsWith('iguan') ||
      s.startsWith('gecko') ||
      s.startsWith('lagart') ||
      s.startsWith('serpient') ||
      s.startsWith('culebr') ||
      s.startsWith('dragón') ||
      s.startsWith('dragon') ||
      s.startsWith('camale')) {
    return _Kind.reptil;
  }
  if (s.startsWith('vac') || s.startsWith('toro') || s.startsWith('becerr')) return _Kind.vaca;
  return _Kind.otro;
}

Color _bgFor(_Kind k) {
  switch (k) {
    case _Kind.perro:
      return C.cat1Soft;
    case _Kind.gato:
      return C.cat2Soft;
    case _Kind.conejo:
      return const Color(0xFFEDE7F6);
    case _Kind.tortuga:
      return const Color(0xFFDDF3E8);
    case _Kind.hamster:
      return const Color(0xFFFFF0DD);
    case _Kind.cuyo:
      return const Color(0xFFF5ECE0);
    case _Kind.erizo:
      return const Color(0xFFEFE6DC);
    case _Kind.ave:
      return const Color(0xFFDFF5E1);
    case _Kind.reptil:
      return const Color(0xFFE3F4D7);
    case _Kind.caballo:
      return const Color(0xFFF3E5D8);
    case _Kind.burro:
      return const Color(0xFFE9ECEF);
    case _Kind.cerdo:
      return const Color(0xFFFDE4EC);
    case _Kind.vaca:
      return const Color(0xFFE8F4FD);
    case _Kind.otro:
      return const Color(0xFFE8F0FE);
  }
}

/// Avatar de mascota: la FOTO si el dueño subió una; si no, un dibujo hecho
/// con código según la especie (perro, gato, conejo, ave/perico, reptil,
/// caballo café, burro gris, cerdo rosado, vaca) o la huella de "Otro".
class PetAvatar extends StatelessWidget {
  const PetAvatar({super.key, required this.species, this.size = 42, this.square = false, this.photo});

  /// Atajo: avatar de una mascota con su foto (si tiene).
  factory PetAvatar.of(Pet? pet, {Key? key, double size = 42, bool square = false}) => PetAvatar(
        key: key,
        species: pet?.species ?? 'Perro',
        photo: pet?.photoBytes,
        size: size,
        square: square,
      );

  final String species;
  final double size;
  final bool square;
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final _Kind kind = _kindFor(species);
    final double ring = size * 1.22;
    final double radius = square ? ring * 0.28 : ring / 2;
    if (photo != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.memory(photo!, width: ring, height: ring, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    final double inner = square ? size * 0.28 : size / 2;
    return Container(
      width: ring,
      height: ring,
      decoration: BoxDecoration(color: _bgFor(kind), borderRadius: BorderRadius.circular(radius)),
      child: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(inner),
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(painter: _FacePainter(kind)),
          ),
        ),
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.kind);

  final _Kind kind;

  Paint _fill(int argb) => Paint()
    ..isAntiAlias = true
    ..color = Color(argb);

  Paint _stroke(int argb, double w) => Paint()
    ..isAntiAlias = true
    ..color = Color(argb)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  void _eyes(Canvas c, double y, double dx, [int color = 0xFF2A1B10, double r = 2.6]) {
    c.drawCircle(Offset(32 - dx, y), r, _fill(color));
    c.drawCircle(Offset(32 + dx, y), r, _fill(color));
    c.drawCircle(Offset(32 - dx + 0.9, y - 0.9), r * 0.32, _fill(0xFFFFFFFF));
    c.drawCircle(Offset(32 + dx + 0.9, y - 0.9), r * 0.32, _fill(0xFFFFFFFF));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    switch (kind) {
      case _Kind.gato:
        _cat(canvas);
        break;
      case _Kind.perro:
        _dog(canvas);
        break;
      case _Kind.conejo:
        _rabbit(canvas);
        break;
      case _Kind.tortuga:
        _turtle(canvas);
        break;
      case _Kind.hamster:
        _hamster(canvas);
        break;
      case _Kind.cuyo:
        _guineaPig(canvas);
        break;
      case _Kind.erizo:
        _hedgehog(canvas);
        break;
      case _Kind.ave:
        _bird(canvas);
        break;
      case _Kind.reptil:
        _reptile(canvas);
        break;
      case _Kind.caballo:
        _horse(canvas);
        break;
      case _Kind.burro:
        _donkey(canvas);
        break;
      case _Kind.cerdo:
        _pig(canvas);
        break;
      case _Kind.vaca:
        _cow(canvas);
        break;
      case _Kind.otro:
        _other(canvas);
        break;
    }
  }

  void _cat(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFF2E4CD));
    canvas.drawPath(
        Path()
          ..moveTo(15, 20)
          ..lineTo(8, 8)
          ..lineTo(22, 17)
          ..close(),
        _fill(0xFFEAD5B4));
    canvas.drawPath(
        Path()
          ..moveTo(49, 20)
          ..lineTo(56, 8)
          ..lineTo(42, 17)
          ..close(),
        _fill(0xFFEAD5B4));
    canvas.drawCircle(const Offset(32, 35), 20, _fill(0xFFF8ECD8));
    _eyes(canvas, 33, 7, 0xFF3A2A20);
    canvas.drawPath(
        Path()
          ..moveTo(30, 38)
          ..lineTo(34, 38)
          ..lineTo(32, 40.5)
          ..close(),
        _fill(0xFFE59AA8));
    canvas.drawPath(
        Path()
          ..moveTo(29, 42)
          ..quadraticBezierTo(32, 45, 35, 42),
        _stroke(0xFF3A2A20, 1.6));
    final Paint whisk = _stroke(0xFFCBB48D, 1.4);
    canvas.drawLine(const Offset(17, 38), const Offset(6, 36), whisk);
    canvas.drawLine(const Offset(17, 41), const Offset(6, 43), whisk);
    canvas.drawLine(const Offset(47, 38), const Offset(58, 36), whisk);
    canvas.drawLine(const Offset(47, 41), const Offset(58, 43), whisk);
  }

  void _dog(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFF4C989));
    canvas.drawPath(
        Path()
          ..moveTo(12, 18)
          ..quadraticBezierTo(4, 30, 16, 40)
          ..quadraticBezierTo(12, 24, 24, 18)
          ..close(),
        _fill(0xFFE0A75E));
    canvas.drawPath(
        Path()
          ..moveTo(52, 18)
          ..quadraticBezierTo(60, 30, 48, 40)
          ..quadraticBezierTo(52, 24, 40, 18)
          ..close(),
        _fill(0xFFE0A75E));
    canvas.drawCircle(const Offset(32, 34), 19, _fill(0xFFFBDDA9));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 43), width: 18, height: 14), _fill(0xFFFFF6E7));
    canvas.drawCircle(const Offset(32, 41), 2.6, _fill(0xFF2A1B10));
    _eyes(canvas, 30, 9, 0xFF2A1B10, 2.8);
    canvas.drawPath(
        Path()
          ..moveTo(32, 45)
          ..quadraticBezierTo(32, 51, 39, 52),
        _stroke(0xFFC0392B, 3.4));
  }

  void _rabbit(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFF4F1F8));
    // Orejas largas con interior rosa.
    canvas.drawOval(Rect.fromCenter(center: const Offset(24, 15), width: 11, height: 28), _fill(0xFFE4DCEC));
    canvas.drawOval(Rect.fromCenter(center: const Offset(40, 15), width: 11, height: 28), _fill(0xFFE4DCEC));
    canvas.drawOval(Rect.fromCenter(center: const Offset(24, 16), width: 5, height: 20), _fill(0xFFF6B9C9));
    canvas.drawOval(Rect.fromCenter(center: const Offset(40, 16), width: 5, height: 20), _fill(0xFFF6B9C9));
    // Cabeza.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 40), width: 38, height: 34), _fill(0xFFFFFFFF));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 40), width: 38, height: 34), _stroke(0xFFE4DCEC, 1.2));
    _eyes(canvas, 37, 8, 0xFF3B2F45, 2.5);
    // Nariz y boca.
    canvas.drawPath(
        Path()
          ..moveTo(29.5, 43)
          ..lineTo(34.5, 43)
          ..lineTo(32, 46)
          ..close(),
        _fill(0xFFF08AA4));
    canvas.drawPath(
        Path()
          ..moveTo(32, 46)
          ..quadraticBezierTo(30, 49.5, 27.5, 48.5),
        _stroke(0xFF8C7A99, 1.3));
    canvas.drawPath(
        Path()
          ..moveTo(32, 46)
          ..quadraticBezierTo(34, 49.5, 36.5, 48.5),
        _stroke(0xFF8C7A99, 1.3));
    // Mejillas.
    canvas.drawCircle(const Offset(20, 45), 3, _fill(0x55F6B9C9));
    canvas.drawCircle(const Offset(44, 45), 3, _fill(0x55F6B9C9));
  }

  /// Tortuga: caparazón con placas, cabeza verde clara y patitas.
  void _turtle(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFDDF3E8));
    // Patitas.
    canvas.drawOval(Rect.fromCenter(center: const Offset(13, 38), width: 12, height: 9), _fill(0xFF9CCB6E));
    canvas.drawOval(Rect.fromCenter(center: const Offset(51, 38), width: 12, height: 9), _fill(0xFF9CCB6E));
    // Caparazón.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 26), width: 48, height: 36), _fill(0xFF6B8E3D));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 26), width: 48, height: 36), _stroke(0xFF4E6B2A, 2));
    final Paint plate = _fill(0xFF8DB354);
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 21), width: 14, height: 11), plate);
    canvas.drawOval(Rect.fromCenter(center: const Offset(19, 28), width: 11, height: 10), plate);
    canvas.drawOval(Rect.fromCenter(center: const Offset(45, 28), width: 11, height: 10), plate);
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 33), width: 12, height: 8), plate);
    // Cabeza.
    canvas.drawCircle(const Offset(32, 46), 13, _fill(0xFFA8D67A));
    _eyes(canvas, 44, 6, 0xFF2A3B1A, 2.4);
    canvas.drawPath(
        Path()
          ..moveTo(27.5, 50)
          ..quadraticBezierTo(32, 54, 36.5, 50),
        _stroke(0xFF3F6B24, 1.5));
    canvas.drawCircle(const Offset(23, 49), 2.2, _fill(0x55F48FB1));
    canvas.drawCircle(const Offset(41, 49), 2.2, _fill(0x55F48FB1));
  }

  /// Hámster: carita redonda color miel, mejillas llenas y dientitos.
  void _hamster(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFFFF0DD));
    // Orejas redondas.
    canvas.drawCircle(const Offset(16, 18), 8, _fill(0xFFD9A263));
    canvas.drawCircle(const Offset(48, 18), 8, _fill(0xFFD9A263));
    canvas.drawCircle(const Offset(16, 18), 4.6, _fill(0xFFF6B9C9));
    canvas.drawCircle(const Offset(48, 18), 4.6, _fill(0xFFF6B9C9));
    // Cabeza.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 38), width: 48, height: 42), _fill(0xFFF3C98B));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 23), width: 10, height: 13), _fill(0xFFD9A263));
    // Hocico claro y mejillas.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 46), width: 30, height: 20), _fill(0xFFFFF5E4));
    canvas.drawCircle(const Offset(15, 44), 4.4, _fill(0x66F08A9C));
    canvas.drawCircle(const Offset(49, 44), 4.4, _fill(0x66F08A9C));
    _eyes(canvas, 35, 9, 0xFF2A1B10, 2.6);
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 41), width: 6, height: 4.2), _fill(0xFFE88AA0));
    canvas.drawPath(
        Path()
          ..moveTo(32, 43)
          ..quadraticBezierTo(30, 47, 27, 46),
        _stroke(0xFF8A6A4A, 1.2));
    canvas.drawPath(
        Path()
          ..moveTo(32, 43)
          ..quadraticBezierTo(34, 47, 37, 46),
        _stroke(0xFF8A6A4A, 1.2));
    // Dientitos.
    final Paint tooth = _fill(0xFFFFFFFF);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(29.4, 46.5, 2.8, 4.2), const Radius.circular(0.8)), tooth);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(32.2, 46.5, 2.8, 4.2), const Radius.circular(0.8)), tooth);
    // Bigotes.
    final Paint whisk = _stroke(0xFFB98A55, 1.1);
    canvas.drawLine(const Offset(16, 40), const Offset(7, 38), whisk);
    canvas.drawLine(const Offset(16, 44), const Offset(7, 46), whisk);
    canvas.drawLine(const Offset(48, 40), const Offset(57, 38), whisk);
    canvas.drawLine(const Offset(48, 44), const Offset(57, 46), whisk);
  }

  /// Cuyo (cobaya): cabeza redondeada tricolor, orejas caídas y naricita rosa.
  void _guineaPig(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFF5ECE0));
    // Orejas caídas.
    canvas.drawOval(Rect.fromCenter(center: const Offset(12, 27), width: 12, height: 18), _fill(0xFFB9855A));
    canvas.drawOval(Rect.fromCenter(center: const Offset(52, 27), width: 12, height: 18), _fill(0xFF5A3A24));
    canvas.drawOval(Rect.fromCenter(center: const Offset(12.5, 28), width: 6, height: 11), _fill(0xFFF0B7BF));
    canvas.drawOval(Rect.fromCenter(center: const Offset(51.5, 28), width: 6, height: 11), _fill(0xFFF0B7BF));
    // Cabeza tricolor (las manchas se recortan a la cabeza).
    final Rect head = Rect.fromCenter(center: const Offset(32, 36), width: 44, height: 42);
    canvas.drawOval(head, _fill(0xFFFFF7EB));
    canvas.save();
    canvas.clipPath(Path()..addOval(head));
    canvas.drawOval(Rect.fromCenter(center: const Offset(22, 24), width: 26, height: 22), _fill(0xFFD98B4A));
    canvas.drawOval(Rect.fromCenter(center: const Offset(45, 25), width: 18, height: 18), _fill(0xFF5A3A24));
    canvas.restore();
    canvas.drawOval(head, _stroke(0xFFE7D3B5, 1.2));
    _eyes(canvas, 36, 8, 0xFF2A1B10, 2.7);
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 43), width: 9, height: 5.6), _fill(0xFFE88AA0));
    canvas.drawPath(
        Path()
          ..moveTo(32, 45.5)
          ..quadraticBezierTo(30, 50, 26.5, 48.5),
        _stroke(0xFF8A6A4A, 1.2));
    canvas.drawPath(
        Path()
          ..moveTo(32, 45.5)
          ..quadraticBezierTo(34, 50, 37.5, 48.5),
        _stroke(0xFF8A6A4A, 1.2));
    canvas.drawCircle(const Offset(20, 45), 3, _fill(0x55F08A9C));
    canvas.drawCircle(const Offset(44, 45), 3, _fill(0x55F08A9C));
  }

  /// Erizo / hurón: corona de púas, carita clara y hocico puntiagudo.
  void _hedgehog(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFEFE6DC));
    // Púas alrededor de la cabeza (mitad superior y costados).
    const Offset c = Offset(32, 38);
    for (int i = 0; i < 17; i++) {
      final double a = math.pi * (1.0 + i / 16.0);
      final double a1 = a - 0.16;
      final double a2 = a + 0.16;
      canvas.drawPath(
          Path()
            ..moveTo(c.dx + 21 * math.cos(a1), c.dy + 21 * math.sin(a1))
            ..lineTo(c.dx + 33 * math.cos(a), c.dy + 33 * math.sin(a))
            ..lineTo(c.dx + 21 * math.cos(a2), c.dy + 21 * math.sin(a2))
            ..close(),
          _fill(i.isEven ? 0xFF5C4631 : 0xFF7A5E43));
    }
    canvas.drawCircle(const Offset(32, 38), 22, _fill(0xFF6B523A));
    // Orejitas.
    canvas.drawCircle(const Offset(18, 31), 4.6, _fill(0xFFE3B88A));
    canvas.drawCircle(const Offset(46, 31), 4.6, _fill(0xFFE3B88A));
    // Cara clara.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 44), width: 34, height: 28), _fill(0xFFF1D3B0));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 50), width: 18, height: 14), _fill(0xFFE8BF93));
    _eyes(canvas, 41, 8, 0xFF2A1B10, 2.5);
    canvas.drawCircle(const Offset(32, 52), 3.2, _fill(0xFF2A1B10));
    canvas.drawPath(
        Path()
          ..moveTo(32, 55)
          ..quadraticBezierTo(32, 58, 28, 57.5),
        _stroke(0xFF6B523A, 1.2));
    canvas.drawPath(
        Path()
          ..moveTo(32, 55)
          ..quadraticBezierTo(32, 58, 36, 57.5),
        _stroke(0xFF6B523A, 1.2));
  }

  void _bird(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFDFF5E1));
    // Copete.
    canvas.drawOval(Rect.fromCenter(center: const Offset(29, 9), width: 6, height: 12), _fill(0xFF3FA34D));
    canvas.drawOval(Rect.fromCenter(center: const Offset(35, 10), width: 6, height: 11), _fill(0xFF4CB85B));
    // Cabeza verde y cara amarilla (perico).
    canvas.drawCircle(const Offset(32, 34), 21, _fill(0xFF5CC46A));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 41), width: 30, height: 22), _fill(0xFFF7E06A));
    // Ojos.
    canvas.drawCircle(const Offset(23, 30), 4.4, _fill(0xFFFFFFFF));
    canvas.drawCircle(const Offset(41, 30), 4.4, _fill(0xFFFFFFFF));
    canvas.drawCircle(const Offset(23.6, 30.4), 2.4, _fill(0xFF1F2A1F));
    canvas.drawCircle(const Offset(40.4, 30.4), 2.4, _fill(0xFF1F2A1F));
    // Pico curvo.
    canvas.drawPath(
        Path()
          ..moveTo(26.5, 35)
          ..quadraticBezierTo(32, 31, 37.5, 35)
          ..quadraticBezierTo(37, 43, 32, 46)
          ..quadraticBezierTo(27, 43, 26.5, 35)
          ..close(),
        _fill(0xFFF2A33A));
    canvas.drawPath(
        Path()
          ..moveTo(28.5, 39)
          ..quadraticBezierTo(32, 41, 35.5, 39),
        _stroke(0xFFC77A1F, 1.1));
    // Mejillas azules.
    canvas.drawCircle(const Offset(18, 41), 3.2, _fill(0xFF4E8FE0));
    canvas.drawCircle(const Offset(46, 41), 3.2, _fill(0xFF4E8FE0));
  }

  void _horse(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFF3E5D8));
    // Orejas.
    canvas.drawPath(
        Path()
          ..moveTo(21, 16)
          ..lineTo(19, 4)
          ..lineTo(27, 12)
          ..close(),
        _fill(0xFF8A5530));
    canvas.drawPath(
        Path()
          ..moveTo(43, 16)
          ..lineTo(45, 4)
          ..lineTo(37, 12)
          ..close(),
        _fill(0xFF8A5530));
    // Cabeza alargada.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(18, 10, 28, 50), const Radius.circular(14)),
      _fill(0xFFA86E40),
    );
    // Crin.
    canvas.drawPath(
        Path()
          ..moveTo(25, 9)
          ..quadraticBezierTo(32, 4, 39, 9)
          ..quadraticBezierTo(36, 18, 32, 20)
          ..quadraticBezierTo(28, 18, 25, 9)
          ..close(),
        _fill(0xFF4E2F17));
    // Mancha blanca.
    canvas.drawPath(
        Path()
          ..moveTo(32, 22)
          ..lineTo(34, 34)
          ..lineTo(30, 34)
          ..close(),
        _fill(0xFFFFF5EA));
    _eyes(canvas, 28, 9, 0xFF2A1B10, 2.6);
    // Hocico.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 50), width: 26, height: 17), _fill(0xFFD3A57B));
    canvas.drawOval(Rect.fromCenter(center: const Offset(27, 50), width: 3.4, height: 5), _fill(0xFF5A3A1E));
    canvas.drawOval(Rect.fromCenter(center: const Offset(37, 50), width: 3.4, height: 5), _fill(0xFF5A3A1E));
  }

  /// Burro: gris, orejas MUY largas con punta oscura y hocico claro
  /// (se distingue del caballo café de orejas cortas y crin oscura).
  void _donkey(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFE9ECEF));
    // Orejas largas y abiertas.
    for (final double side in <double>[-1, 1]) {
      canvas.save();
      canvas.translate(32 + side * 9, 18);
      canvas.rotate(side * 0.32);
      canvas.drawOval(Rect.fromCenter(center: const Offset(0, -4), width: 10, height: 28), _fill(0xFF8E959C));
      canvas.drawOval(Rect.fromCenter(center: const Offset(0, -3), width: 5, height: 19), _fill(0xFFD9C9CF));
      canvas.drawOval(Rect.fromCenter(center: const Offset(0, -16), width: 7, height: 6), _fill(0xFF3E4348));
      canvas.restore();
    }
    // Cabeza gris.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(17, 14, 30, 46), const Radius.circular(15)),
      _fill(0xFF9AA1A8),
    );
    // Copete corto.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 15), width: 12, height: 7), _fill(0xFF5F666D));
    // Ojos con contorno claro.
    canvas.drawCircle(const Offset(24, 30), 4.2, _fill(0xFFF1F3F5));
    canvas.drawCircle(const Offset(40, 30), 4.2, _fill(0xFFF1F3F5));
    _eyes(canvas, 30, 8, 0xFF22262A, 2.4);
    // Hocico blanco grande (rasgo típico del burro).
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 49), width: 27, height: 19), _fill(0xFFF4F1EC));
    canvas.drawOval(Rect.fromCenter(center: const Offset(26.5, 48), width: 3.4, height: 4.6), _fill(0xFF4A4F55));
    canvas.drawOval(Rect.fromCenter(center: const Offset(37.5, 48), width: 3.4, height: 4.6), _fill(0xFF4A4F55));
    canvas.drawPath(
        Path()
          ..moveTo(28, 54)
          ..quadraticBezierTo(32, 56.5, 36, 54),
        _stroke(0xFF6B7178, 1.3));
  }

  /// Cerdo: cara rosada redonda, orejas triangulares caídas y trompa con
  /// dos fosas nasales.
  void _pig(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFFDE4EC));
    // Orejas.
    canvas.drawPath(
        Path()
          ..moveTo(14, 22)
          ..lineTo(13, 8)
          ..lineTo(26, 15)
          ..close(),
        _fill(0xFFF39BB5));
    canvas.drawPath(
        Path()
          ..moveTo(50, 22)
          ..lineTo(51, 8)
          ..lineTo(38, 15)
          ..close(),
        _fill(0xFFF39BB5));
    canvas.drawPath(
        Path()
          ..moveTo(16, 19)
          ..lineTo(15.5, 12)
          ..lineTo(22, 15.5)
          ..close(),
        _fill(0xFFE77C9C));
    canvas.drawPath(
        Path()
          ..moveTo(48, 19)
          ..lineTo(48.5, 12)
          ..lineTo(42, 15.5)
          ..close(),
        _fill(0xFFE77C9C));
    // Cabeza.
    canvas.drawCircle(const Offset(32, 35), 21, _fill(0xFFF8B4C8));
    // Mejillas.
    canvas.drawCircle(const Offset(19, 41), 3.4, _fill(0x66F06A94));
    canvas.drawCircle(const Offset(45, 41), 3.4, _fill(0x66F06A94));
    _eyes(canvas, 30, 8, 0xFF3A2430, 2.5);
    // Trompa.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 42), width: 18, height: 12), _fill(0xFFF07FA1));
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 42), width: 18, height: 12), _stroke(0xFFD9638A, 1.2));
    canvas.drawOval(Rect.fromCenter(center: const Offset(28.5, 42), width: 3.2, height: 4.6), _fill(0xFF9E3B5E));
    canvas.drawOval(Rect.fromCenter(center: const Offset(35.5, 42), width: 3.2, height: 4.6), _fill(0xFF9E3B5E));
    // Boca.
    canvas.drawPath(
        Path()
          ..moveTo(28, 50.5)
          ..quadraticBezierTo(32, 53.5, 36, 50.5),
        _stroke(0xFF9E3B5E, 1.4));
  }

  void _cow(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFE8F4FD));
    // Cuernos.
    canvas.drawPath(
        Path()
          ..moveTo(19, 14)
          ..quadraticBezierTo(12, 10, 13, 4)
          ..quadraticBezierTo(18, 9, 23, 12)
          ..close(),
        _fill(0xFFF2E6C9));
    canvas.drawPath(
        Path()
          ..moveTo(45, 14)
          ..quadraticBezierTo(52, 10, 51, 4)
          ..quadraticBezierTo(46, 9, 41, 12)
          ..close(),
        _fill(0xFFF2E6C9));
    // Orejas a los lados.
    canvas.drawOval(Rect.fromCenter(center: const Offset(10, 24), width: 14, height: 8), _fill(0xFFFFFFFF));
    canvas.drawOval(Rect.fromCenter(center: const Offset(54, 24), width: 14, height: 8), _fill(0xFFFFFFFF));
    canvas.drawOval(Rect.fromCenter(center: const Offset(10, 24), width: 8, height: 4), _fill(0xFFF6B8C4));
    canvas.drawOval(Rect.fromCenter(center: const Offset(54, 24), width: 8, height: 4), _fill(0xFFF6B8C4));
    // Cabeza blanca con manchas negras.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(15, 11, 34, 44), const Radius.circular(16)),
      _fill(0xFFFFFFFF),
    );
    canvas.drawOval(Rect.fromCenter(center: const Offset(22, 20), width: 12, height: 10), _fill(0xFF2B2B2B));
    canvas.drawOval(Rect.fromCenter(center: const Offset(42, 18), width: 10, height: 8), _fill(0xFF2B2B2B));
    _eyes(canvas, 30, 8, 0xFF1C1C1C, 2.5);
    // Hocico rosa.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 49), width: 30, height: 17), _fill(0xFFF6B8C4));
    canvas.drawOval(Rect.fromCenter(center: const Offset(26, 49), width: 4, height: 5), _fill(0xFFB5596C));
    canvas.drawOval(Rect.fromCenter(center: const Offset(38, 49), width: 4, height: 5), _fill(0xFFB5596C));
  }

  /// Reptil (iguana / lagartija): cabeza verde con escamas, ojos laterales
  /// con pupila vertical, cresta de picos y sonrisa.
  void _reptile(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFE3F4D7));
    // Cresta dorsal (picos).
    final Paint crest = _fill(0xFF2E8B57);
    for (int i = 0; i < 5; i++) {
      final double x = 20 + i * 6.0;
      canvas.drawPath(
          Path()
            ..moveTo(x, 17)
            ..lineTo(x + 3, 8 + (i.isEven ? 0 : 2))
            ..lineTo(x + 6, 17)
            ..close(),
          crest);
    }
    // Cabeza.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 36), width: 46, height: 38), _fill(0xFF5DBB63));
    // Vientre / mandíbula clara.
    canvas.drawOval(Rect.fromCenter(center: const Offset(32, 46), width: 32, height: 16), _fill(0xFFB8E28F));
    // Escamas (puntos).
    final Paint scale = _fill(0xFF3F9A48);
    for (final Offset o in const <Offset>[
      Offset(22, 24), Offset(28, 22), Offset(36, 22), Offset(42, 24),
      Offset(18, 32), Offset(46, 32), Offset(25, 29), Offset(39, 29),
    ]) {
      canvas.drawCircle(o, 1.5, scale);
    }
    // Ojos grandes a los lados con pupila vertical.
    for (final double x in <double>[19, 45]) {
      canvas.drawCircle(Offset(x, 33), 6, _fill(0xFFF7E36B));
      canvas.drawCircle(Offset(x, 33), 6, _stroke(0xFF2E7D32, 1.3));
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 33), width: 2.6, height: 8.4), _fill(0xFF1B1B1B));
      canvas.drawCircle(Offset(x + 1.6, 31), 1.1, _fill(0xFFFFFFFF));
    }
    // Fosas nasales.
    canvas.drawCircle(const Offset(29, 41), 1.2, _fill(0xFF2E7D32));
    canvas.drawCircle(const Offset(35, 41), 1.2, _fill(0xFF2E7D32));
    // Sonrisa.
    canvas.drawPath(
        Path()
          ..moveTo(21, 46)
          ..quadraticBezierTo(32, 53, 43, 46),
        _stroke(0xFF2E7D32, 1.8));
    // Mejillas.
    canvas.drawCircle(const Offset(16, 44), 2.6, _fill(0x55F48FB1));
    canvas.drawCircle(const Offset(48, 44), 2.6, _fill(0x55F48FB1));
  }

  /// "Otro": huella blanca bien definida sobre un círculo azul de la marca,
  /// con anillo, para que nunca se vea como un círculo vacío.
  void _other(Canvas canvas) {
    canvas.drawCircle(const Offset(32, 32), 32, _fill(0xFFE8F0FE));
    canvas.drawCircle(const Offset(32, 32), 25, _fill(0xFF1F5FD9));
    canvas.drawCircle(const Offset(32, 32), 25, _stroke(0xFF143FA3, 2));
    final Paint p = _fill(0xFFFFFFFF);
    // Almohadilla principal (forma de corazón invertido suave).
    canvas.drawPath(
        Path()
          ..moveTo(32, 33)
          ..cubicTo(24, 33, 20, 40, 22, 44)
          ..cubicTo(24, 48, 29, 46, 32, 46)
          ..cubicTo(35, 46, 40, 48, 42, 44)
          ..cubicTo(44, 40, 40, 33, 32, 33)
          ..close(),
        p);
    // Dedos.
    canvas.drawOval(Rect.fromCenter(center: const Offset(21.5, 30), width: 6.4, height: 8.4), p);
    canvas.drawOval(Rect.fromCenter(center: const Offset(42.5, 30), width: 6.4, height: 8.4), p);
    canvas.drawOval(Rect.fromCenter(center: const Offset(27.5, 22.5), width: 6.4, height: 8.6), p);
    canvas.drawOval(Rect.fromCenter(center: const Offset(36.5, 22.5), width: 6.4, height: 8.6), p);
  }

  @override
  bool shouldRepaint(covariant _FacePainter oldDelegate) => oldDelegate.kind != kind;
}
