# Decisión: CoreMotion en lugar de HealthKit

**Fecha de verificación:** 30 de diciembre de 2026.
**Escenario:** cuenta Apple gratuita, Windows + iPhone, instalación de un `.ipa` sin firmar
firmado por AltStore (AltStore Classic).

## Pregunta

¿Funciona HealthKit con una cuenta Apple gratuita al instalar un `.ipa` sin firmar con
AltStore?

## Respuesta corta

**No.** En ese escenario no se puede usar HealthKit, así que el prototipo usa CoreMotion
(`CMPedometer`), que no requiere entitlement.

## Por qué

1. **AltStore Classic firma con un perfil de Personal Team.** AltStore documenta que
   Classic tiene "Limited iOS app capabilities". Un `.ipa` sin firmar no tiene ninguna
   capacidad firmada: la firma la hace AltStore al instalar con tu Apple ID.
2. **Los perfiles gratuitos emitidos por AltServer/AltStore no traen HealthKit.** Un
   estudio empírico de agosto de 2026 con un perfil real de Personal Team (SideStore/
   Sideloadly) muestra que solo contiene `application-identifier`, `keychain-access-groups`,
   `get-task-allow` y `com.apple.developer.team-identifier`.
3. **Inyectar el entitlement no alcanza.** Al firmar un `.ipa` con
   `com.apple.developer.healthkit` usando un perfil gratuito que no lo incluye, iOS rechaza
   la instalación con `0xe8008015`; y si la app llega a ejecutarse sin el entitlement,
   `HKHealthStore.requestAuthorization` falla con
   `Missing com.apple.developer.healthkit entitlement`.
4. **La tabla de Apple no equivale a lo que AltStore puede firmar.** La página
   *Supported capabilities (iOS)* de Apple lista HealthKit también para cuentas
   "Apple Developer" sin costo, pero eso no significa que AltStore/AltServer emitan hoy
   perfiles gratuitos con esa capacidad ni que un `.ipa` sin firmar la obtenga.
   Para el objetivo (probar en tu iPhone con AltStore y cuenta gratuita) la conclusión
   práctica no cambia: HealthKit no es viable.

Como HealthKit tampoco es necesario para leer pasos del iPhone, se eligió `CMPedometer`:
solo pide `NSMotionUsageDescription` y el permiso del sistema **Movimiento y fitness**.

## Implicancias

- Este prototipo **no** usa HealthKit y no incluye `NSHealthShareUsageDescription` ni
  entitlements de HealthKit. El workflow de CI lo verifica en el `Info.plist` compilado.
- La exclusión de cargas manuales de Salud no aplica a esta versión porque no se lee Salud.
  Queda pendiente para una futura versión con HealthKit (requiere build firmada con un
  perfil que incluya el entitlement; en la práctica, cuenta paga de Apple Developer Program).
- `CMPedometer` cuenta los pasos del iPhone (coprocesador de movimiento), no los de un
  Apple Watch ni los de otras apps.

## Fuentes consultadas

- Apple Developer Account Help — *Supported capabilities (iOS)*:
  <https://developer.apple.com/help/account/reference/supported-capabilities-ios>
- AltStore Docs — *AltStore PAL v. AltStore Classic* (tabla comparativa: Classic, "Limited
  iOS app capabilities"):
  <https://faq.altstore.io/altstore-pal-v.-altstore-classic>
- AltStore Docs — instalación en Windows e instalación de `.ipa`:
  <https://faq.altstore.io/llms-full.txt>
- Apple Developer Documentation — `CMPedometer`:
  <https://developer.apple.com/documentation/coremotion/cmpedometer>
- Estudio empírico de agosto de 2026 sobre entitlement de HealthKit con provisión gratuita
  (perfiles, error `0xe8008015` y `Missing com.apple.developer.healthkit entitlement`):
  <https://github.com/DaniellowJar/healthkit-entitlement-study>
