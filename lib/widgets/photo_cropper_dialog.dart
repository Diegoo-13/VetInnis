import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme.dart';
import 'common.dart';

/// Recorte circular de fotos (perfil, mascota y médico).
///
/// Se abre SIEMPRE que se toma o elige una foto: la persona mueve y acerca la
/// imagen con los dedos (InteractiveViewer) debajo de una máscara circular y, al
/// guardar, se captura exactamente lo que se ve dentro del círculo (RepaintBoundary)
/// como PNG cuadrado de [outputSize] px con las esquinas transparentes.
///
/// Devuelve los bytes del PNG o null si se cancela.
Future<Uint8List?> showCircularPhotoCropper(BuildContext context, Uint8List source, {int outputSize = 512}) {
  return showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) => CircularPhotoCropperDialog(imageBytes: source, outputSize: outputSize),
  );
}

class CircularPhotoCropperDialog extends StatefulWidget {
  const CircularPhotoCropperDialog({super.key, required this.imageBytes, this.outputSize = 512});

  final Uint8List imageBytes;

  /// Lado en píxeles de la imagen final.
  final int outputSize;

  @override
  State<CircularPhotoCropperDialog> createState() => _CircularPhotoCropperDialogState();
}

class _CircularPhotoCropperDialogState extends State<CircularPhotoCropperDialog> {
  final GlobalKey _boundaryKey = GlobalKey();
  final TransformationController _controller = TransformationController();
  double _viewport = 280;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    final Matrix4 m = _controller.value.clone();
    final double current = m.getMaxScaleOnAxis();
    final double target = (current * factor).clamp(1.0, 5.0);
    final double k = target / current;
    // Acerca/aleja respecto al centro del círculo.
    final Offset c = Offset(_viewport / 2, _viewport / 2);
    final Matrix4 t = Matrix4.identity()
      ..translate(c.dx, c.dy)
      ..scale(k)
      ..translate(-c.dx, -c.dy);
    _controller.value = t * m;
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final RenderRepaintBoundary boundary =
          _boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image shot = await boundary.toImage(pixelRatio: widget.outputSize / _viewport);
      // Se recorta en círculo: las esquinas quedan transparentes.
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas canvas = Canvas(rec);
      final Rect rect = Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble());
      canvas.clipPath(Path()..addOval(rect));
      canvas.drawImage(shot, Offset.zero, Paint()..filterQuality = FilterQuality.high);
      final ui.Image round = await rec.endRecording().toImage(shot.width, shot.height);
      final ByteData? data = await round.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted) return;
      if (data == null) {
        setState(() => _busy = false);
        toast(context, 'No se pudo recortar la foto. Inténtalo de nuevo.');
        return;
      }
      Navigator.of(context).pop(data.buffer.asUint8List());
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, 'No se pudo recortar la foto. Inténtalo de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.of(context).size;
    // El visor se adapta a pantallas chicas (sin overflow).
    _viewport = math.max(160.0, math.min(300.0, math.min(screen.width - 96, screen.height * 0.42)));
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Ajusta tu foto',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.ink)),
            const SizedBox(height: 4),
            const Text('Mueve y acerca la imagen para que quede dentro del círculo.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.inkSoft)),
            const SizedBox(height: 14),
            Center(
              child: SizedBox(
                width: _viewport,
                height: _viewport,
                child: Stack(
                  children: [
                    // Lo que se captura: solo la imagen, sin la máscara.
                    RepaintBoundary(
                      key: _boundaryKey,
                      child: ColoredBox(
                        color: Colors.white,
                        child: InteractiveViewer(
                          transformationController: _controller,
                          minScale: 1,
                          maxScale: 5,
                          child: SizedBox(
                            width: _viewport,
                            height: _viewport,
                            child: Image.memory(
                              widget.imageBytes,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Máscara circular (no recibe toques).
                    const Positioned.fill(
                      child: IgnorePointer(child: CustomPaint(painter: _CircleMaskPainter())),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Alejar',
                  onPressed: _busy ? null : () => _zoomBy(1 / 1.25),
                  icon: const Icon(Icons.remove_circle_outline),
                  color: C.primaryDark,
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Acercar',
                  onPressed: _busy ? null : () => _zoomBy(1.25),
                  icon: const Icon(Icons.add_circle_outline),
                  color: C.primaryDark,
                ),
              ],
            ),
            const SizedBox(height: 6),
            AppButton(_busy ? 'Guardando…' : 'Usar esta foto', loading: _busy, onPressed: _busy ? null : _save),
            const SizedBox(height: 8),
            AppButton('Cancelar',
                kind: BtnKind.ghost, small: true, onPressed: _busy ? null : () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

/// Oscurece todo lo que queda fuera del círculo y dibuja su borde.
class _CircleMaskPainter extends CustomPainter {
  const _CircleMaskPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2;
    final Path outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.drawPath(outside, Paint()..color = const Color(0xB3000000));
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
