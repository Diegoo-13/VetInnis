import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/innis_logo.dart';

/// Pantalla de carga: logo INNIS animado y avance 0 % → 100 % visible mientras
/// se inicia Supabase y se valida la sesión guardada (reemplaza la pantalla negra).
///
/// [progress] es el avance real (0..1). La barra y el número se animan hacia él
/// para que el avance siempre se vea fluido; al llegar al 100 % avisa con
/// [onFinished].
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.progress, this.onFinished, this.error, this.onRetry});

  final ValueListenable<double> progress;
  final VoidCallback? onFinished;

  /// Error fatal de arranque (p. ej. falta configurar Supabase).
  final String? error;
  final VoidCallback? onRetry;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  bool _finishedSent = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _maybeFinish(double shown) {
    if (_finishedSent || shown < 1 || widget.progress.value < 1) return;
    _finishedSent = true;
    // Deja ver el 100 % un instante antes de abrir la app.
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted) widget.onFinished?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: Tween<double>(begin: 0.96, end: 1.04).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                  ),
                  child: const InnisLogoWidget(size: 132),
                ),
                const SizedBox(height: 28),
                if (widget.error != null) ...[
                  const Icon(Icons.cloud_off_outlined, size: 34, color: C.bad),
                  const SizedBox(height: 10),
                  Text(
                    widget.error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: C.inkSoft, height: 1.4),
                  ),
                  if (widget.onRetry != null) ...[
                    const SizedBox(height: 14),
                    FilledButton(onPressed: widget.onRetry, child: const Text('Reintentar')),
                  ],
                ] else
                  ValueListenableBuilder<double>(
                    valueListenable: widget.progress,
                    builder: (BuildContext context, double target, _) {
                      return TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: target.clamp(0.0, 1.0)),
                        duration: const Duration(milliseconds: 900),
                        curve: Curves.easeOutCubic,
                        onEnd: () => _maybeFinish(target),
                        builder: (BuildContext context, double shown, _) {
                          final int pct = (shown * 100).round().clamp(0, 100);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: SizedBox(
                                  width: 220,
                                  height: 8,
                                  child: LinearProgressIndicator(
                                    value: shown,
                                    backgroundColor: C.primarySoft,
                                    valueColor: const AlwaysStoppedAnimation<Color>(C.primary),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$pct%',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: InnisColors.navy,
                                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text('Conectando con la clínica…',
                                  style: TextStyle(fontSize: 12, color: C.muted)),
                            ],
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
