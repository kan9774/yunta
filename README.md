# Yunta

App Flutter para iPhone que lee **tus pasos con CoreMotion (`CMPedometer`)**, muestra
hoy, los últimos 7 días, los km estimados y permite **crear una cuenta y sincronizar
los pasos por día con Supabase**.

- Cuentas con **email y contraseña** + nombre visible (sesión persistente).
- **Consentimiento explícito** antes del primer envío: si no aceptás, no se sube nada.
- Sincronización de los **últimos 7 días (hora local)** al abrir y al volver a la app.
- Sin conexión no rompe: avisa y reintenta al volver a la app o con **Reintentar**.
- **Grupos y ranking semanal**: crear grupo, unirse con código, compartir el código
  y salir del grupo; ranking de lunes a domingo (fecha local) con corona al primero
  (a todos si empatan; sin corona si hay 0 pasos). Se actualiza al abrir y al
  deslizar hacia abajo.
- Sin GPS, sin HealthKit y sin permisos de ubicación.

## Flujo de la app

1. **Cuenta**: iniciar sesión o crear cuenta con nombre visible, correo y contraseña.
2. **Consentimiento** (una sola vez por usuario en el dispositivo): explica que se suben
   los pasos por día de los últimos 7 días y para qué; «Ahora no» deja todo local.
3. **Inicio**: pasos de hoy, últimos 7 días, km estimados, estado de sincronización y
   botón **Actualizar** (también pull to refresh). El estado muestra si se sincronizó,
   si está sincronizando o si falló y se reintentará.
4. **Grupo**: si no tenés grupo, creá uno o unite con el código de invitación.
   Dentro del grupo se ve el código para compartir, el ranking semanal y el botón
   **Salir del grupo** (si sos el creador, salir elimina el grupo).
5. **Cerrar sesión** desde el ícono de salir en la cabecera.

La pantalla local sigue funcionando aunque rechaces el consentimiento: en ese caso
muestra «Sincronización desactivada» y un botón **Activar** para volver al consentimiento.

## Supabase

### SQL

Las migraciones están en
[`supabase/migrations/20261230000000_accounts_and_daily_steps.sql`](supabase/migrations/20261230000000_accounts_and_daily_steps.sql)
y [`supabase/migrations/20261230000001_groups_and_weekly_ranking.sql`](supabase/migrations/20261230000001_groups_and_weekly_ranking.sql).
Se pueden aplicar con la CLI (`supabase db push`) o pegando cada SQL en el **SQL Editor**
del dashboard.

Incluye:

- `public.profiles (id uuid PK = auth.users.id, name, created_at, updated_at)`.
- `public.daily_steps (user_id, day date, steps int, updated_at)`, PK `(user_id, day)`.
- **RLS activado** en ambas tablas: cada usuario autenticado solo lee/inserta/actualiza
  sus propias filas (sin política de delete).
- Trigger `daily_steps_preserve_max`: en cualquier `INSERT`/`UPDATE`/upsert guarda
  `greatest(pasos_actuales, pasos_nuevos)`, así **un upsert nunca baja los pasos** ya
  guardados para ese día.
- Trigger `handle_new_user`: crea el perfil al registrarse usando
  `raw_user_meta_data.name`.

La segunda migración agrega grupos y ranking **sin modificar la anterior**:

- `public.groups (id, name, invite_code único, owner_id, created_at)`.
- `public.group_members (group_id, user_id, joined_at)`, PK `(group_id, user_id)`.
- **RLS**: cada usuario solo ve los grupos a los que pertenece y su propia
  membresía; el dueño puede borrar su grupo y cada miembro puede borrar su
  membresía para salir.
- Funciones `security definer` con `search_path = public`:
  `create_group(name)`, `join_group(code)` y `weekly_ranking(group_id)`.
- `weekly_ranking` verifica que el usuario sea miembro, suma solo la semana de
  lunes a domingo (fecha local) e incluye miembros con 0 pasos; devuelve
  únicamente `name` y `total`.
- `daily_steps` sigue cerrada a otros usuarios: nadie puede leer filas ajenas
  directamente, solo a través del total agregado de `weekly_ranking`.

### Configuración en la app y en CI

La app lee la configuración por `--dart-define`:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://tu-proyecto.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=tu_anon_o_publishable_key
```

El workflow de GitHub Actions pasa los secrets `SUPABASE_URL` y `SUPABASE_ANON_KEY` como
`--dart-define` al compilar el IPA. **Nunca** uses ni guardes la `service_role` key en la
app, en el repo ni en CI (la app además rechaza una clave que contenga `service_role`).

Si faltan los secrets, el IPA igual compila pero la app muestra la pantalla «Supabase no
configurado» con las instrucciones.

En el dashboard de Supabase conviene revisar **Authentication → Providers → Email**:
si dejás activada la confirmación por correo, el registro pide confirmar el email antes
de iniciar sesión; si la desactivás, el registro inicia sesión directo.

## Por qué CoreMotion y no HealthKit

Con **cuenta Apple gratuita + AltStore** no se puede usar HealthKit:

- AltStore Classic firma con tu Apple ID y un perfil de *Personal Team*; sus perfiles no
  incluyen el entitlement `com.apple.developer.healthkit`. AltStore documenta que Classic
  tiene capacidades limitadas.
- El `.ipa` sin firmar no sirve para HealthKit: el entitlement tiene que estar firmado
  junto con un perfil que lo incluya. Si se inyecta igual, la instalación falla
  (`0xe8008015`) o HealthKit responde `Missing com.apple.developer.healthkit entitlement`.
- Aunque la tabla de Apple lista HealthKit para cuentas gratuitas, eso no cambia lo que
  AltStore/AltServer emiten hoy para un Personal Team gratuito.

`CMPedometer` no necesita entitlement: solo la clave `NSMotionUsageDescription` y el
permiso de iOS **Movimiento y fitness** (es el único permiso que pide la app; el sistema
no ofrece un permiso separado solo para pasos). Detalle y fuentes en
[`docs/decision-healthkit.md`](docs/decision-healthkit.md).

## Cómo se compila (GitHub Actions, macOS)

El workflow [`.github/workflows/ios-unsigned-ipa.yml`](.github/workflows/ios-unsigned-ipa.yml)
se ejecuta en `macos-latest` con Flutter 3.50.4:

1. `flutter pub get`, `flutter analyze`, `flutter test`.
2. `flutter build ios --release --no-codesign` con
   `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` desde secrets.
3. Empaqueta `Payload/Runner.app` como `Yunta-unsigned.ipa` y lo sube como artifact
   **Yunta-unsigned-ipa** (30 días).
4. Si el push es un tag `v*` (por ejemplo `v0.1.0`), adjunta el `.ipa` a un **Release** de GitHub.

Disparadores: push a `main`, tags `v*`, pull requests a `main` y ejecución manual
(*Actions → Run workflow*).

## Cómo probarlo en tu iPhone (Windows, sin Mac)

Necesitás el `.ipa` sin firmar de un run verde de Actions (artifact o Release) y firmarlo
con tu Apple ID desde Windows. **AltStore Classic** o **Sideloadly** sirven; el `.ipa` sin
firmar no se instala solo.

Con AltStore Classic:

1. En Windows instalá iTunes (Microsoft Store) y AltServer para Windows; conectá el iPhone
   por USB, desbloquealo y confiá en la PC.
2. Desde AltServer instalá AltStore en el iPhone e iniciá sesión con tu Apple ID.
3. En el iPhone: *Ajustes → General → VPN y gestión de dispositivos* → confiá tu perfil.
   En iOS 16 o posterior activá *Modo desarrollador* (*Ajustes → Privacidad y seguridad*).
4. Descargá `Yunta-unsigned.ipa` y pasalo al iPhone (AirDrop no en Windows: por ejemplo
   guardándolo en Archivos/iCloud Drive o descargándolo desde Safari en el iPhone).
5. AltStore → **My Apps** → **+** → elegí el `.ipa`. AltStore lo firma con tu cuenta.
6. Abrí Yunta y aceptá **Movimiento y fitness**. Si lo rechazás, activalo en
   *Ajustes → Privacidad y seguridad → Movimiento y fitness → Yunta* y tocá **Actualizar**.

Límites de la cuenta gratuita: la app vence a los **7 días** (AltStore la refresca desde
la PC) y hay un máximo de **3 apps** instaladas a la vez. Usá solo tu propia cuenta; no
uses certificados de terceros.

## Limitaciones

- `CMPedometer` cuenta lo que registra el **iPhone**; no incluye pasos de un Apple Watch ni
  de otras apps de salud.
- CoreMotion guarda unos 7 días de historial; la app consulta exactamente esos 7 días.
- Los km son una **estimación** con zancada fija de 0,75 m; no se mide distancia real.
- La sincronización ocurre al abrir la app, al volver a primer plano, al actualizar y con
  **Reintentar**; no hay sincronización en segundo plano ni notificaciones.
- El ranking semanal usa la fecha local del servidor de base de datos para
  definir la semana lunes-domingo y los días subidos en fecha local del iPhone.
- HealthKit queda para una versión futura con distribución firmada adecuada (por ejemplo,
  cuenta paga y build propia); no está implementado.

## Desarrollo

```bash
flutter pub get
flutter analyze
flutter test
flutter build ios --release --no-codesign \
  --dart-define=SUPABASE_URL=... \
  --dart-define=SUPABASE_ANON_KEY=...
```

- `lib/main.dart`: entrada, inicialización de Supabase y flujo sesión/consentimiento.
- `lib/auth_gateway.dart`: interfaz de auth e implementación Supabase.
- `lib/group_gateway.dart`: grupos, ranking semanal y error con motivo real.
- `lib/error_messages.dart`: mensajes de error reales de auth y Supabase.
- `lib/share_service.dart`: compartir código con la hoja nativa de iOS (o copiar).
- `lib/consent_store.dart`: consentimiento persistido por usuario.
- `lib/sync_service.dart`: lógica de sincronización y upsert (testeable con fakes).
- `lib/config.dart`: lectura/validación de `SUPABASE_URL` y `SUPABASE_ANON_KEY`.
- `lib/auth_page.dart`, `lib/consent_page.dart`, `lib/home_page.dart`: pantallas.
- `lib/pedometer_service.dart`: canal `com.yunta.yunta/pedometer` y CoreMotion.
- `ios/Runner/AppDelegate.swift`: implementación nativa con `CMPedometer`.
- `test/`: tests de sincronización, consentimiento, auth, grupos/ranking, errores
  reales, migración, formato, widgets y canal nativo simulado.
