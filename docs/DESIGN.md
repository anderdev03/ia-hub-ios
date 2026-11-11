# Diseño del Hub (tokens a respetar)

Fuente: `finance-app/apps/hub/src/app/globals.css` y `terminal.tsx` (solo lectura).

## Colores

| Token | Hex | Uso |
|---|---|---|
| bg | `#202021` | fondo |
| fg | `#EBDBB2` | texto principal, ítem activo |
| dim | `#7C6F64` | chevron inactivo, "pronto", ruta del prompt |
| muted | `#A89984` | ítems inactivos, signo `$` |
| tan | `#CFC3AB` | cursor, chevron activo |
| sage | `#87AF87` | usuario del prompt (`ia-hub`) |

Siempre modo oscuro.

## Tipografía

Monoespaciada (SF Mono en iOS: `.system(design: .monospaced)`). Cuerpo 16 pt, "pronto" 12 pt.

## Comportamiento

- Prompt: `ia-hub` (sage) + ` ~ ` (dim) + `$ ` (muted) + texto tecleado `hey there, andia` (fg) + cursor.
- Texto tecleado: se revela carácter a carácter en 0,9 s (`steps(n)`). Con "reducir movimiento" aparece entero.
- Cursor: bloque tan de 0,6 em de ancho y 1,15 em de alto, parpadeo de 1,1 s (50 % encendido). Con "reducir movimiento" fijo.
- Menú: lista vertical; cada ítem es `>` + nombre en minúsculas. Activo: texto fg, chevron tan desplazado 3 px a la derecha; transición de 120 ms. Inactivo: texto muted, chevron dim.
- Ítem sin URL (`habits`): atenuado, con la etiqueta "pronto", no seleccionable.
- Web: flechas y j/k navegan, Enter abre. En iOS: tocar abre la app (no hay hover). Con teclado externo en iPad se puede añadir la navegación con `MenuNavigator` más adelante.
- Layout: contenido centrado en pantalla, `padding` de 2 rem.

## Pendiente de afinar (cuando haya dispositivo)

- Ajustar tamaños al iPhone 13 mini (pantalla pequeña).
- Icono de la app y pantalla de lanzamiento con el fondo `#202021` (hay `icon.png` y `apple-icon.png` en el Hub web para reutilizar).
- Háptica al tocar un ítem (ya hay un `Haptics.tap()` ligero).

## Finance (tokens de la web, `apps/finance/web/src/styles/globals.css`)

Implementados en `Sources/IAHub/Finance/Palette.swift`, dinámicos claro/oscuro.

| Token | Oscuro | Claro | Uso |
|---|---|---|---|
| bg0 / bg1 / bg2 | `#202021` / `#252526` / `#2C2C2D` | `#F3F0E7` / `#EAE6DA` / `#DFDACD` | fondo, hojas, superficies |
| textPrimary / Secondary / Tertiary | `#FBF1C7` / `#BDAE93` / `#A89984` | `#3C3836` / `#665C54` / `#756A5F` | texto |
| accent | `#CFC3AB` | `#76674C` | acento, lente del dock, estado activo |
| sage / rose | `#87AF87` / `#C58882` | `#4F7355` / `#A0544F` | ingreso / gasto, títulos de página |
| liquid / investment | `#A89984` / `#BDAE93` | `#7C6F64` / `#665C54` | cuentas líquidas / inversión |
| glassFill / glassBorder | `#252526` 94 % / `#A89984` 14 % | `#FAF8F3` 92 % / `#3C3836` 14 % | solo el fallback por debajo de iOS 26; en iOS 26 manda el Liquid Glass nativo |

Tipografía: SF para la interfaz; serif (New York) para la marca y los títulos de página, que van en cursiva y sage. Importes con cifras tabulares.

Norma de UI (formulario de nuevo movimiento como referencia): importe grande sin caja, campos con solo línea inferior, sin títulos ni X de cerrar, pestañas con punto bajo el texto (nunca raya ni píldora con borde), interruptores en píldora suave, selectores en cuadrícula con icono, ✓ redondo para guardar, aire y márgenes laterales antes que ocupar todo el ancho. Piezas en `FormKit.swift`.

Diferencias con la web (material, navegación, hojas): ver `docs/WEB-VS-NATIVE.md`.
