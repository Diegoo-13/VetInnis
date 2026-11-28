import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/common.dart';
import '../../widgets/pet_form_widgets.dart';
import 'appts_tab.dart';
import 'booking_screen.dart';
import 'home_service_screen.dart';

class PetDetailScreen extends StatelessWidget {
  const PetDetailScreen({super.key, required this.petId});
  final String petId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final Pet? p = state.petById(petId);
    if (p == null) {
      return const DetailScaffold(title: 'Mascota', children: [Text('No se encontró la mascota.')]);
    }
    final List<Appointment> appts = state.appointmentsOfPet(p.id);
    return DetailScaffold(
      title: p.name,
      subtitle: '${p.species} · ${p.ageLabel()}',
      bottom: Row(
        children: [
          Expanded(
            child: AppButton('A domicilio', icon: Icons.local_shipping_outlined, kind: BtnKind.ghost, onPressed: () {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HomeServiceScreen(petId: p.id)));
            }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton('Agendar cita', icon: Icons.calendar_month_outlined, onPressed: () {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BookingScreen(petId: p.id)));
            }),
          ),
        ],
      ),
      children: [
        PetPhotoPicker(
          species: p.species,
          photo: p.photoBytes,
          size: 84,
          onChanged: (Uint8List? b) {
            final String? err = state.setPetPhoto(p.id, b);
            toast(context, err ?? (b == null ? 'Foto eliminada' : 'Foto de ${p.name} actualizada'));
          },
        ),
        Center(child: Pill(p.category.label, kind: PillKind.info)),
        AppCard(
          child: InfoList([
            InfoItem('Especie', p.species),
            InfoItem('Raza', p.breed),
            InfoItem('Color', p.color),
            InfoItem('Fecha de nacimiento', formatDateLong(p.birthDate) + ' de ${p.birthDate.year}'),
            InfoItem('Edad', p.ageLabel()),
          ]),
        ),
        const SectionLabel('Citas'),
        if (appts.isEmpty)
          const AppCard(child: Text('Todavía no tiene citas.', style: TextStyle(fontSize: 13, color: C.muted))),
        for (final Appointment a in appts) ApptListCard(appt: a),
      ],
    );
  }
}
