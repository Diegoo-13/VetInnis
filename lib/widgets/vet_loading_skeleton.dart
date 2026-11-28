import 'package:flutter/material.dart';

import '../theme.dart';

/// Carga ligera tipo Skeleton / Shimmer hecha solo con Flutter (sin GIFs ni
/// paquetes). Úsala mientras se envía un formulario o se cargan datos:
///
/// ```dart
/// if (_busy) const VetLoadingSkeleton(lines: 3)
/// VetLoadingSkeleton.card()      // tarjeta con avatar + 2 líneas
/// ```
class VetLoadingSkeleton extends StatefulWidget {
  const VetLoadingSkeleton({super.key, this.lines = 3, this.showAvatar = false, this.lineHeight = 12});

  /// Tarjeta típica de lista: avatar circular + dos renglones.
  const VetLoadingSkeleton.card({super.key})
      : lines = 2,
        showAvatar = true,
        lineHeight = 12;

  final int lines;
  final bool showAvatar;
  final double lineHeight;

  @override
  State<VetLoadingSkeleton> createState() => _VetLoadingSkeletonState();
}

class _VetLoadingSkeletonState extends State<VetLoadingSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _bar(double widthFactor) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: widget.lineHeight,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> bars = <Widget>[];
    for (int i = 0; i < widget.lines; i++) {
      if (i > 0) bars.add(const SizedBox(height: 8));
      // Renglones de distinto largo para que se vea natural.
      bars.add(_bar(i == widget.lines - 1 ? 0.55 : (i.isEven ? 0.95 : 0.8)));
    }
    final Widget shape = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.showAvatar) ...[
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: bars)),
      ],
    );

    return Semantics(
      label: 'Cargando',
      child: AnimatedBuilder(
        animation: _ctrl,
        child: shape,
        builder: (BuildContext context, Widget? child) {
          // Brillo que recorre el esqueleto de izquierda a derecha.
          final double t = _ctrl.value * 3 - 1; // -1 .. 2
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (Rect bounds) => LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const <Color>[C.surface2, C.line, C.surface2],
              stops: <double>[
                (t - 0.3).clamp(0.0, 1.0).toDouble(),
                t.clamp(0.0, 1.0).toDouble(),
                (t + 0.3).clamp(0.0, 1.0).toDouble(),
              ],
            ).createShader(bounds),
            child: child,
          );
        },
      ),
    );
  }
}
