import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../logic/app_scope.dart';
import '../../logic/app_state.dart';
import '../../models/models.dart';
import '../../theme.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/common.dart';
import '../../widgets/pet_form_widgets.dart';

/// Guarda y cierra la hoja; avisa con el messenger capturado antes de cerrar.
void finishSheet(BuildContext context, String? err, String okMsg) {
  final ScaffoldMessengerState msg = ScaffoldMessenger.of(context);
  if (err != null) {
    msg.hideCurrentSnackBar();
    msg.showSnackBar(SnackBar(content: Text(err)));
    return;
  }
  Navigator.pop(context);
  msg.hideCurrentSnackBar();
  msg.showSnackBar(SnackBar(content: Text(okMsg)));
}

/// Fila editable con título, subtítulo y botones editar / eliminar.
class AdminRow extends StatelessWidget {
  const AdminRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.onDelete,
    this.onEdit,
    this.badge,
    this.footer,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onEdit;

  /// null = sin permiso para eliminar (el botón no se muestra).
  final VoidCallback? onDelete;
  final Widget? badge;

  /// Contenido extra bajo el subtítulo (p. ej. el estado del médico).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(child: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
                  if (badge != null) ...[const SizedBox(width: 6), badge!],
                ]),
                Text(subtitle, style: const TextStyle(fontSize: 11.5, color: C.muted)),
                if (footer != null) ...[const SizedBox(height: 6), footer!],
              ],
            ),
          ),
          if (onEdit != null) ...[
            IconBtn(icon: Icons.edit_outlined, onTap: onEdit!, tooltip: 'Editar'),
            const SizedBox(width: 6),
          ],
          if (onDelete != null) IconBtn(icon: Icons.delete_outline, color: C.bad, onTap: onDelete!, tooltip: 'Eliminar'),
        ],
      ),
    );
  }
}

/// Encabezado de sección con enlace "+ Agregar".
class AdminSectionHeader extends StatelessWidget {
  const AdminSectionHeader(this.text, {super.key, this.addLabel, this.onAdd});
  final String text;
  final String? addLabel;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: SectionLabel(text)),
        if (onAdd != null)
          GestureDetector(
            onTap: onAdd,
            child: Text(addLabel ?? '+ Agregar',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.primaryDark)),
          ),
      ],
    );
  }
}

// ======================= MÉDICO =======================

class DoctorSheet extends StatefulWidget {
  const DoctorSheet({super.key, this.doctor});
  final Doctor? doctor;

  @override
  State<DoctorSheet> createState() => _DoctorSheetState();
}

/// Alta / edición de médico con HORARIO SEMANAL: cada día su turno, su hora de
/// comida (opcional) y su guardia nocturna (opcional, termina 8:00 am).
class _DoctorSheetState extends State<DoctorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _esp;
  late final TextEditingController _ced;
  late final TextEditingController _cedEsp;
  late final TextEditingController _bio;
  late final Map<int, Shift> _schedule;
  late final Map<int, int> _guards;
  late bool _enCirugia;
  Uint8List? _photo;

  /// Foto predeterminada del médico (assets/doctors/<id>.jpg). Se sigue
  /// mostrando mientras el Admin no suba/tome otra foto.
  late final String? _asset = widget.doctor?.photoAsset;

  Future<void> _pick(ImageSource source) async {
    final Uint8List? b = await pickPhotoBytes(context, source);
    if (b != null && mounted) setState(() => _photo = b);
  }

  /// Horas cada 30 min de 6:00 am a 11:30 pm.
  static final List<int> _times = <int>[for (int m = 6 * 60; m <= 23 * 60 + 30; m += 30) m];

  /// Inicio posible de la guardia nocturna (8:00 pm – 11:30 pm).
  static final List<int> _guardTimes = <int>[for (int m = 20 * 60; m <= 23 * 60 + 30; m += 30) m];

  @override
  void initState() {
    super.initState();
    final Doctor? d = widget.doctor;
    _name = TextEditingController(text: d?.name ?? '');
    _esp = TextEditingController(text: d?.especialidad ?? 'Médico veterinario');
    _ced = TextEditingController(text: d?.cedula ?? '');
    _cedEsp = TextEditingController(text: d?.cedulaEspecialidad ?? '');
    _bio = TextEditingController(text: d?.bio ?? '');
    _schedule = Map<int, Shift>.from(d?.schedule ?? <int, Shift>{});
    _guards = Map<int, int>.from(d?.guards ?? <int, int>{});
    _enCirugia = d?.status == DoctorStatus.enCirugia;
    _photo = d?.photoBytes;
  }

  @override
  void dispose() {
    _name.dispose();
    _esp.dispose();
    _ced.dispose();
    _cedEsp.dispose();
    _bio.dispose();
    super.dispose();
  }

  Widget _timeBox(String label, int value, List<int> items, ValueChanged<int> onPick) {
    return Expanded(
      child: AppDropdown<int>(
        label: label,
        value: items.contains(value) ? value : null,
        items: items,
        labelOf: minutesLabel,
        onChanged: (int? v) {
          if (v != null) setState(() => onPick(v));
        },
      ),
    );
  }

  Widget _dayCard(int day) {
    final Shift? sh = _schedule[day];
    final int? guard = _guards[day];
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(kWeekdayNames[day]!, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
              ),
              Text(sh == null ? 'Descansa' : 'Trabaja', style: const TextStyle(fontSize: 12, color: C.inkSoft)),
              Switch(
                value: sh != null,
                activeColor: C.primary,
                onChanged: (bool on) => setState(() {
                  if (on) {
                    _schedule[day] = const Shift(9 * 60, 18 * 60, breakStart: 14 * 60, breakEnd: 15 * 60);
                  } else {
                    _schedule.remove(day);
                  }
                }),
              ),
            ],
          ),
          if (sh != null) ...[
            Row(children: [
              _timeBox('Entrada', sh.start, _times, (int v) => _schedule[day] = sh.copyWith(start: v)),
              const SizedBox(width: 8),
              _timeBox('Salida', sh.end, _times, (int v) => _schedule[day] = sh.copyWith(end: v)),
            ]),
            Row(
              children: [
                const Expanded(child: Text('Hora de comida', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                Switch(
                  value: sh.hasBreak,
                  activeColor: C.warn,
                  onChanged: (bool on) => setState(() {
                    _schedule[day] = on
                        ? sh.copyWith(breakStart: 14 * 60, breakEnd: 15 * 60)
                        : sh.copyWith(clearBreak: true);
                  }),
                ),
              ],
            ),
            if (sh.hasBreak)
              Row(children: [
                _timeBox('Comida de', sh.breakStart!, _times, (int v) => _schedule[day] = sh.copyWith(breakStart: v)),
                const SizedBox(width: 8),
                _timeBox('a', sh.breakEnd!, _times, (int v) => _schedule[day] = sh.copyWith(breakEnd: v)),
              ]),
          ],
          Row(
            children: [
              const Expanded(
                child: Text('Guardia nocturna (hasta 8:00 am)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              Switch(
                value: guard != null,
                activeColor: C.bad,
                onChanged: (bool on) => setState(() {
                  if (on) {
                    _guards[day] = 23 * 60;
                  } else {
                    _guards.remove(day);
                  }
                }),
              ),
            ],
          ),
          if (guard != null)
            Row(children: [
              _timeBox('Guardia desde', guard, _guardTimes, (int v) => _guards[day] = v),
            ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: widget.doctor == null ? 'Nuevo médico' : 'Editar médico',
      subtitle: 'Recepción ve esta presentación y el horario al agendar. Solo hay un médico de guardia por noche: '
          'si marcas una guardia, se le quita a quien la tenía ese día.',
      children: [
        Row(
          children: [
            ClipOval(
              child: Container(
                width: 64,
                height: 64,
                color: C.primarySoft,
                alignment: Alignment.center,
                child: _photo != null
                    ? Image.memory(_photo!, width: 64, height: 64, fit: BoxFit.cover)
                    : (_asset != null
                        ? Image.asset(_asset!, width: 64, height: 64, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.person_outline, color: C.primaryDark, size: 30))
                        : const Icon(Icons.person_outline, color: C.primaryDark, size: 30)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (deviceHasCamera)
                    AppButton('Tomar foto', icon: Icons.photo_camera_outlined, small: true, expand: false,
                        kind: BtnKind.ghost, onPressed: () => _pick(ImageSource.camera)),
                  AppButton('Galería', icon: Icons.photo_library_outlined, small: true, expand: false,
                      kind: BtnKind.ghost, onPressed: () => _pick(ImageSource.gallery)),
                  if (_photo != null)
                    AppButton('Quitar foto', small: true, expand: false, kind: BtnKind.danger,
                        onPressed: () => setState(() => _photo = null)),
                ],
              ),
            ),
          ],
        ),
        AppField(label: 'Nombre', controller: _name, hint: 'Dr. / Dra.'),
        AppField(label: 'Especialidad', controller: _esp),
        AppField(
          label: 'Cédula profesional (opcional, máx. 8 dígitos)',
          controller: _ced,
          hint: 'Vacío = pendiente de captura',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(8),
          ],
        ),
        AppField(
          label: 'Cédula de especialidad (opcional, máx. 8 dígitos)',
          controller: _cedEsp,
          hint: 'Ej. oftalmología, anestesia…',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(8),
          ],
        ),
        AppField(
          label: 'Presentación (qué hace, en qué se enfoca)',
          controller: _bio,
          maxLines: 3,
          hint: 'Ej. Consulta general, vacunación y medicina preventiva.',
        ),
        const SectionLabel('Horario semanal'),
        for (final int d in kWeekdays) _dayCard(d),
        Row(
          children: [
            const Expanded(child: Text('Estado: En cirugía (no disponible)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
            Switch(value: _enCirugia, activeColor: C.primary, onChanged: (bool v) => setState(() => _enCirugia = v)),
          ],
        ),
        AppButton('Guardar', onPressed: () {
          final String? err = state.saveDoctor(
            id: widget.doctor?.id,
            name: _name.text,
            especialidad: _esp.text,
            cedula: _ced.text,
            cedulaEspecialidad: _cedEsp.text,
            bio: _bio.text,
            photo: _photo,
            schedule: _schedule,
            guards: _guards,
            status: _enCirugia ? DoctorStatus.enCirugia : DoctorStatus.disponible,
          );
          finishSheet(context, err, 'Médico guardado');
        }),
      ],
    );
  }
}

// ======================= CHOFER =======================

class DriverSheet extends StatefulWidget {
  const DriverSheet({super.key, required this.driver});
  final Driver driver;

  @override
  State<DriverSheet> createState() => _DriverSheetState();
}

class _DriverSheetState extends State<DriverSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.driver.name);
  late final TextEditingController _vehicle = TextEditingController(text: widget.driver.vehicle);
  late final TextEditingController _plates = TextEditingController(text: widget.driver.plates);
  late final TextEditingController _phone = TextEditingController(text: phoneDigits10(widget.driver.phone));

  @override
  void dispose() {
    _name.dispose();
    _vehicle.dispose();
    _plates.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Editar chofer',
      subtitle: 'El teléfono solo lo ve Recepción: el cliente nunca contacta al chofer. Los choferes nuevos se crean con "Crear empleado".',
      children: [
        AppField(label: 'Nombre', controller: _name),
        AppField(label: 'Vehículo', controller: _vehicle, hint: 'Marca, modelo y color'),
        AppField(label: 'Placas', controller: _plates, hint: 'ABC-123-A'),
        AppField(label: 'Teléfono de contacto', controller: _phone, keyboardType: TextInputType.phone),
        AppButton('Guardar', onPressed: () {
          final String? err = state.saveDriver(
            id: widget.driver.id,
            name: _name.text,
            vehicle: _vehicle.text,
            plates: _plates.text,
            phone: _phone.text,
          );
          finishSheet(context, err, 'Chofer guardado');
        }),
      ],
    );
  }
}

// ======================= CREAR EMPLEADO =======================

/// El Administrador da de alta a Recepción, Chofer u otro Administrador con una
/// contraseña provisional (el empleado la cambia en su primer inicio de sesión).
class EmployeeSheet extends StatefulWidget {
  const EmployeeSheet({super.key});

  @override
  State<EmployeeSheet> createState() => _EmployeeSheetState();
}

class _EmployeeSheetState extends State<EmployeeSheet> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  Role _role = Role.recepcion;
  bool _busy = false;

  /// Última contraseña generada (se muestra para copiarla).
  String? _generated;

  void _generate() {
    final String pass = Validators.generatePassword(length: 10);
    setState(() {
      _generated = pass;
      _pass.text = pass;
    });
  }

  Future<void> _copy() async {
    final String? pass = _generated;
    if (pass == null) return;
    await Clipboard.setData(ClipboardData(text: pass));
    if (mounted) toast(context, 'Contraseña copiada al portapapeles');
  }

  static String roleLabel(Role r) {
    switch (r) {
      case Role.recepcion:
        return 'Recepción';
      case Role.chofer:
        return 'Chofer';
      case Role.admin:
        return 'Administrador';
      case Role.cliente:
        return 'Cliente';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Crear empleado',
      subtitle: 'Se le pedirá cambiar la contraseña provisional al entrar por primera vez. ${Validators.passwordRule}',
      children: [
        AppField(label: 'Nombre completo', controller: _name),
        AppField(label: 'Correo', controller: _email, keyboardType: TextInputType.emailAddress),
        AppDropdown<Role>(
          label: 'Rol',
          value: _role,
          // Cualquier Administrador crea Recepción, Chofer u otro Administrador.
          items: state.creatableRoles,
          labelOf: roleLabel,
          onChanged: (Role? v) => setState(() => _role = v ?? _role),
        ),
        AppField(label: 'Contraseña provisional', controller: _pass, obscure: true),
        Row(
          children: [
            Expanded(
              child: AppButton('Generar contraseña aleatoria',
                  icon: Icons.casino_outlined, kind: BtnKind.ghost, small: true, onPressed: _generate),
            ),
          ],
        ),
        if (_generated != null)
          AppCard(
            color: C.primarySoft,
            borderColor: C.primary,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Contraseña generada (10 caracteres)',
                          style: TextStyle(fontSize: 11.5, color: C.inkSoft)),
                      const SizedBox(height: 2),
                      SelectableText(
                        _generated!,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          fontFamily: 'monospace',
                          color: C.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppButton('Copiar', icon: Icons.copy, small: true, expand: false, onPressed: _copy),
              ],
            ),
          ),
        if (_generated != null)
          const Text(
            'Compártela con el empleado por un medio privado. Se le pedirá cambiarla al entrar.',
            style: TextStyle(fontSize: 11, color: C.muted),
          ),
        AppButton(_busy ? 'Creando…' : 'Crear empleado', loading: _busy, onPressed: _busy ? null : () async {
          setState(() => _busy = true);
          // La cuenta se crea en el servidor (Supabase Auth) con una función segura.
          final String? err = await state.createEmployee(
            name: _name.text,
            email: _email.text,
            roleOf: _role,
            tempPassword: _pass.text,
          );
          if (!context.mounted) return;
          setState(() => _busy = false);
          finishSheet(context, err, 'Empleado creado');
        }),
      ],
    );
  }
}

// ======================= SERVICIO =======================

class ServiceSheet extends StatefulWidget {
  const ServiceSheet({super.key, this.service});
  final Service? service;

  @override
  State<ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<ServiceSheet> {
  late final TextEditingController _label = TextEditingController(text: widget.service?.label ?? '');
  late final TextEditingController _minutes = TextEditingController(text: '${widget.service?.minutes ?? 30}');
  late final TextEditingController _price = TextEditingController(text: '${widget.service?.price ?? 0}');
  late final TextEditingController _discount =
      TextEditingController(text: widget.service?.discountPct == null ? '' : '${widget.service!.discountPct}');
  late DateTime? _until = widget.service?.discountUntil;

  @override
  void dispose() {
    _label.dispose();
    _minutes.dispose();
    _price.dispose();
    _discount.dispose();
    super.dispose();
  }

  Future<void> _pickUntil() async {
    final DateTime today = dateOnly(DateTime.now());
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _until != null && !_until!.isBefore(today) ? _until! : addDays(today, 7),
      firstDate: today,
      lastDate: addDays(today, 365),
      helpText: 'Vigente hasta',
    );
    if (d != null) setState(() => _until = d);
  }

  /// Vista previa del precio final mientras se escribe.
  String _preview() {
    final int? price = int.tryParse(_price.text.replaceAll(RegExp(r'[\s$,]'), ''));
    final int? pct = int.tryParse(_discount.text.trim());
    if (price == null || pct == null || pct <= 0 || pct > 90) return '';
    return 'Precio con descuento: ${money((price * (100 - pct) / 100).round())} (antes ${money(price)})';
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: widget.service == null ? 'Nuevo servicio' : 'Editar servicio',
      subtitle: 'Los cambios aplican a citas nuevas; las ya agendadas conservan su costo y duración.',
      children: [
        AppField(label: 'Nombre', controller: _label),
        AppField(label: 'Duración en minutos (0 = variable)', controller: _minutes, keyboardType: TextInputType.number),
        AppField(
          label: 'Costo',
          controller: _price,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
        ),
        const SectionLabel('Descuento temporal (opcional)'),
        AppField(
          label: 'Porcentaje de descuento (ej. 10)',
          controller: _discount,
          hint: 'Vacío = sin descuento',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          onChanged: (_) => setState(() {}),
        ),
        Row(
          children: [
            Expanded(
              child: AppButton(
                _until == null ? 'Elegir fecha límite' : 'Vigente hasta ${formatDateShort(_until!)}',
                icon: Icons.event_outlined,
                kind: BtnKind.ghost,
                small: true,
                onPressed: _pickUntil,
              ),
            ),
            if (_until != null || _discount.text.isNotEmpty) ...[
              const SizedBox(width: 8),
              AppButton('Quitar', small: true, expand: false, kind: BtnKind.ghost, onPressed: () {
                setState(() {
                  _until = null;
                  _discount.clear();
                });
              }),
            ],
          ],
        ),
        if (_preview().isNotEmpty)
          Text(_preview(), style: const TextStyle(fontSize: 12, color: C.good, fontWeight: FontWeight.w700)),
        AppButton('Guardar', onPressed: () {
          final int? mins = int.tryParse(_minutes.text.trim());
          final int? price = int.tryParse(_price.text.replaceAll(RegExp(r'[\s$,]'), ''));
          if (mins == null || price == null) {
            toast(context, 'Duración y costo deben ser números');
            return;
          }
          final int? pct = _discount.text.trim().isEmpty ? null : int.tryParse(_discount.text.trim());
          final String? err = state.saveService(
            id: widget.service?.id,
            label: _label.text,
            minutes: mins,
            price: price,
            discountPct: pct,
            discountUntil: _until,
          );
          finishSheet(context, err, 'Servicio guardado');
        }),
      ],
    );
  }
}

// ======================= AUMENTO DE PRECIOS =======================

class PriceSheet extends StatefulWidget {
  const PriceSheet({super.key});

  @override
  State<PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<PriceSheet> {
  final TextEditingController _pct = TextEditingController(text: '5');

  @override
  void dispose() {
    _pct.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Aumento anual de precios',
      subtitle: 'Se aplica el mismo porcentaje a todos los servicios con costo.',
      children: [
        AppField(label: 'Porcentaje (%)', controller: _pct, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        AppButton('Aplicar aumento', onPressed: () {
          final double? pct = double.tryParse(_pct.text.trim().replaceAll(',', '.'));
          final String? err = state.applyPriceIncrease(pct ?? double.nan);
          finishSheet(context, err, 'Precios actualizados');
        }),
      ],
    );
  }
}

// ======================= DESCUENTO MASIVO =======================

/// Aplica el mismo porcentaje de descuento a TODOS los servicios con costo,
/// con fecha límite de vigencia. Mientras esté vigente se muestra el precio
/// original tachado y el precio promocional.
class BulkDiscountSheet extends StatefulWidget {
  const BulkDiscountSheet({super.key});

  @override
  State<BulkDiscountSheet> createState() => _BulkDiscountSheetState();
}

class _BulkDiscountSheetState extends State<BulkDiscountSheet> {
  final TextEditingController _pct = TextEditingController(text: '10');
  DateTime? _until;

  @override
  void dispose() {
    _pct.dispose();
    super.dispose();
  }

  Future<void> _pickUntil() async {
    final DateTime today = dateOnly(DateTime.now());
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _until ?? addDays(today, 7),
      firstDate: today,
      lastDate: addDays(today, 365),
      helpText: 'Vigente hasta',
    );
    if (d != null) setState(() => _until = d);
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context);
    final int? pct = int.tryParse(_pct.text.trim());
    final List<Service> priced = state.services.where((Service s) => s.price > 0).toList();
    final bool validPct = pct != null && pct >= 1 && pct <= 90;
    return SheetBody(
      title: 'Aplicar descuento masivo',
      subtitle: 'El mismo porcentaje para todos los servicios con costo (${priced.length}). '
          'Reemplaza los descuentos individuales que tengan. Las citas ya agendadas conservan su precio.',
      children: [
        AppField(
          label: 'Porcentaje de descuento (1 a 90)',
          controller: _pct,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          onChanged: (_) => setState(() {}),
        ),
        AppButton(
          _until == null ? 'Elegir fecha límite' : 'Vigente hasta ${formatDateShort(_until!)} (incluido)',
          icon: Icons.event_outlined,
          kind: BtnKind.ghost,
          small: true,
          onPressed: _pickUntil,
        ),
        if (validPct) ...[
          const SectionLabel('Vista previa'),
          for (final Service s in priced)
            Row(
              children: [
                Expanded(child: Text(s.label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                Text(money(s.price),
                    style: const TextStyle(
                        fontSize: 12, color: C.muted, decoration: TextDecoration.lineThrough)),
                const SizedBox(width: 8),
                Text(money((s.price * (100 - pct!) / 100).round()),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.good)),
              ],
            ),
        ],
        AppButton('Aplicar a todos', icon: Icons.local_offer_outlined, onPressed: () {
          final String? err = state.applyBulkDiscount(pct ?? 0, _until);
          finishSheet(context, err, 'Descuento de ${pct ?? 0} % aplicado a ${priced.length} servicios');
        }),
        if (state.services.any((Service s) => s.discountPct != null))
          AppButton('Quitar todos los descuentos', kind: BtnKind.danger, onPressed: () {
            final String? err = state.clearAllDiscounts();
            finishSheet(context, err, 'Descuentos eliminados');
          }),
      ],
    );
  }
}

// ======================= DATOS DE LA CLÍNICA =======================

class ClinicSheet extends StatefulWidget {
  const ClinicSheet({super.key});

  @override
  State<ClinicSheet> createState() => _ClinicSheetState();
}

class _ClinicSheetState extends State<ClinicSheet> {
  TextEditingController? _name;
  TextEditingController? _address;
  TextEditingController? _phone;
  TextEditingController? _wa;
  TextEditingController? _mail;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phone == null) {
      final ClinicInfo c = AppScope.of(context, listen: false).clinic;
      _name = TextEditingController(text: c.name);
      _address = TextEditingController(text: c.address);
      _phone = TextEditingController(text: phoneDigits10(c.phone));
      _wa = TextEditingController(text: phoneDigits10(c.whatsapp));
      _mail = TextEditingController(text: c.email);
    }
  }

  @override
  void dispose() {
    _name?.dispose();
    _address?.dispose();
    _phone?.dispose();
    _wa?.dispose();
    _mail?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Datos de la clínica',
      children: [
        AppField(label: 'Nombre de la clínica', controller: _name),
        AppField(label: 'Dirección', controller: _address, prefixIcon: Icons.place_outlined),
        AppField(label: 'Teléfono (Llamar / Urgencias)', controller: _phone, keyboardType: TextInputType.phone),
        AppField(
          label: 'WhatsApp (10 dígitos, la lada +52 se agrega sola)',
          controller: _wa,
          keyboardType: TextInputType.phone,
        ),
        AppField(label: 'Correo', controller: _mail, keyboardType: TextInputType.emailAddress),
        AppButton('Guardar', onPressed: () {
          final String? err = state.updateClinic(
            name: _name!.text,
            address: _address!.text,
            phone: _phone!.text,
            whatsapp: _wa!.text,
            email: _mail!.text,
          );
          finishSheet(context, err, 'Datos de la clínica actualizados');
        }),
      ],
    );
  }
}

// ======================= EDITAR CUENTA DE EMPLEADO =======================

/// Edita nombre, correo y teléfono de una cuenta de Recepción o Administración.
/// AppState valida que nadie se desactive o elimine a sí mismo.
class StaffSheet extends StatefulWidget {
  const StaffSheet({super.key, required this.user});
  final AppUser user;

  @override
  State<StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends State<StaffSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.user.name);
  late final TextEditingController _email = TextEditingController(text: widget.user.email);
  late final TextEditingController _phone = TextEditingController(text: phoneDigits10(widget.user.phone));

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = AppScope.of(context, listen: false);
    return SheetBody(
      title: 'Editar cuenta',
      subtitle: widget.user.role.label,
      children: [
        AppField(label: 'Nombre completo', controller: _name),
        AppField(label: 'Correo', controller: _email, keyboardType: TextInputType.emailAddress),
        AppField(label: 'Teléfono (opcional)', controller: _phone, keyboardType: TextInputType.phone),
        AppButton('Guardar', onPressed: () {
          final String? err = state.updateStaffAccount(
            id: widget.user.id,
            name: _name.text,
            email: _email.text,
            phone: _phone.text,
          );
          finishSheet(context, err, 'Cuenta actualizada');
        }),
      ],
    );
  }
}
