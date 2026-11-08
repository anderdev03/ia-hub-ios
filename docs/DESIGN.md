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
