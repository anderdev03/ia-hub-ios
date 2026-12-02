# Diseño del Hub (tokens a respetar)

## Fuente única: HubDesign

Los tokens salen de `finance-app/design/tokens.json` (`pnpm tokens`) y viven en el módulo `Sources/HubDesign` (`Tokens.swift` y `TokensSupport.swift`, generados: no se editan a mano). Para traerlos tras un cambio: `scripts/sync-tokens.sh` (lee `../finance-app-main/design/build/ios` o `TOKENS_SRC`). `Palette`, `Theme`, los colores de gráfica y `GymStyle` apuntan a `Tokens.*`.

Tipografía y radios: toda la UI usa `hubFont(\.<token>, weight:, design:, digits:, italic:)` (`Sources/HubDesign/Base/HubFont.swift`) y `Tokens.Radius.*`. `hubFont` lee del entorno la escala (`hubFontScale`) y si la vista es ancha (`hubWide`, a partir de `Tokens.Breakpoint.lg`); en vista ancha usa `FontSize.web` (title2 24, title 30, display 36). Los lienzos (`Canvas`: Sankey, mapa muscular, mapa de actividad) usan el tamaño del token sin escala, porque su geometría es fija.

Componentes: los de Finance y Gym viven en `HubDesign` con nombres neutros, como `@ia/ui` en la web. `Base/` tiene `Palette`, `Haptics`, `hubFont`, `HubLayout` y `hubWide`, el cristal (`glassCard`, `glassCapsule`, `glassCircle`), las animaciones (`SkeletonCard`, `staggerIn`, `revealOnAppear`) y `HubBackground`. `Components/` tiene `FormKit` (`DotTab`, `SoftSegmented`, `AmountField`, `FieldRow`, `PickerButton`, `RoundButton`, `SquareCheck`, `ChipChoice`, `FormSheet`, `UnderlineField`, `GridPickerSheet`, `DateSheet`), `Sheets` (`SheetContainer`, `CaptionLabel`, `MonthBar`, `SoftChip`, `ProgressBar`, `ErrorLine`), `Lists` (`FlowLayout`, `FlatList`, `EmptyNote`, `DotTabRow`), `BrandMark` (con el nombre de la app), `HubLoader`, `FontSizePicker` y `Navigation` (`HubSidebar`, `HubTabView`, `HubPageStack`). Finance y Gym solo pasan items (`HubNavItem`) y acciones (`HubFooterAction`). Lo propio de cada app (categorías, cuentas, rangos de Gym) se queda en `Sources/IAHub/Finance` y `Sources/IAHub/Gym`. Todo lo de `HubDesign` es `public`, va dentro de `#if canImport(SwiftUI) && canImport(UIKit)` y no depende de `FinanceKit` ni de `GymKit`.

Tamaño de letra: selector numérico de 12 a 18 en los Ajustes de Finance y Gym (`FontSizePicker`), 15 es el normal y va en negrita. Se guarda en `@AppStorage("font-size")` (compartido por las dos apps) y el factor es `FontScale.steps` (n/15). `FinanceRoot` y `GymRoot` lo inyectan con `.hubFontScale(_:)`. El Hub no escala.

Sin token a propósito:
- Hub (`Theme`): fecha y nota a 13,6 pt, como en la web del Hub.
- Barras de gráfica con `.cornerRadius(7)` y el radio 9 del donut del panel.
- `glassCard(radius: 22)` y `glassCard(radius: 26)` (no hay token de 22 ni de 26).
- `Palette.configureChrome` y el fondo de `WebScreen` siguen con `UIColor` en hex (mismos valores que `textTertiary`, `accent` y `bg0`).

Fuente: `finance-app/apps/hub/src/app/globals.css` y `terminal.tsx` (solo lectura).

## Colores

| Token | Hex | Uso |
|---|---|---|
| bg | `#202021` | fondo |
| fg | `#EBDBB2` | texto principal, ítem activo |
| dim | `#7C6F64` | chevron inactivo, apps no disponibles, ruta del prompt, fecha, versión y commit |
| muted | `#A89984` | ítems inactivos, signo `$` |
| tan | `#CFC3AB` | cursor, chevron activo |
| sage | `#87AF87` | usuario del prompt (`ia-hub`) |

Siempre modo oscuro.

## Tipografía

Monoespaciada (SF Mono en iOS: `.system(design: .monospaced)`). Cuerpo 16 pt (callout), fecha 13,6 pt, versión y commit 12 pt (caption).

## Comportamiento

- Cabecera: `ia-hub` (sage) + ` ~ ` (dim) + `$` (muted) + cursor; a la derecha, versión y commit del Hub (`v0.5.0` y sha corto inyectado por `build-ipa` como `IAHubCommit`; en local, `dev`). Debajo, la fecha en dim, formato largo es-ES en Europe/Madrid ("domingo, 29 de noviembre de 2026"). Sin saludo.
- Cursor: bloque tan de 0,6 em de ancho y 1,15 em de alto, parpadeo de 1,1 s (50 % encendido). Con "reducir movimiento" fijo.
- Entrada: título y fecha quietos desde el primer frame; solo la lista entra con fade y 4 pt hacia arriba, 360 ms ease-out, 70 ms de escalonado por ítem más 80 ms iniciales. Con "reducir movimiento" aparece sin animar.
- Menú: lista vertical; cada ítem es `>` + nombre en minúsculas + a la derecha versión (6 ch, alineada a la derecha) y commit (7 ch) en 12 pt dim, como en `HubCatalog`. Activo: texto fg, chevron tan desplazado 3 px a la derecha y versión en muted; transición de 120 ms. Inactivo: texto muted, chevron dim.
- Apps sin URL (`habits`, `tasks`, `reads`, v0.0.1): todo en dim y no seleccionables, sin etiqueta.
- Web: flechas y j/k navegan, Enter abre. En iOS: tocar abre la app (no hay hover). Con teclado externo en iPad se puede añadir la navegación con `MenuNavigator` más adelante.
- Layout: caja de 26 rem (416 pt) como máximo, centrada en pantalla, `padding` de 2 rem.

## Pendiente de afinar (cuando haya dispositivo)

- Ajustar tamaños al iPhone 13 mini (pantalla pequeña).
- Icono de la app y pantalla de lanzamiento con el fondo `#202021` (hay `icon.png` y `apple-icon.png` en el Hub web para reutilizar).
- Háptica al tocar un ítem (ya hay un `Haptics.tap()` ligero).

## Finance (tokens de la web, `apps/finance/web/src/styles/globals.css`)

Implementados en `Sources/HubDesign/Base/Palette.swift` a partir de `Tokens.Colors`, dinámicos claro/oscuro.

| Token | Oscuro | Claro | Uso |
|---|---|---|---|
| bg0 / bg1 / bg2 | `#202021` / `#252526` / `#2C2C2D` | `#F3F0E7` / `#EAE6DA` / `#DFDACD` | fondo, hojas, superficies |
| textPrimary / Secondary / Tertiary | `#FBF1C7` / `#BDAE93` / `#A89984` | `#3C3836` / `#665C54` / `#756A5F` | texto |
| accent | `#CFC3AB` | `#76674C` | acento, lente del dock, estado activo |
| sage / rose | `#87AF87` / `#C58882` | `#4F7355` / `#A0544F` | ingreso / gasto, títulos de página |
| liquid / investment | `#A89984` / `#BDAE93` | `#7C6F64` / `#665C54` | cuentas líquidas / inversión |
| glassFill / glassBorder | `#252526` 94 % / `#A89984` 14 % | `#FAF8F3` 92 % / `#3C3836` 14 % | solo el fallback por debajo de iOS 26; en iOS 26 manda el Liquid Glass nativo |

Tipografía: SF para la interfaz; serif (New York) para la marca y los títulos de página, que van en cursiva y sage. Importes con cifras tabulares.

Norma de UI (formulario de nuevo movimiento como referencia): importe grande sin caja, campos con solo línea inferior, sin títulos ni X de cerrar, pestañas con punto bajo el texto (nunca raya ni píldora con borde), interruptores en píldora suave, selectores en cuadrícula con icono, ✓ redondo para guardar, aire y márgenes laterales antes que ocupar todo el ancho. Piezas en `Sources/HubDesign/Components/FormKit.swift`.

Diferencias con la web (material, navegación, hojas): ver `docs/WEB-VS-NATIVE.md`.
