# AGENTS.md

Guía para agentes de IA que trabajen en este repo. Léela entera antes de tocar nada.

## Qué es esto

App **nativa de iOS** (Swift + SwiftUI) que replica el aspecto y el comportamiento de las apps web de ia-hub (I&A Hub, Finance, Gym), para instalarla en un iPhone por **sideloading**. No se publicará en la App Store.

Se empieza por **I&A Hub**, que es la más simple: un launcher estilo terminal sin datos ni login.

El repo original de las apps web está en `/home/ander/dev-side-projects/finance-app` y es **solo lectura**.

## Reglas de oro

- **Paridad web/iOS:** todo cambio funcional (reglas, validaciones, textos, flujos) y de identidad (paleta, tipografía, norma de formularios) va a la webapp y a esta app a la vez y debe comportarse igual. El usuario usa la web como app en el móvil. **El material y la navegación son nativos** (Liquid Glass, `TabView`, hojas del sistema) y no se replican en la web, que no se toca por ellos; ver `docs/WEB-VS-NATIVE.md`. Antes de dar por buena una pantalla, contrástala con el código web equivalente en `/home/ander/dev-side-projects/finance-app` (por ejemplo `apps/finance/web/src/lib/picker-sections.tsx` y `components/transactions/new-transaction-modal.tsx`).
- **Versiones iguales:** la versión que muestra el Hub junto a cada subapp (`HubCatalog.financeVersion` y `HubCatalog.gymVersion` en `Sources/HubCore/HubApp.swift`) es la de su web (`version` del `package.json` de `apps/finance/web` y `apps/gym`). Al subir la versión de una web, se sube la del catálogo en el mismo cambio.
- **`finance-app` (web, API, BD):** por defecto es solo lectura. Se modifica únicamente la web, y solo cuando el cambio tiene su equivalente aquí o el usuario lo pide. Va en una rama `feat/...` y **no se commitea ni se hace push sin que el usuario lo pida**; el release a producción lo decide él. **La API y la BD no se tocan** sin permiso explícito; si hay que cambiarlas (por ejemplo, exponer una API para Gym), apúntalo en `docs/PLAN.md` y avisa.
- **El repo es público** (desde dic 2026, para que las GitHub Actions de macOS no consuman cuota). No añadas nunca datos personales (emails reales, nombres, teléfonos, rutas con el usuario), capturas con datos, ni ejemplos con cuentas reales: usa `example.com` y nombres inventados.
- **Nunca commitees secretos**: Apple ID, contraseñas, tokens, certificados, perfiles de aprovisionamiento, `Xcode.xip`, `.p12`, `.mobileprovision`. Están en `.gitignore`; si añades otro tipo de fichero sensible, ignóralo.
- **Comentarios en el código: no añadir** salvo que se pidan (misma norma que en el repo web).
- Commits pequeños y en español, terminados con la línea de atribución que indique el sistema. En este repo (remoto `git@github.com:anderdev03/ia-hub-ios.git`, rama `main`) se hace push cuando el usuario lo autoriza para iterar.
- El código SwiftUI solo compila en el workflow `build-ipa` (runner macOS, lo lanza el usuario con Run workflow). En Linux se prueban `HubCore`, `FinanceKit` y `GymKit` con `swift test`. Antes de subir, revisa a mano que cada fichero importe los módulos que usa y que lo que se usa entre módulos sea `public`.
- Reporta con honestidad: si algo no se ha podido compilar o probar, dilo.

## Entorno

- Linux (Debian), **sin Mac**. Swift **no estaba instalado** al empezar; instalarlo es el paso 0 (`docs/SETUP-LINUX.md`).
- La herramienta clave es **xtool** (https://xtool.sh): compila apps iOS con SwiftPM desde Linux y las instala por USB en el iPhone. Necesita el SDK de iOS extraído del `Xcode.xip` de Apple, que **solo puede descargar el usuario** con su Apple ID.
- Plan B si xtool falla: compilar en un runner macOS de GitHub Actions y sideloadear el `.ipa` con una herramienta de Linux (Sideloader/AltServer-Linux). Documentado en `docs/SETUP-LINUX.md`.
- iPhone objetivo: iOS 16 o superior (hay un iPhone 13 mini en uso, pantalla pequeña). Mantén `platforms: [.iOS(.v16)]`.

## Estructura

```
Package.swift            SwiftPM. xtool exige UN solo producto library (la app).
xtool.yml                bundleID y ajustes de xtool.
Sources/HubDesign/       Tokens generados desde finance-app (scripts/sync-tokens.sh) y componentes SwiftUI compartidos (Base/, Components/).
Sources/HubCore/         Lógica pura, sin SwiftUI. Compila y se testea en Linux (`swift test`).
Sources/IAHub/           UI SwiftUI. Todo envuelto en #if canImport(SwiftUI) para no romper el build en Linux.
Tests/HubCoreTests/      Tests de la lógica.
docs/                    PLAN.md (fases), SETUP-LINUX.md (toolchain y sideload), DESIGN.md (tokens del diseño).
scripts/                 setup-toolchain.sh
```

Regla de diseño: **toda la lógica que se pueda va en `HubCore`** (sin importar SwiftUI/UIKit) para poder testearla en Linux sin SDK de iOS. La UI es fina.

## Comandos

```bash
export PATH="$HOME/.local/share/swiftly/bin:$PATH"   # si Swift se instaló con swiftly
swift build --target HubCore          # compila la lógica
swift test --filter HubCoreTests      # tests en Linux
xtool dev                             # (con SDK iOS y iPhone conectado) compila, instala y ejecuta
```

## Cómo trabajar

1. Lee `docs/PLAN.md`, `docs/DESIGN.md` y `docs/SETUP-LINUX.md`.
2. Avanza por fases en orden. Cada fase debe quedar **compilando** (o documentando por qué no puede) antes de pasar a la siguiente.
3. Después de cada cambio de lógica: `swift test --filter HubCoreTests`.
4. Mantén `docs/PLAN.md` actualizado: marca lo hecho, anota bloqueos y decisiones.
5. Cuando necesites algo del usuario (Apple ID, Xcode.xip, conectar el iPhone, decidir algo), **déjalo escrito en la sección "Pendiente del usuario" de `docs/PLAN.md`** en vez de bloquearte; sigue con lo que no dependa de eso.

## Datos de las apps web (referencia, solo lectura)

- Hub web: `finance-app/apps/hub/src/app/{page.tsx,terminal.tsx,globals.css}`. Es todo lo que hay.
- URLs de producción: Finance `https://ia-hub-finance.vercel.app`, Gym `https://ia-hub-gym.vercel.app`.
- Finance tiene API propia en FastAPI (`finance-app/apps/finance/api`), auth con NextAuth en el front.
- **Gym no tiene API REST**: usa server actions de Next.js con Drizzle y sesión NextAuth. Un cliente nativo de Gym necesitaría que se cree una API en el repo web. Eso queda fuera de este repo; ver `docs/PLAN.md`.
