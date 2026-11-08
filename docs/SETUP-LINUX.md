# Desarrollar y sideloadear iOS desde Linux

> Verifica siempre contra la documentación oficial (https://xtool.sh y https://swift.org/install/linux) antes de ejecutar: las herramientas cambian. Lo de abajo es el camino previsto, no un procedimiento probado en esta máquina.

## 0. Qué hace falta

| Requisito | Quién | Notas |
|---|---|---|
| Swift toolchain en Linux | agente | `scripts/setup-toolchain.sh` (swiftly) |
| xtool | agente | binario/AppImage de https://github.com/xtool-org/xtool/releases |
| `Xcode.xip` | **usuario** | solo hace falta para la vía xtool, no para la de CI. Descargar iniciando sesión en developer.apple.com (sección Downloads / More Downloads; la URL cambia, la `download/all` daba 404). ~3 GB. |
| Apple ID | **usuario** | gratuito vale; los certificados caducan a los **7 días** (hay que reinstalar). Con cuenta de pago (99 USD/año) duran 1 año. |
| iPhone por USB | **usuario** | con "Modo desarrollador" activado (Ajustes > Privacidad y seguridad). |
| `usbmuxd` / `libimobiledevice` | agente (puede necesitar sudo) | para hablar con el iPhone |

## 1. Toolchain de Swift

```bash
bash scripts/setup-toolchain.sh
```

Después abre un shell nuevo o `source ~/.local/share/swiftly/env.sh`. Comprueba con `swift --version`.

## 2. Tests de la lógica (no necesita SDK de iOS)

```bash
swift build --target HubCore
swift test --filter HubCoreTests
```

## 3. xtool

1. Instalar xtool (ver su página de releases / docs).
2. `xtool setup`: pide iniciar sesión con Apple ID y la ruta del `Xcode.xip`; extrae el SDK de iOS. Lo hace el usuario.
3. Conectar el iPhone, confirmar "Confiar en este ordenador".
4. `xtool dev` en la raíz del repo: compila, firma con el Apple ID, instala y lanza.
5. En el iPhone: Ajustes > General > VPN y gestión de dispositivos > confiar en el desarrollador.

Si la plantilla de `xtool new` difiere de `Package.swift` / `xtool.yml` de este repo, **manda lo que genere xtool**: ajusta los ficheros para que coincidan.

## 4. Plan B: compilar en CI y sideloadear el .ipa

Si xtool no funciona, usar un runner `macos-*` de GitHub Actions para producir un `.ipa` sin firmar y sideloadearlo con Sideloader (Linux) o AltServer-Linux. Requiere repo en GitHub (lo crea el usuario) y un `.xcodeproj` o un esquema generado; hoy no existe ninguno.

## Problemas conocidos de antemano

- Cuenta gratuita: máximo 3 apps activas por Apple ID y 10 App IDs por semana; los certificados caducan a los 7 días.
- Sin Mac no hay Simulador de iOS: se prueba en el dispositivo real.
- SwiftUI/UIKit/WebKit no existen en Linux: por eso toda la UI está bajo `#if canImport(SwiftUI)` y la lógica vive en `HubCore`.
