# Plan

## Estado actual

- [x] Repo local creado (`git init`), sin remoto. No es un fork; empieza limpio.
- [x] Esqueleto SwiftPM con `HubCore` (lógica), `IAHub` (UI SwiftUI) y tests.
- [x] UI del Hub escrita (prompt tecleado, cursor, menú, web embebida).
- [ ] **Nada compilado todavía**: no había Swift en la máquina.

## Fase 0 — Toolchain (bloqueante)

- [ ] Instalar Swift (`scripts/setup-toolchain.sh`) y verificar `swift --version`.
- [ ] `swift build --target HubCore` y `swift test --filter HubCoreTests` en verde.
- [ ] Instalar xtool.
- [ ] (usuario) `Xcode.xip` + Apple ID -> `xtool setup`.
- [ ] (usuario) iPhone conectado y en modo desarrollador.

## Fase 1 — I&A Hub nativo (primera entrega)

- [ ] Compilar `IAHub` con xtool y corregir lo que falle (el código de UI es sin probar).
- [ ] Validar plantilla `Package.swift` / `xtool.yml` frente a `xtool new`.
- [ ] Instalar en el iPhone y revisar: colores, tamaños, animación del prompt, cursor, toque en el menú.
- [ ] Icono de la app (reutilizar `apps/hub/src/app/icon.png` / `apple-icon.png`) y launch screen `#202021`.
- [ ] Decidir nombre visible de la app y `bundleID` definitivo (hoy `dev.iahub.hub`, provisional).
- [ ] Criterio de "hecho": se instala por sideloading, abre el launcher y Finance/Gym cargan dentro de la app y mantienen sesión.

## Fase 2 — Finance y Gym como pantallas web embebidas (rápido)

La fase 1 ya abre las webs en un `WKWebView` con almacén de datos persistente. Pulir:

- [ ] Persistencia de cookies/sesión de NextAuth entre arranques.
- [ ] Safe areas, barra de estado, gestos (atrás/adelante), teclado.
- [ ] Botón de volver al hub más discreto o gesto de borde.

## Fase 3 — Pantallas nativas (largo, decidir con el usuario)

- **Finance**: tiene API FastAPI (`finance-app/apps/finance/api`). Viable: cliente nativo con login y pantallas por orden de uso. Primero levantar el contrato (endpoints, auth) leyendo el código del API.
- **Gym**: **no tiene API REST** (server actions de Next.js). Un cliente nativo exige crear una API en el repo web. **Fuera de este repo: proponerlo al usuario**, no hacerlo.
- Por ahora sigue la vía web embebida (fase 2).

## Pendiente del usuario

- [ ] Descargar `Xcode.xip` (Apple ID) y ejecutar/ayudar con `xtool setup`.
- [ ] Decidir cuenta gratuita (7 días) o de pago.
- [ ] Conectar el iPhone y activar el modo desarrollador.
- [ ] Crear el repo remoto en GitHub (privado) si se quiere subir.
- [ ] Decidir nombre y bundle ID definitivos.
