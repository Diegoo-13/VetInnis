import 'dart:async';

import 'package:flutter/material.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/doctor_widgets.dart';
import 'admin_sheets.dart';

/// Pestaña 2 del Administrador: personal (médicos, choferes y cuentas de empleados).
///
/// Cualquier Administrador gestiona a todo el personal (otros administradores,
/// Recepción, Choferes y Médicos). Sobre SU PROPIA cuenta no aparecen los
/// botones de desactivar ni eliminar (evita auto-bloqueos); sus datos los
/// edita desde Perfil.
class AdminStaffTab extends StatelessWidget {
  const AdminStaffTab({super.key});

  /// Ejecuta una acción (sincrónica o del servidor) y avisa el resultado.
  Future<void> _run(BuildContext context, FutureOr<String?> Function() action, String okMsg) async {
    // Se toma antes del await: la fila puede desaparecer al eliminarla.
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    final String? err = await action();
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Text(err ?? okMsg), duration: const Duration(milliseconds: 2600)));
  }

  PillKind _kindOf(DoctorStatus s) {
    switch (s) {
      case DoctorStatus.disponible:
        return PillKind.good;
      case DoctorStatus.enCirugia:
        return PillKind.bad;
      case DoctorStatus.descanso:
        return PillKind.neutral;
      case DoctorStatus.fueraDeTurno:
        return PillKind.neutral;
    }
  }

  /// Enlace de acción compacto (mismo estilo que "Marcar en cirugía").
  Widget _quickAction(String text, VoidCallback onTap, {Color color = C.primaryDark, IconData? icon}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 3)],
            Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteDoctor(BuildContext context, AppState state, Doctor d) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('¿Eliminar médico?'),
        content: Text(
          'Se dará de baja definitivamente a ${d.name}. Su historial de citas pasadas se conservará, '
          'pero ya no aparecerá en la lista.\n\nSi solo quieres suspenderlo temporalmente, usa "Desactivar".',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, eliminar'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _run(context, () => state.deleteDoctor(d.id), 'Médico eliminado');
    }
  }

  Widget _doctorRow(BuildContext context, AppState state, Doctor d) {
    final bool inSurgery = d.status == DoctorStatus.enCirugia;
    final DateTime now = DateTime.now();
    final Shift? today = d.shiftOn(now);
    return AdminRow(
      title: d.name,
      subtitle: '${d.especialidad} · ${d.cedula.isEmpty ? 'Cédula pendiente de captura' : d.cedulaLabel}\n'
          'Hoy: ${today == null ? 'descansa' : today.label}'
          '${today != null && today.hasBreak ? ' · comida ${today.breakLabel}' : ''}\n'
          'Descansa: ${d.restDaysLabel}${d.guardia ? ' · Guardia: ${d.guardsLabel}' : ''}',
      badge: !d.active
          ? const Pill('Desactivado', kind: PillKind.neutral)
          : (d.hasGuardOn(now) ? const Pill('Guardia hoy', kind: PillKind.bad) : null),
      footer: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (d.active) ...[
            Pill(state.doctorStatusLabel(d), kind: _kindOf(state.doctorStatus(d))),
            _quickAction(
              inSurgery ? 'Marcar disponible' : 'Marcar en cirugía',
              () => _run(
                context,
                () => state.setDoctorStatus(d.id, inSurgery ? DoctorStatus.disponible : DoctorStatus.enCirugia),
                inSurgery ? '${d.name}: Disponible' : '${d.name}: En cirugía',
              ),
            ),
            _quickAction(
              'Horario semanal',
              () => _showWeek(context, d),
              icon: Icons.calendar_view_week_outlined,
            ),
          ],
          _quickAction(
            d.active ? 'Desactivar' : 'Activar',
            () => _run(
              context,
              () => state.setDoctorActive(d.id, !d.active),
              d.active ? '${d.name}: desactivado' : '${d.name}: activado',
            ),
            icon: d.active ? Icons.block : Icons.check_circle_outline,
            color: d.active ? C.warn : C.good,
          ),
        ],
      ),
      onEdit: () => showAppSheet<void>(context, DoctorSheet(doctor: d)),
      onDelete: () => _confirmDeleteDoctor(context, state, d),
    );
  }

  void _showWeek(BuildContext context, Doctor d) {
    showAppSheet<void>(
      context,
      Builder(builder: (BuildContext ctx) {
        return SheetBody(
          title: 'Horario de ${d.name}',
          subtitle: 'Turno, hora de comida y guardia nocturna (termina a las 8:00 am).',
          children: [
            AppCard(child: WeeklyScheduleTable(doctor: d, highlightDay: DateTime.now().weekday)),
            AppButton('Editar horario', icon: Icons.edit_outlined, onPressed: () {
              Navigator.pop(ctx);
              showAppSheet<void>(context, DoctorSheet(doctor: d));
            }),
            AppButton('Cerrar', kind: BtnKind.ghost, onPressed: () => Navigator.pop(ctx)),
          ],
        );
      }),
    );
  }

  Widget _activeToggle(BuildContext context, AppState state, AppUser u) {
    return _quickAction(
      u.active ? 'Desactivar' : 'Activar',
      () => _run(
        context,
        () => state.setAccountActive(u.id, !u.active),
        u.active ? '${u.name}: cuenta desactivada' : '${u.name}: cuenta activada',
      ),
      icon: u.active ? Icons.block : Icons.check_circle_outline,
      color: u.active ? C.warn : C.good,
    );
  }

  Widget? _accountBadge(AppUser u) {
    if (!u.active) return const Pill('Desactivada', kind: PillKind.neutral);
    if (u.mustChangePassword) return const Pill('Contraseña provisional', kind: PillKind.warn);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final List<AppUser> staff = state.repo.staff;
    return TabPage(
      header: const RootBar(title: 'Personal'),
      children: [
        AppButton('Crear empleado',
            icon: Icons.person_add_alt_1_outlined, onPressed: () => showAppSheet<void>(context, const EmployeeSheet())),
        AdminSectionHeader('Médicos', onAdd: () => showAppSheet<void>(context, const DoctorSheet())),
        for (final Doctor d in state.doctors) _doctorRow(context, state, d),
        const AdminSectionHeader('Choferes'),
        for (final Driver d in state.drivers)
          AdminRow(
            title: d.name,
            subtitle: '${d.hasVehicle ? '${d.vehicle} · Placas ${d.plates}' : 'Sin vehículo asignado'}\n${d.email}'
                '${d.phone.isEmpty ? '' : ' · ${d.phone}'}',
            badge: _accountBadge(d),
            footer: state.canManageAccount(d) ? _activeToggle(context, state, d) : null,
            onEdit: () => showAppSheet<void>(context, DriverSheet(driver: d)),
            onDelete: () => _run(context, () => state.deleteDriver(d.id), 'Chofer eliminado'),
          ),
        const AdminSectionHeader('Recepción y administración'),
        for (final AppUser u in staff)
          AdminRow(
            title: state.isSelf(u) ? '${u.name} (tú)' : u.name,
            subtitle: state.isSelf(u)
                ? '${u.role.label} · ${u.email}\nTu sesión activa: no puedes desactivarla ni eliminarla.'
                : '${u.role.label} · ${u.email}',
            badge: state.isSelf(u) ? const Pill('Sesión activa', kind: PillKind.info) : _accountBadge(u),
            // Sin permiso = sin botones (no solo deshabilitados).
            footer: state.canManageAccount(u) ? _activeToggle(context, state, u) : null,
            onEdit: state.canManageAccount(u) ? () => showAppSheet<void>(context, StaffSheet(user: u)) : null,
            onDelete: state.canManageAccount(u)
                ? () => _run(context, () => state.deleteStaff(u.id), 'Cuenta eliminada')
                : null,
          ),
      ],
    );
  }
}
