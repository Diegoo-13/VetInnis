import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/models.dart';
import '../services/camera_permission.dart';
import '../theme.dart';
import 'common.dart';
import 'pet_avatar.dart';
import 'photo_cropper_dialog.dart';

// =============================================================================
// Piezas del formulario de mascota (Cliente y Recepción):
//  - [BreedPicker]: razas comunes según la especie + "Mestizo / No sé" +
//    "Otra (escribir)".
//  - [PetPhotoPicker]: subir o tomar la foto de la mascota con image_picker.
// =============================================================================

/// ¿Hay cámara? (Android / iOS). En web y escritorio solo se ofrece la galería.
bool get deviceHasCamera =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// Abre la cámara o la galería y SIEMPRE pasa la foto por el recorte circular
/// ([CircularPhotoCropperDialog]). Devuelve el PNG recortado (o null si el
/// usuario canceló o no hubo permiso). Lo usan Perfil, Mascota y Médico.
Future<Uint8List?> pickPhotoBytes(BuildContext context, ImageSource source) async {
  // Permiso explícito de cámara (Android) ANTES de abrir image_picker.
  if (source == ImageSource.camera && !await ensureCameraPermission(context)) return null;
  if (!context.mounted) return null;
  try {
    final XFile? file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 90);
    if (file == null) return null;
    final Uint8List original = await file.readAsBytes();
    if (!context.mounted) return null;
    return await showCircularPhotoCropper(context, original);
  } catch (_) {
    if (context.mounted) {
      toast(context, 'No se pudo abrir la ${source == ImageSource.camera ? 'cámara' : 'galería'}');
    }
    return null;
  }
}

/// Selector de raza. Cuando cambia la especie, el padre debe darle una key nueva
/// (por ejemplo `ValueKey(species)`) para que se reinicie.
class BreedPicker extends StatefulWidget {
  const BreedPicker({super.key, required this.species, required this.onChanged, this.initial, this.label = 'Raza *'});

  final String species;
  final String? initial;
  final String label;

  /// Devuelve la raza final (la elegida o la escrita). Vacío = sin elegir.
  final ValueChanged<String> onChanged;

  @override
  State<BreedPicker> createState() => _BreedPickerState();
}

class _BreedPickerState extends State<BreedPicker> {
  String? _choice;
  final TextEditingController _other = TextEditingController();

  @override
  void initState() {
    super.initState();
    final String? init = widget.initial;
    final List<String> options = breedOptionsFor(widget.species);
    if (init != null && init.trim().isNotEmpty) {
      if (options.contains(init)) {
        _choice = init;
      } else {
        _choice = kBreedOther;
        _other.text = init;
      }
    }
  }

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _emit() {
    if (_choice == null) {
      widget.onChanged('');
    } else if (_choice == kBreedOther) {
      widget.onChanged(_other.text.trim());
    } else {
      widget.onChanged(_choice!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> options = breedOptionsFor(widget.species);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdown<String>(
          label: widget.label,
          value: _choice,
          hint: 'Elige la raza',
          items: options,
          labelOf: (String s) => s,
          onChanged: (String? v) {
            setState(() => _choice = v);
            _emit();
          },
        ),
        if (_choice == kBreedOther) ...[
          const SizedBox(height: 10),
          AppField(
            label: 'Escribe la raza',
            controller: _other,
            hint: 'Ej. Basset Hound',
            onChanged: (_) => _emit(),
          ),
        ],
      ],
    );
  }
}

/// Foto de la mascota: muestra la foto (o el avatar ilustrado de la especie) y
/// permite tomarla con la cámara, elegirla de la galería o quitarla.
class PetPhotoPicker extends StatelessWidget {
  const PetPhotoPicker({
    super.key,
    required this.species,
    required this.photo,
    required this.onChanged,
    this.size = 64,
  });

  final String species;
  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;
  final double size;

  void _sheet(BuildContext context) {
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Foto de la mascota',
          subtitle: 'Opcional. Si no subes foto, mostramos un dibujo según la especie.',
          children: [
            if (deviceHasCamera)
              AppButton('Tomar foto', icon: Icons.photo_camera_outlined, onPressed: () async {
                Navigator.pop(ctx);
                final Uint8List? b = await pickPhotoBytes(context, ImageSource.camera);
                if (b != null) onChanged(b);
              }),
            AppButton('Elegir de la galería',
                icon: Icons.photo_library_outlined,
                kind: deviceHasCamera ? BtnKind.ghost : BtnKind.primary, onPressed: () async {
              Navigator.pop(ctx);
              final Uint8List? b = await pickPhotoBytes(context, ImageSource.gallery);
              if (b != null) onChanged(b);
            }),
            if (photo != null)
              AppButton('Quitar foto', icon: Icons.delete_outline, kind: BtnKind.danger, onPressed: () {
                Navigator.pop(ctx);
                onChanged(null);
              }),
            AppButton('Cancelar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: () => _sheet(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PetAvatar(species: species, photo: photo, size: size),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: C.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.photo_camera, size: 15, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
