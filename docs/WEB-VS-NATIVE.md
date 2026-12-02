# Web vs app nativa: qué es igual y qué no

Regla de fondo: **misma identidad y mismo comportamiento, pero la app nativa aprovecha iOS.** La web (`finance-app`) no cambia por nada de esto: lo nativo se adapta a iOS, no al revés.

## Igual en las dos (paridad obligatoria)

| Qué | Detalle |
|---|---|
| Comportamiento y reglas | Validaciones, textos, flujos, campos obligatorios (categoría en gastos e ingresos, solo categorías hoja, concepto vacío = nombre de la categoría), cálculos y formatos de importe. Un cambio funcional va a las dos a la vez. |
| Identidad visual | Paleta gruvbox de `globals.css` (fondo `#202021`, acento tan `#CFC3AB`, ingreso sage, gasto rose), claro y oscuro. Implementada en `Palette.swift` desde `HubDesign` (tokens generados de `design/tokens.json`). |
| Tipografía | Marca "I&A Finance App" en serif, títulos de página en serif cursiva y sage, SF para el resto, cifras tabulares. |
| Norma de UI | Formulario de nuevo movimiento como referencia: importe grande sin caja, campos con solo línea inferior, sin títulos ni X de cerrar, selectores en cuadrícula con icono, ✓ redondo para guardar, pestañas con punto bajo el texto, aire y márgenes laterales. Piezas en `HubDesign` (`Components/FormKit.swift`). |
| Versiones | El Hub muestra la versión de cada web (`HubCatalog`). |

## Distinto a propósito (solo nativa)

| Qué | Web | App nativa |
|---|---|---|
| Material | `.glass` casi opaco con filete fino y `backdrop-filter` | **Liquid Glass nativo** (`glassEffect`) en iOS 26 o superior en tarjetas, botones, cápsulas y ✓ redondo. Por debajo de iOS 26, el fallback gruvbox casi opaco con filete (`gruvboxSurface`). |
| Navegación | Dock flotante con lente en móvil y barra lateral de cristal en escritorio | Vista móvil: `TabView` nativo de Liquid Glass (decisión del usuario; sus iconos sin seleccionar no se pueden colorear en iOS 26). Vista web: barra lateral propia de cristal, con la marca, los destinos y los rangos. |
| Vista móvil / vista web | Cambia por breakpoint CSS (`lg` = 1024 px) | Cambia por ancho de ventana: a partir de 1024 pt (`Tokens.Breakpoint.lg`, el mismo que la web), vista web (dos columnas en Home); por debajo, vista móvil. Funciona al redimensionar en iPad. |
| Selector de rango (Día…Todo) | En la barra lateral en escritorio | Bajo la cabecera, porque la barra lateral es la del sistema. |
| Últimos movimientos en Home | No existe | Tarjeta nativa al final de Home (pendiente de decidir). |
| Hojas | Capa propia con arrastre | Hojas nativas con detents y cristal nativo en iOS 26 (no se fuerza fondo). Antes de iOS 26 llevan el fondo gruvbox. |
| Botón de nuevo movimiento | En el dock y en el encabezado | En el encabezado de Home e Histórico. |
| Gestos y sistema | Ratón y teclado | Háptica, arrastrar para cerrar, teclado numérico, selector de fecha nativo, Dynamic Type, accesibilidad del sistema, widgets y notificaciones (planeado). |
| Distribución | Vercel | Sideloading con Impactor; el certificado caduca a los 7 días. |
| Cerrar sesión (temporal) | "Cerrar sesión" en Ajustes de Finance y Gym, que lleva al Hub | Solo "Volver al Hub" en Finance y Gym; la sesión se cierra únicamente con `exit` en el Hub (decisión del usuario, nov 2026). La web lo adoptará más adelante; entonces esta fila pasa a "Igual en las dos". |
| Acceso a la web | — | La app no abre las webs de Finance ni de Gym (decisión del usuario: la web se abre desde la web, en la app solo app). Única excepción: conectar un banco nuevo, porque el retorno OAuth apunta a la web. |
| Autorrelleno del login del Hub | El navegador asocia la contraseña al dominio | Usuario y contraseña siempre montados a la vez (`.username` y `.password`) para que un solo Face ID rellene los dos. Sin Associated Domains, porque la cuenta gratuita de Impactor no permite ese entitlement: iOS no sugiere la cuenta del dominio arriba del teclado, se elige desde la llave (Contraseñas). Con cuenta de pago haría falta `webcredentials:ia-hub-gym.vercel.app` en el entitlement y el fichero `apple-app-site-association` en la web. |
| Entrada de Finance | Pase del Hub canjeado en `/sso` por la cuenta compartida (NextAuth) | Token de Gym canjeado por un token de la API de Finance (`HubExchange`), sin credenciales en la app. |

## Regla para cambiar cosas

1. Cambio de **comportamiento o de identidad** (colores, textos, reglas, norma de formularios): web y nativa a la vez.
2. Cambio de **material o de navegación**: solo nativa, usando lo que da iOS. No se replica en la web.
3. Si dudas si algo es identidad o material: identidad es lo que se reconoce con los ojos entrecerrados (color, tipografía, aire, minimalismo); material es cómo se dibuja la superficie.
4. La web no se toca desde este repo. Si un cambio nativo exige uno en la web, se avisa antes.
