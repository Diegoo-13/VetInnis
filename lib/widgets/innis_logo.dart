import 'package:flutter/material.dart';

// =============================================================================
// Logo oficial de la Clínica Veterinaria Innis, vectorizado con CustomPainter
// (sin imágenes ni paquetes externos): huella con degradado azul/cian y una
// cruz médica blanca en el cojinete. Se ve nítido en cualquier tamaño.
// =============================================================================

/// Colores del logo (tomados de la imagen oficial).
class InnisColors {
  const InnisColors._();
  static const Color navy = Color(0xFF1B2BB8); // texto "INNIS" y listón
  static const Color teal = Color(0xFF4FA8C9); // dedos de la izquierda
  static const Color cyan = Color(0xFF57C3EA); // cojinete
  static const Color blue = Color(0xFF2E66D9); // dedo de la derecha
}

/// Logo completo: "INNIS", la huella y el listón "CLÍNICA VETERINARIA".
/// Con [showText] en false solo dibuja la huella.
class InnisLogoWidget extends StatelessWidget {
  const InnisLogoWidget({super.key, this.size = 120, this.showText = true});

  /// Ancho de la huella. El texto escala con este valor.
  final double size;
  final bool showText;

  @override
  Widget build(BuildContext context) {
    final Widget paw = SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _InnisPawPainter()),
    );
    if (!showText) return Semantics(label: 'Logo Clínica Veterinaria Innis', child: paw);
    return Semantics(
      label: 'Logo Clínica Veterinaria Innis',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'INNIS',
            style: TextStyle(
              fontSize: size * 0.30,
              height: 1,
              fontWeight: FontWeight.w800,
              letterSpacing: size * 0.04,
              color: InnisColors.navy,
            ),
          ),
          SizedBox(height: size * 0.06),
          paw,
          SizedBox(height: size * 0.04),
          Text(
            'CLÍNICA',
            style: TextStyle(
              fontSize: size * 0.15,
              height: 1,
              fontWeight: FontWeight.w900,
              color: InnisColors.navy,
            ),
          ),
          SizedBox(height: size * 0.04),
          Container(
            padding: EdgeInsets.symmetric(horizontal: size * 0.14, vertical: size * 0.035),
            decoration: BoxDecoration(
              color: InnisColors.navy,
              borderRadius: BorderRadius.circular(size * 0.05),
            ),
            child: Text(
              'VETERINARIA',
              style: TextStyle(
                fontSize: size * 0.12,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: size * 0.01,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InnisPawPainter extends CustomPainter {
  const _InnisPawPainter();

  /// Dibuja un óvalo (dedo) girado [deg] grados alrededor de su centro.
  void _toe(Canvas canvas, Offset c, double w, double h, double deg, Paint p) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(deg * 3.1415926535 / 180);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: h), p);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Todo se diseña en una caja de 100 x 100 y se escala al tamaño real.
    final double k = size.shortestSide / 100;
    canvas.save();
    canvas.translate((size.width - 100 * k) / 2, (size.height - 100 * k) / 2);
    canvas.scale(k, k);

    const Rect box = Rect.fromLTWH(0, 0, 100, 100);
    final Paint toes = Paint()
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[InnisColors.teal, InnisColors.cyan, InnisColors.blue],
        stops: <double>[0.0, 0.5, 1.0],
      ).createShader(box);

    // Cuatro dedos (de izquierda a derecha), como en el logo oficial.
    _toe(canvas, const Offset(19, 45), 21, 27, -18, toes);
    _toe(canvas, const Offset(39, 19), 21, 27, -6, toes);
    _toe(canvas, const Offset(62, 17), 21, 27, 8, toes);
    _toe(canvas, const Offset(81, 41), 21, 27, 20, toes);

    // Cojinete: triángulo redondeado con degradado cian.
    final Path pad = Path()
      ..moveTo(50, 45)
      ..cubicTo(60, 45, 66, 54, 72, 62)
      ..cubicTo(80, 72, 86, 81, 80, 88)
      ..cubicTo(75, 94, 63, 93, 50, 93)
      ..cubicTo(37, 93, 25, 94, 20, 88)
      ..cubicTo(14, 81, 20, 72, 28, 62)
      ..cubicTo(34, 54, 40, 45, 50, 45)
      ..close();
    final Paint padPaint = Paint()
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF63CBEF), Color(0xFF4FA9E6)],
      ).createShader(const Rect.fromLTWH(14, 45, 72, 49));
    canvas.drawPath(pad, padPaint);

    // Cruz médica blanca al centro del cojinete.
    final Paint white = Paint()
      ..isAntiAlias = true
      ..color = Colors.white;
    const double cx = 50;
    const double cy = 72;
    const double arm = 13; // mitad del largo
    const double thick = 5; // mitad del grosor
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - thick, cy - arm, cx + thick, cy + arm),
        const Radius.circular(1.5),
      ),
      white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - arm, cy - thick, cx + arm, cy + thick),
        const Radius.circular(1.5),
      ),
      white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InnisPawPainter oldDelegate) => false;
}
