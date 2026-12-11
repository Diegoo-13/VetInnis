# VetInnis — Sistema Integral de Gestión Veterinaria

Aplicación multirrol hecha con **Flutter** y **Supabase** para la **Clínica Veterinaria Innis** (Dolores Hidalgo, Guanajuato).

## 1. Descripción general

VetInnis digitaliza la operación diaria de la clínica y conecta en un mismo sistema a clientes, recepción, choferes y administración:

* **Citas:** agenda de varias mascotas y servicios en una sola cita, con folio, asignación de médico y consultorio y control de empalmes.
* **Mascotas:** registro de datos generales, foto e historial de citas.
* **Horarios y guardias médicas:** turnos semanales, hora de comida y guardia nocturna.
* **Cirugías:** bloqueo del horario del médico y cancelación de las citas afectadas.
* **Servicio a domicilio:** asignación de chofer y seguimiento por estados del viaje.

> **Alcance:** la app no maneja expedientes clínicos (diagnósticos, recetas ni tratamientos). El seguimiento a domicilio se basa en estados que marca el chofer; no hay rastreo GPS en vivo. El pago se realiza exclusivamente en la sucursal.

### Despliegue en producción

| Plataforma | Enlace |
| --- | --- |
| Web / PWA (iOS y navegadores) | [https://diegoo-13.github.io/VetInnis_Web/](https://diegoo-13.github.io/VetInnis_Web/) |
| Android (APK oficial) | [https://clinicaveterinariainnis.itch.io/vetinnis](https://clinicaveterinariainnis.itch.io/vetinnis) |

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

* **Clientes (dueños de mascota):** crean su propia cuenta en la pestaña **Registrarme** (con correo y contraseña de mínimo 8 caracteres con letra y número, o mediante **Continuar con Google**). Si olvidan su contraseña, pueden recuperarla con el código de 8 dígitos enviado a su correo.
* **Personal de la clínica (Recepción, Chofer y Administrador):** no se registran por fuera; el Administrador crea sus cuentas y entrega una contraseña provisional que el sistema obliga a cambiar en el primer inicio de sesión.

### 2.2 Guía para el Cliente (dueño de mascota)

1. **Registrar una mascota:**
* Entra a la pestaña **Mascotas** y toca **+ Agregar mascota**.
* Captura nombre, especie, raza, color, fecha de nacimiento y opcionalmente sube una fotografía.


2. **Agendar una cita en clínica o a domicilio:**
* En **Inicio** o **Citas**, presiona **Agendar cita**.
* Selecciona una o varias mascotas y elige los servicios requeridos.
* Si deseas atención con un veterinario en particular, selecciona tu **médico de preferencia** (solo aparecen médicos activos disponibles).
* Elige fecha y horario disponible.
* *(Opcional)* Activa **Servicio a domicilio**, captura tu ubicación mediante GPS o pegando el enlace de Google Maps, indica el tamaño de transportadora, si requiere viaje de regreso y si viajará un acompañante.
* Confirma la reserva; el sistema generará un folio único por mascota/servicio.


3. **Consultar y gestionar citas:**
* En **Citas** puedes consultar tus citas próximas, ver el estado del traslado a domicilio, revisar tu historial y **Cancelar / Reprogramar** (disponible siempre que la mascota no esté ya en sala de espera ni el chofer en camino).
* Si Recepción envía una propuesta de cambio de horario, recíbela en **Avisos** para aceptarla o rechazarla.


4. **Perfil y contacto:**
* En **Perfil** puedes actualizar tus datos personales o contactar directamente a la clínica.



### 2.3 Guía para Recepción

1. **Control de agenda diaria:**
* En la pestaña **Agenda**, filtra las citas del día por modalidad (**Todas**, **En Clínica**, **A Domicilio**, **En sala**) o por consultorio (1 al 4), o busca directamente por folio, cliente, teléfono, correo o mascota.


2. **Registrar cita presencial o telefónica:**
* Presiona **Nueva cita**, busca o da de alta al paciente y su mascota, elige los servicios y asigna médico y consultorio de forma manual o automática.


3. **Flujo de atención en sucursal:**
* Cambia el estado de cada cita conforme avanza la visita: **Confirmar** → **Check-in (En sala)** → **Concluir**.
* Si se requiere mover una cita, usa **Reprogramar** o **Proponer nuevo horario** al cliente.


4. **Médicos, cirugías, avisos y domicilio:**
* En **Médicos**, consulta turnos, horarios de comida y guardia nocturna, o registra **Cirugías** y apartados de horario para bloquear al doctor y cancelar citas afectadas.
* En **Avisos**, envía recordatorios dentro de la app, por WhatsApp o llamada.
* En **Domicilio**, asigna o reasigna un chofer a las recolecciones pendientes y corrige la ubicación del domicilio si es necesario.



### 2.4 Guía para Chofer (servicio a domicilio)

1. **Consultar rutas asignadas:**
* En la pantalla **Rutas**, revisa los viajes asignados y completados, filtrando por día.


2. **Iniciar navegación:**
* Abre el detalle del viaje para consultar las mascotas, tamaño de transportadora, dirección, distancia y tiempo estimados, y toca **Abrir en Google Maps** para trazar la ruta desde la clínica.


3. **Actualizar estados del traslado:**
* Avanza paso a paso el estado del servicio para notificar al cliente y a Recepción:
`Asignado` → `En camino` → `Llegué al domicilio` → `Regresando a clínica` → `Concluido`.
* Por seguridad operativa, el sistema bloquea iniciar un viaje mientras otro siga en curso. Si surge algún imprevisto, usa el botón de llamada directa a **Recepción** (por privacidad, el chofer no visualiza el teléfono ni el correo del cliente).



### 2.5 Guía para Administrador

1. **Supervisión diaria (Panel):**
* Consulta el resumen del día con citas por estado, pacientes nuevos, servicios a domicilio e ingreso esperado frente a cobrado.


2. **Gestión de empleados (Recepción, Chofer, Administrador):**
* En **Personal**, toca **Crear empleado**, ingresa sus datos, asigna su rol y comparte la contraseña provisional generada.
* Puedes activar, desactivar o eliminar cuentas de personal (con protección de la cuenta propia) y editar el vehículo y placas de los choferes.


3. **Gestión de médicos veterinarios:**
* **Alta y edición:** presiona **+ Agregar** en la sección **Médicos** para capturar nombre, especialidad, cédula profesional y foto, o usa el ícono de lápiz para editar sus datos.
* **Turnos y cirugías:** configura su **Horario semanal** (días laborales, hora de comida y guardias nocturnas) o usa **Marcar en cirugía** cuando entre a quirófano.
* **Desactivar vs. Eliminar:**
* **Desactivar (baja temporal):** oculta al médico para nuevas citas y guardias sin perder su perfil, horarios ni historial de citas pasadas; puede reactivarse en cualquier momento con el botón **Activar**.
* **Eliminar (baja definitiva):** solicita confirmación y borra permanentemente el registro del médico y sus bloqueos de horario, conservando el historial de consultas pasadas.




4. **Catálogo de servicios y datos de la clínica:**
* En **Servicios**, agrega o edita precios, aplica descuentos individuales o masivos y realiza ajustes porcentuales.
* En **Perfil**, actualiza los teléfonos, dirección y datos de contacto de la clínica.



## 3. Stack tecnológico y arquitectura

### Tecnologías

* **Flutter / Dart** con Material 3 e interfaz en español (`es_MX`)
* **Supabase:** Auth, PostgreSQL y Storage
* **Plataformas incluidas en el repositorio:** Android, Web y Windows
* **Android:** Kotlin, Gradle (Kotlin DSL) y Java 17

### Dependencias (`pubspec.yaml`)

| Paquete | Versión | Uso |
| --- | --- | --- |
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

```

* **Gestión de estado:** `ChangeNotifier` (`AppState`) expuesto con `InheritedNotifier` (`AppScope`), sin paquetes externos.
* **Caché en memoria:** `Repository` guarda los datos de la sesión; la fuente de verdad es Supabase.
* **Sincronización:** `RemoteStore` detecta cambios y los guarda en el servidor. Los datos se recargan cada 45 segundos y al volver a la app.
* **Servicios intercambiables:** ubicación y notificaciones se definen con interfaces, con implementación real y sustituta según la plataforma.

## 4. Roles del sistema y funcionalidades

La app tiene **4 roles** y dirige a cada usuario a su panel según el campo `rol` de la tabla `perfiles`. Los médicos **no inician sesión**: son registros que administran la clínica y Recepción.

### Cliente (dueño de mascota)

* Registro con correo y contraseña, acceso con Google y recuperación de contraseña por código.
* Registro de mascotas (especie, raza, color, fecha de nacimiento y foto).
* Agenda de citas para una o varias mascotas, con varios servicios, y médico de preferencia opcional.
* Consulta de médicos y su disponibilidad.
* Cancelación y reprogramación (bloqueadas si el chofer ya va en camino o la mascota está en sala de espera).
* Respuesta a propuestas de nuevo horario enviadas por Recepción.
* Recolección a domicilio: ubicación por GPS o enlace de Google Maps, tamaño de transportadora, regreso a domicilio, acompañante y notas.
* Seguimiento del estado del chofer, historial de citas y avisos dentro de la app.
* Contacto con la clínica y edición de perfil.

### Recepción

* Agenda diaria con filtros (Todas, En Clínica, A Domicilio, En sala) y por consultorio.
* Búsqueda por folio, cliente, teléfono, correo o mascota.
* Alta de pacientes y citas presenciales o digitales.
* Asignación manual o automática de médico y consultorio (4 consultorios).
* Confirmación, check-in, conclusión, cancelación, reprogramación y propuesta de horarios.
* Registro de cirugías y apartado de horarios.
* Consulta de médicos, horarios y guardia nocturna.
* Recordatorios dentro de la app, por WhatsApp o llamada.
* Asignación y cambio de chofer, y corrección de la ubicación del domicilio.

### Chofer (servicio a domicilio)

* Rutas asignadas y completadas, con filtro por día.
* Detalle del viaje: mascotas, dirección, transportadora, distancia y tiempo estimados.
* Navegación en Google Maps desde la clínica.
* Avance del servicio: `Asignado → En camino → Llegué al domicilio → Regresando a clínica → Concluido`.
* Bloqueo para iniciar un viaje mientras otro siga en curso.
* Llamada a Recepción. Por privacidad, el chofer no ve el teléfono ni el correo del cliente.

### Administrador

* Panel diario: citas por estado, pacientes nuevos, ingreso esperado y cobrado, y servicios a domicilio.
* Alta de cuentas de Recepción, Chofer y Administrador con contraseña provisional (cambio obligatorio al primer acceso).
* Activación, desactivación y eliminación de cuentas, con protección de la cuenta propia.
* Administración de médicos: datos, foto, horario semanal, guardias, estado de cirugía, activación/desactivación y eliminación.
* Edición de vehículo y placas de choferes.
* Catálogo de servicios, precios, descuentos individuales o masivos y ajuste porcentual.
* Edición de los datos de contacto de la clínica.

## 5. Estructura del proyecto

```text
lib/
├── main.dart               # Punto de entrada, arranque y enrutamiento por rol
├── theme.dart              # Paleta de colores y tema
├── data/                   # Acceso a datos
│   ├── remote_store.dart       # Auth, consultas, RPC, Storage y sincronización
│   ├── repository.dart         # Caché en memoria de la sesión
│   └── supabase_config.dart    # URL, llave pública, redirect y buckets
├── logic/                  # Lógica de negocio
│   ├── app_state.dart          # Estado global y reglas del sistema
│   └── app_scope.dart          # Acceso al estado desde los widgets
├── models/
│   └── models.dart             # Entidades, enums y cálculos de dominio
├── screens/                # Pantallas
│   ├── admin/                  # Panel, personal, servicios y perfil
│   ├── chofer/                 # Rutas
│   ├── cliente/                # Inicio, citas, mascotas y reservas
│   ├── recepcion/              # Agenda, médicos, avisos y domicilio
│   └── *.dart                  # Acceso, contraseñas, perfil, carga y navegación
├── services/               # Ubicación, notificaciones, permiso de cámara y auth
├── utils/                  # Formatos, validaciones, enlaces, coordenadas y UUID
└── widgets/                # Componentes reutilizables

```

Otras carpetas: `android/`, `web/`, `windows/`, `assets/doctors/` (fotos predeterminadas) y `test/`.

## 6. Base de datos y backend (Supabase)

> **Nota:** este repositorio no incluye el script SQL (`vetcare_ddl.sql`). Lo siguiente se obtuvo de las llamadas y comentarios del código Flutter.

### Tablas

| Grupo | Tablas |
| --- | --- |
| Usuarios | `perfiles`, `clientes`, `choferes` |
| Clínica | `clinica`, `consultorios`, `servicios` |
| Médicos | `medicos`, `medico_horarios`, `medico_guardias`, `cirugias`, `horarios_apartados` |
| Mascotas y citas | `mascotas`, `citas`, `cita_detalle` |
| Domicilio | `solicitudes_domicilio`, `solicitud_mascotas` |
| Avisos | `notificaciones` |

**Vistas:** `v_rutas_chofer`, `v_cita_detalle_cliente`.

### Funciones RPC

| Función | Propósito |
| --- | --- |
| `reservar_folios` | Reserva folios consecutivos para las citas |
| `ocupacion_clinica` | Horarios ocupados, sin datos personales |
| `admin_crear_empleado` | Crea cuentas de empleados |
| `admin_eliminar_empleado` | Elimina cuentas de empleados |
| `chofer_avanzar_estado` | Valida y avanza el estado de una ruta |

El código indica además un trigger `handle_new_user`, que asigna el rol `cliente` a toda cuenta nueva.

### Seguridad y RLS

El diseño de la app depende de políticas **Row Level Security** en Supabase. El cliente Flutter refleja estos permisos:

* **Cliente:** gestiona sus mascotas, citas y solicitudes; no elimina registros ni asigna roles.
* **Chofer:** no escribe directamente en las tablas; avanza sus rutas mediante RPC.
* **Recepción:** opera agenda, pacientes, cirugías y domicilio.
* **Administrador:** gestiona además catálogo, médicos y datos de la clínica.

Las políticas se definen en el servidor y deben verificarse en el proyecto de Supabase. La app usa únicamente la llave pública `anon`; la llave `service_role` **nunca** debe incluirse en el cliente.

### Storage

| Bucket | Contenido |
| --- | --- |
| `perfiles` | Fotos de usuarios |
| `mascotas` | Fotos de mascotas |
| `medicos` | Fotos de médicos |

### Autenticación

* **Correo y contraseña** (mínimo 8 caracteres, con letra y número)
* **Google OAuth** mediante Supabase
* **Recuperación de contraseña** con código de 8 dígitos enviado por correo

## 7. Requisitos previos e instalación local

### Requisitos

| Herramienta | Versión |
| --- | --- |
| Flutter | 3.47.0 o superior (según `pubspec.lock`) |
| Dart | 3.13.0 o superior (incluido con Flutter) |
| JDK | 17 |
| Android SDK | Requerido para compilar en Android |
| Google Chrome | Requerido para ejecutar en Web |
| Cuenta de Supabase | Solo si se usa un proyecto propio |

Gradle 9.3.1, Android Gradle Plugin 9.1.0 y Kotlin 2.4.0 ya están declarados en el proyecto.

### Instalación

1. **Clonar el repositorio** (reemplaza la URL por la del repositorio):
```bash
git clone <URL_DEL_REPOSITORIO> VetInnis
cd VetInnis

```


2. **Instalar dependencias:**
```bash
flutter pub get

```


3. **Configurar Supabase.** `lib/data/supabase_config.dart` incluye valores predeterminados del proyecto. Para usar otro:
```bash
flutter run --dart-define=SUPABASE_URL=https://TU-PROYECTO.supabase.co --dart-define=SUPABASE_ANON_KEY=TU_LLAVE_ANON

```


Un proyecto propio necesita las tablas, vistas, funciones, políticas RLS y buckets descritos arriba.
4. **Configurar Google OAuth** (solo para un proyecto propio):

* Crea las credenciales OAuth en Google Cloud Console, con la URL de callback que muestra Supabase.
* En Supabase, activa *Authentication → Providers → Google* y registra el Client ID y Client Secret.
* En *Authentication → URL Configuration → Redirect URLs* agrega:
* `io.vetinnis://login-callback` (Android)
* La URL de tu versión web


* Si cambias la URL web, actualízala en `signInWithGoogle()` (`lib/data/remote_store.dart`) y en `web/manifest.json`.

5. **Google Maps:** no requiere API key. La app abre Google Maps y Waze mediante enlaces.
6. **Recuperación de contraseña** (proyecto propio): la plantilla de correo de Supabase debe enviar el código (`{{ .Token }}`) de 8 dígitos.

### Ejecución

```bash
# Android (con dispositivo o emulador conectado)
flutter devices
flutter run -d <ID_DEL_DISPOSITIVO>

# Web
flutter run -d chrome

```

También se incluyen `EJECUTAR.bat` (Windows) y `ejecutar.sh` (Linux/macOS) para ejecutar en Chrome.

## 8. Compilación para producción

### Android

```bash
flutter build apk --release

```

Salida: `build/app/outputs/flutter-apk/app-release.apk`

> La configuración actual firma el APK con las llaves de depuración y usa el identificador `com.example.vetcare_innis`. Para publicar en una tienda como Google Play se requiere una firma propia y un identificador único.

### Web

```bash
flutter build web --release --base-href /VetInnis_Web/

```

Salida: `build/web/`. El parámetro `--base-href` debe coincidir con la ruta de publicación en GitHub Pages.

## 9. Créditos y contexto académico

Proyecto desarrollado para la **Clínica Veterinaria Innis** (Dolores Hidalgo, Guanajuato) por **Juan Diego Aguilar Bautista** ([@diegoo-13](https://github.com/diegoo-13)) y equipo, en la carrera de **Ingeniería en Desarrollo de Software** de la **Universidad Tecnológica del Norte de Guanajuato (UTNG)**.
