# Yunta

Prototipo Flutter para leer **tus pasos en iPhone**. Muestra los pasos de hoy, los
de los últimos 7 días (con el total), los km estimados y un botón **Actualizar**.

- Sin servidor, sin cuentas, sin GPS y sin permisos de ubicación.
- Los datos se leen en el teléfono con **CoreMotion (`CMPedometer`)** y no salen de ahí.
- No usa HealthKit (ver [por qué](#por-qué-coremotion-y-no-healthkit)).
- No tiene dependencias de terceros en Dart: solo Flutter y `material_ui`.

## Pantalla

- **Hoy**: pasos y km estimados (`pasos × 0,75 m`), con hora de última actualización.
- **Últimos 7 días**: una fila por día (pasos, km estimados y barra proporcional) y el total.
- **Actualizar**: vuelve a consultar CoreMotion; también se puede tirar hacia abajo (pull to refresh).
- Estados de carga, permiso denegado (con instrucciones) y error, con botón **Reintentar**.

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
2. `flutter build ios --release --no-codesign`.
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

## Limitaciones del prototipo

- `CMPedometer` cuenta lo que registra el **iPhone**; no incluye pasos de un Apple Watch ni
  de otras apps de salud.
- CoreMotion guarda unos 7 días de historial; la app consulta exactamente esos 7 días.
- Los km son una **estimación** con zancada fija de 0,75 m; no se mide distancia real.
- No hay actualización en segundo plano ni notificaciones.
- HealthKit y la exclusión de cargas manuales quedan para una versión futura con
  distribución firmada adecuada (por ejemplo, cuenta paga y build propia); no están
  implementados.

## Desarrollo

```bash
flutter pub get
flutter analyze
flutter test
flutter build ios --release --no-codesign   # solo macOS con Xcode
```

- `lib/main.dart`: entrada y tema.
- `lib/home_page.dart`: pantalla.
- `lib/pedometer_service.dart`: canal `com.yunta.yunta/pedometer`, modelo y errores.
- `lib/formatting.dart`: formato es-AR y etiquetas de días.
- `ios/Runner/AppDelegate.swift`: implementación nativa con `CMPedometer`.
- `test/`: 10 tests (widgets, parseo, errores y formato) con canal nativo simulado.
