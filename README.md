# VetInnis — Sistema Integral de Gestión Veterinaria

Aplicación multirrol hecha con **Flutter** y **Supabase** para la **Clínica Veterinaria Innis** (Dolores Hidalgo, Guanajuato).

## 1. Descripción general

VetInnis digitaliza la operación diaria de la clínica y conecta en un mismo sistema a clientes, recepción, choferes y administración:

- **Citas:** agenda de varias mascotas y servicios en una sola cita, con folio, asignación de médico y consultorio y control de empalmes.
- **Mascotas:** registro de datos generales, foto e historial de citas.
- **Horarios y guardias médicas:** turnos semanales, hora de comida y guardia nocturna.
- **Cirugías:** bloqueo del horario del médico y cancelación de las citas afectadas.
- **Servicio a domicilio:** asignación de chofer y seguimiento por estados del viaje.

> **Alcance:** la app no maneja expedientes clínicos (diagnósticos, recetas ni tratamientos). El seguimiento a domicilio se basa en estados que marca el chofer; no hay rastreo GPS en vivo. El pago se realiza exclusivamente en la sucursal.

### Despliegue en producción

| Plataforma | Enlace |
|---|---|
| Web / PWA (iOS y navegadores) | https://diegoo-13.github.io/VetInnis_Web/ |
| Android (APK oficial) | https://clinicaveterinariainnis.itch.io/vetinnis |

## 2. Manual de usuario

### 2.1 Instalación y acceso

#### En Android (APK oficial)

1. Ingresa a [clinicaveterinariainnis.itch.io/vetinnis](https://clinicaveterinariainnis.itch.io/vetinnis) y presiona **Download**.
2. Abre el archivo `app-release.apk` desde tus notificaciones o la carpeta **Descargas**.
3. Si Android solicita permiso para orígenes desconocidos, entra a **Configuración** y activa **Confiar en esta fuente** (si Google Play Protect muestra un aviso, selecciona **Instalar de todas formas**).
4. Presiona **Instalar** y abre la aplicación.

#### En iPhone / iPad (PWA desde Safari)

1. Abre **Safari** y entra a [diegoo-13.github.io/VetInnis_Web/](https://diegoo-13.github.io/VetInnis_Web/).
2. Toca el botón **Compartir** (cuadro con flecha hacia arriba en la barra inferior).
3. Selecciona **Agregar a pantalla de inicio** y confirma con **Agregar**.
4. Abre el ícono de **VetInnis** desde tu pantalla de inicio.

#### Inicio de sesión y tipos de cuenta

- **Clientes (dueños de mascota):** crean su propia cuenta en la pestaña **Registrarme** (con correo y contraseña de mínimo 8 caracteres con letra y número, o mediante **Continuar con Google**). Si olvidan su contraseña, pueden recuperarla con el código de 8 dígitos enviado a su correo.
- **Personal de la clínica (Recepción, Chofer y Administrador):** no se registran por fuera; el Administrador crea sus cuentas y entrega una contraseña provisional que el sistema obliga a cambiar en el primer inicio de sesión.

### 2.2 Guía para el Cliente (dueño de mascota)

1. **Registrar una mascota:**
   - Entra a la pestaña **Mascotas** y toca **+ Agregar mascota**.
   - Captura nombre, especie, raza, color, fecha de nacimiento y opcionalmente sube una fotografía.
2. **Agendar una cita en clínica o a domicilio:**
   - En **Inicio** o **Citas**, presiona **Agendar cita**.
   - Selecciona una o varias mascotas y elige los servicios requeridos.
   - Si deseas atención con un veterinario en particular, selecciona tu **médico de preferencia** (solo aparecen médicos activos disponibles).
   - Elige fecha y horario disponible.
   - *(Opcional)* Activa **Servicio a domicilio**, captura tu ubicación mediante GPS o pegando el enlace de Google Maps, indica el tamaño de transportadora, si requiere viaje de regreso y si viajará un acompañante.
   - Confirma la reserva; el sistema generará un folio único por mascota/servicio.
3. **Consultar y gestionar citas:**
   - En **Citas** puedes consultar tus citas próximas, ver el estado del traslado a domicilio, revisar tu historial y **Cancelar / Reprogramar** (disponible siempre que la mascota no esté ya en sala de espera ni el chofer en camino).
   - Si Recepción envía una propuesta de cambio de horario, recíbela en **Avisos** para aceptarla o rechazarla.
4. **Perfil y contacto:**
   - En **Perfil** puedes actualizar tus datos personales o contactar directamente a la clínica.

### 2.3 Guía para Recepción

1. **Control de agenda diaria:**
   - En la pestaña **Agenda**, filtra las citas del día por modalidad (**Todas**, **En Clínica**, **A Domicilio**, **En sala**) o por consultorio (1 al 4), o busca directamente por folio, cliente, teléfono, correo o mascota.
2. **Registrar cita presencial o telefónica:**
   - Presiona **Nueva cita**, busca o da de alta al paciente y su mascota, elige los servicios y asigna médico y consultorio de forma manual o automática.
3. **Flujo de atención en sucursal:**
   - Cambia el estado de cada cita conforme avanza la visita: **Confirmar** → **Check-in (En sala)** → **Concluir**.
   - Si se requiere mover una cita, usa **Reprogramar** o **Proponer nuevo horario** al cliente.
4. **Médicos, cirugías, avisos y domicilio:**
   - En **Médicos**, consulta turnos, horarios de comida y guardia nocturna, o registra **Cirugías** y apartados de horario para bloquear al doctor y cancelar citas afectadas.
   - En **Avisos**, envía recordatorios dentro de la app, por WhatsApp o llamada.
   - En **Domicilio**, asigna o reasigna un chofer a las recolecciones pendientes y corrige la ubicación del domicilio si es necesario.

### 2.4 Guía para Chofer (servicio a domicilio)

1. **Consultar rutas asignadas:**
   - En la pantalla **Rutas**, revisa los viajes asignados y completados, filtrando por día.
2. **Iniciar navegación:**
   - Abre el detalle del viaje para consultar las mascotas, tamaño de transportadora, dirección, distancia y tiempo estimados, y toca **Abrir en Google Maps** para trazar la ruta desde la clínica.
3. **Actualizar estados del traslado:**
   - Avanza paso a paso el estado del servicio para notificar al cliente y a Recepción:
     `Asignado` → `En camino` → `Llegué al domicilio` → `Regresando a clínica` → `Concluido`.
   - Por seguridad operativa, el sistema bloquea iniciar un viaje mientras otro siga en curso. Si surge algún imprevisto, usa el botón de llamada directa a **Recepción** (por privacidad, el chofer no visualiza el teléfono ni el correo del cliente).

### 2.5 Guía para Administrador

1. **Supervisión diaria (Panel):**
   - Consulta el resumen del día con citas por estado, pacientes nuevos, servicios a domicilio e ingreso esperado frente a cobrado.
2. **Gestión de empleados (Recepción, Chofer, Administrador):**
   - En **Personal**, toca **Crear empleado**, ingresa sus datos, asigna su rol y comparte la contraseña provisional generada.
   - Puedes activar, desactivar o eliminar cuentas de personal (con protección de la cuenta propia) y editar el vehículo y placas de los choferes.
3. **Gestión de médicos veterinarios:**
   - **Alta y edición:** presiona **+ Agregar** en la sección **Médicos** para capturar nombre, especialidad, cédula profesional y foto, o usa el ícono de lápiz para editar sus datos.
   - **Turnos y cirugías:** configura su **Horario semanal** (días laborales, hora de comida y guardias nocturnas) o usa **Marcar en cirugía** cuando entre a quirófano.
   - **Desactivar vs. Eliminar:**
     - **Desactivar (baja temporal):** oculta al médico para nuevas citas y guardias sin perder su perfil, horarios ni historial de citas pasadas; puede reactivarse en cualquier momento con el botón **Activar**.
     - **Eliminar (baja definitiva):** solicita confirmación y borra permanentemente el registro del médico y sus bloqueos de horario, conservando el historial de consultas pasadas.
4. **Catálogo de servicios y datos de la clínica:**
   - En **Servicios**, agrega o edita precios, aplica descuentos individuales o masivos y realiza ajustes porcentuales.
   - En **Perfil**, actualiza los teléfonos, dirección y datos de contacto de la clínica.

## 3. Stack tecnológico y arquitectura

### Tecnologías

- **Flutter / Dart** con Material 3 e interfaz en español (`es_MX`)
- **Supabase:** Auth, PostgreSQL y Storage
- **Plataformas incluidas en el repositorio:** Android, Web y Windows
- **Android:** Kotlin, Gradle (Kotlin DSL) y Java 17

### Dependencias (`pubspec.yaml`)

| Paquete | Versión | Uso |
|---|---|---|
| `supabase_flutter` | ^2.8.0 | Autenticación (correo y Google), base de datos y Storage |
| `geolocator` | ^13.0.2 | Ubicación del cliente para el servicio a domicilio |
| `flutter_local_notifications` | ^18.0.1 | Notificaciones locales en el dispositivo |
| `url_launcher` | ^6.3.0 | Llamadas, WhatsApp, correo, Google Maps y Waze |
| `image_picker` | ^1.1.0 | Fotos de perfil, mascotas y médicos |
| `permission_handler` | ^11.3.1 | Permisos de cámara, ubicación y notificaciones |
| `flutter_localizations` | SDK | Textos y calendario en español |
| `cupertino_icons` | ^1.0.2 | Iconografía |
| `flutter_test` | SDK | Pruebas (dependencia de desarrollo) |

### Arquitectura

Arquitectura **por capas**:

```text
Presentación (screens, widgets)
        │
Lógica de negocio (logic/AppState)
        │
Datos (data/Repository + data/RemoteStore) ──► Supabase
