import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../logic/app_state.dart';
import '../models/models.dart';
import '../theme.dart';
import '../utils/formatters.dart';
import 'common.dart';

// =============================================================================
// Piezas para presentar a los médicos (Recepción y Administración):
//  - [DoctorPresentationCard]: foto/iniciales, especialidad, presentación,
//    horario del día, hora de comida y estado. Recepción la toca para elegir
//    al médico ANTES de ver los horarios.
//  - [WeeklyScheduleTable]: horario de lunes a domingo con comida y guardia.
// =============================================================================

/// Foto del médico (si el Admin subió una) o sus iniciales.
class DoctorAvatar extends StatelessWidget {
  const DoctorAvatar(this.doctor, {super.key, this.size = 46});
  final Doctor doctor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Uint8List? photo = doctor.photoBytes;
    if (photo != null) {
      return ClipOval(
        child: Image.memory(photo, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    final String? asset = doctor.photoAsset;
    if (asset != null) {
      return ClipOval(
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => InitialsAvatar(doctor.initials, size: size),
        ),
      );
    }
    return InitialsAvatar(doctor.initials, size: size);
  }
}

PillKind doctorPillKind(DoctorStatus s) {
  if (s == DoctorStatus.disponible) return PillKind.good;
  if (s == DoctorStatus.enCirugia) return PillKind.bad;
  return PillKind.neutral;
}

/// Tarjeta de presentación del médico para un día.
class DoctorPresentationCard extends StatelessWidget {
  const DoctorPresentationCard({
    super.key,
    required this.doctor,
    required this.state,
    required this.day,
    this.selected = false,
    this.onTap,
    this.trailing,
    this.freeSlots,
    this.showLiveStatus = true,
    this.disableWhenOff = true,
  });

  final Doctor doctor;
  final AppState state;
  final DateTime day;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// Horarios libres ese día (null = no se muestra el conteo).
  final int? freeSlots;

  /// Muestra el estado del momento (disponible, en cirugía…). El cliente solo
  /// ve "Disponible / Hora de comida / Descansa", nunca datos internos.
  final bool showLiveStatus;

  /// true = si descansa ese día no se puede tocar (selector de Recepción).
  final bool disableWhenOff;

  @override
  Widget build(BuildContext context) {
    final Shift? shift = doctor.shiftOn(day);
    final bool isToday = sameDay(day, DateTime.now());
    final bool off = shift == null;
    return Opacity(
      opacity: off && onTap != null && disableWhenOff ? 0.55 : 1,
      child: AppCard(
        borderColor: selected ? C.primary : null,
        color: selected ? C.primarySoft : null,
        onTap: off && disableWhenOff ? null : onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DoctorAvatar(doctor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(doctor.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                      Text(
                        doctor.cedula.isEmpty ? doctor.especialidad : '${doctor.especialidad} · ${doctor.cedulaLabel}',
                        style: const TextStyle(fontSize: 11.5, color: C.inkSoft, fontWeight: FontWeight.w600),
                      ),
                      if (doctor.bio.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(doctor.bio, style: const TextStyle(fontSize: 12, color: C.inkSoft)),
                      ],
                    ],
                  ),
                ),
                if (selected) const Icon(Icons.check_circle, color: C.primary),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Pill(shift == null ? 'Descansa ${formatDateShort(day)}' : 'Turno ${shift.label}',
                    kind: shift == null ? PillKind.neutral : PillKind.info),
                if (shift != null && shift.hasBreak) Pill('Comida ${shift.breakLabel}', kind: PillKind.warn),
                if (doctor.hasGuardOn(day))
                  Pill('Guardia ${minutesLabel(doctor.guards[day.weekday]!)} – 8:00 am', kind: PillKind.bad),
                if (isToday && showLiveStatus)
                  Pill(state.doctorStatusLabel(doctor), kind: doctorPillKind(state.doctorStatus(doctor))),
                if (freeSlots != null && !off)
                  Pill(freeSlots == 0 ? 'Sin horarios libres' : '$freeSlots horarios libres',
                      kind: freeSlots == 0 ? PillKind.bad : PillKind.good),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tabla de lunes a domingo: turno, comida y guardia de un médico.
class WeeklyScheduleTable extends StatelessWidget {
  const WeeklyScheduleTable({super.key, required this.doctor, this.highlightDay});

  final Doctor doctor;

  /// Día a resaltar (normalmente hoy), con DateTime.weekday.
  final int? highlightDay;

  @override
  Widget build(BuildContext context) {
    const TextStyle head = TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: C.muted);
    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: FixedColumnWidth(40),
        1: FlexColumnWidth(1.25),
        2: FlexColumnWidth(1.1),
        3: FlexColumnWidth(0.9),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        const TableRow(children: [
          Padding(padding: EdgeInsets.only(bottom: 4), child: Text('Día', style: head)),
          Text('Turno', style: head),
          Text('Comida', style: head),
          Text('Guardia', style: head),
        ]),
        for (final int d in kWeekdays) _row(d),
      ],
    );
  }

  TableRow _row(int d) {
    final Shift? sh = doctor.schedule[d];
    final int? guard = doctor.guards[d];
    final bool hl = highlightDay == d;
    final TextStyle st = TextStyle(
      fontSize: 11.5,
      fontWeight: hl ? FontWeight.w800 : FontWeight.w600,
      color: sh == null ? C.muted : C.ink,
    );
    return TableRow(
      decoration: BoxDecoration(
        color: hl ? C.primarySoft : null,
        border: const Border(top: BorderSide(color: C.line)),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Text(kWeekdayAbbr[d]!, style: st),
        ),
        Text(sh?.label ?? 'Descansa', style: st),
        Text(sh == null ? '—' : (sh.hasBreak ? sh.breakLabel : 'Sin comida'),
            style: st.copyWith(color: sh != null && sh.hasBreak ? C.warn : C.muted)),
        Text(guard == null ? '—' : minutesLabel(guard),
            style: st.copyWith(color: guard == null ? C.muted : C.bad, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
