# Plan

## Estado actual

- [x] Repo local creado (`git init`), sin remoto. No es un fork; empieza limpio.
- [x] Esqueleto SwiftPM con `HubCore` (lógica), `IAHub` (UI SwiftUI) y tests.
- [x] UI del Hub escrita (prompt tecleado, cursor, menú, web embebida).
- [x] Swift 6.4.2 instalado con swiftly (`~/.local/share/swiftly`, sin tocar el perfil de shell). Para usarlo: `export PATH="$HOME/.local/share/swiftly/bin:$PATH"`.
- [x] `HubCore` compila y `swift test --filter HubCoreTests` pasa (5 tests) en Linux.
- [ ] La UI (`IAHub`) **no está compilada para iOS**: en Linux sus ficheros compilan vacíos por `#if canImport(SwiftUI)`. Hace falta xtool + SDK de iOS.
- [ ] swiftly avisó de paquetes del sistema recomendados: `sudo apt-get -y install binutils-gold libicu-dev libcurl4-openssl-dev libedit-dev libsqlite3-dev libncurses-dev libpython3-dev libxml2-dev zip` (necesita sudo; por ahora no ha hecho falta).

## Decisión pendiente: cómo distribuir el .ipa

El usuario quiere usar un servicio de sideload (AltStore, Sideloadly o Signulous) y evitar reinstalar cada 7 días.

- Apple ID gratis (AltStore/Sideloadly): caduca a los 7 días. El refresco automático necesita un ordenador con AltServer/Sideloadly en la misma Wi-Fi, y ambos son oficiales solo en Windows/macOS.
- Cuenta de desarrollador de pago: 1 año.
- Signulous (de pago): firma con certificado propio, sin ordenador y sin límite de 7 días; si Apple lo revoca hay que volver a firmar.
- AltStore PAL: solo UE, exige notarización y cuenta de pago.
- Verificar precios y condiciones actuales antes de decidir; lo anterior es de memoria.

Camino recomendado por tener que trabajar desde Linux: **compilar un .ipa sin firmar en un runner macOS de GitHub Actions** y subirlo al servicio de firma. No necesita `Xcode.xip` ni Apple ID en esta máquina. Repo en GitHub (hoy público, para no gastar cuota de Actions) y un `.xcodeproj` o esquema para `xcodebuild`, que hoy no existe. xtool queda como vía de desarrollo rápido opcional.

## Fase 0 — Toolchain (bloqueante)

- [x] Instalar Swift (`scripts/setup-toolchain.sh`) y verificar `swift --version`.
- [x] `swift build --target HubCore` y `swift test --filter HubCoreTests` en verde.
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

## Finance nativo (en curso)

Decisión: una sola app (Hub) con Finance y Gym como módulos Swift; se migra pantalla a pantalla y lo no migrado se abre en la web. La API FastAPI y la BD no se tocan (`finance-app` es solo lectura).

- [x] `FinanceKit` (Foundation, probado en Linux): modelos, cliente con JWT y reinicio de sesión en 401, rangos y datos de la gráfica, patrimonio. 16 tests.
- [x] Pantallas: login (credenciales en Keychain), home con patrimonio, rangos, resumen, gráfica de actividad y últimos movimientos; privacidad; abrir versión web.
- [ ] Compilar la UI nueva en CI y revisar en el iPhone (nunca se ha compilado).
- [x] Liquid Glass nativo conservado y combinado con la identidad gruvbox en la rama `feat/gruvbox-ipad` (ver "Identidad visual e iPad" y `docs/WEB-VS-NATIVE.md`).
- [x] Movimientos (mes, filtro por tipo, búsqueda, nuevo/editar/eliminar), Cuentas (alta, edición, archivar, eliminar) y Presupuestos (lectura por mes), con pestañas. Sin compilar aún en CI.
- [ ] Siguiente: recurrentes, informe mensual, vivienda, categorías, edición de presupuestos; luego widgets, pantalla de bloqueo y notificaciones.
- Nota API: el JWT dura 60 min y no hay refresco; por eso se guardan credenciales y se reautentica al recibir 401.

## Gym nativo (en curso, con datos de ejemplo)

- [x] `GymKit` (modelos, calendario mensual, `GymRepository`, `MockGymRepository`) con tests.
- [x] Pantallas nativas con datos de ejemplo: Inicio (calendario, workouts recurrentes, volumen semanal, racha y récords) y Rutinas (lista y detalle). Desde la release 0.5.0, "gym" en el Hub abre la app nativa (antes "gym beta"); la web queda en Ajustes > "Abrir versión web".
- [x] Rama `feat/gym-gruvbox` (desde `feat/gruvbox-ipad`): Gym con la identidad de Finance (Palette, Liquid Glass, títulos serif, iconos finos), barra lateral en iPad (≥1000 pt) y pestañas como la web (Inicio, Rutinas, Histórico, Progreso, Ejercicios). Inicio como la web: calendario, recurrentes con etiqueta Sin hacer/Hoy/Mañana y hoja de marcar/posponer, volumen con barras en píldora y variación, racha y récords. Rutinas en rejilla de dos columnas en iPad. Sin compilar en CI; verificado con `swiftc -parse` y `swift test`.
- [x] Segunda tanda en la misma rama: Histórico (rangos y lista de sesiones), Progreso (rangos, resumen y vistas Rutinas/Músculos/Ejercicios con tendencia), Ejercicios (búsqueda sin acentos, categorías, grupos plegables y ficha) y Ajustes (hoja con tema y equipamiento). Todo con datos de ejemplo.
- [x] Sesión en vivo nativa (con estado local, sin guardar): lista de ejercicios con series editables (kg y reps), marca de serie con descanso automático, aviso de récord, saltar/cambiar/añadir ejercicio, añadir o quitar series, barra de descanso (+15, pausa, saltar), terminar con resumen y salir con confirmación. La lógica (`LiveSession`, `RestTimer`) está en `GymKit` con tests. Se abre desde "Iniciar entrenamiento" en el detalle de la rutina.
- [x] Edición de rutinas nativa (con datos de ejemplo en memoria): crear, renombrar, días, eliminar, añadir ejercicio desde el catálogo, quitar, subir/bajar y ajustar series, repeticiones y descanso.
- [x] Calendario de Inicio como la web: tira semanal deslizable (52 semanas atrás, 8 adelante) con título (Esta semana, Semana pasada…), calendario mensual en hoja, detalle del día en hoja y detalle de sesión (también desde el Histórico).
- [x] Detalle de progreso por rutina, músculo y ejercicio: último, mejor y cambio, gráfica de línea con área y lista de sesiones (datos de ejemplo).
- [ ] Pendiente de Gym nativo: modo tarjetas de la sesión, aviso de sesión activa y sincronización entre dispositivos (necesitan API).
- [x] API de Gym implementada en `finance-app` (rama `feat/gym-mobile-api`, aún sin desplegar). Cliente real `GymClient` con login y token en el Keychain (cuentas `gym.credentials` y `gym.session`), reintento tras 401, rutinas, recurrentes, sesiones, progreso y catálogo desde el servidor, y sesión en vivo guardada en el servidor (series con guardado diferido, terminar, descartar y continuar una sesión en curso). Siempre contra producción: en la 0.5.0 se quitaron el servidor de pruebas y el secreto de bypass de Vercel, y al arrancar se borran los valores guardados (`gym.apiBase`, `gym.bypass`).
- [x] Sesión de Gym validada: si quedaban `gym.apiBase`/`gym.bypass` (sesión del preview) se borran sesión, credenciales y caché una vez; al arrancar se revalida la sesión con un login contra el servidor (401 o usuario distinto → login; sin red → se mantiene con caché), y un 401 que no se arregla con el re-login cierra la sesión y lleva al login. Lógica en `GymKit/GymSession.swift` con tests.
- [ ] Nota API (no tocada): `mobile()` acepta tokens cuyo `sub` no existe en `users` y preview y prod parecen compartir `NEXTAUTH_SECRET`; convendría devolver 401 en ese caso y separar los secretos.
- [x] Imágenes de ejercicios: GIFs de ExerciseGymGifsDB (miniatura WebP en listas, GIF animado en el detalle) y silueta propia (`MuscleFigureView`, dibujada igual que en la web) como respaldo; en catálogo, detalle, líneas de rutina y sesión en vivo. Requiere que la web enlace los GIFs (`pnpm --filter @gym/app link:gifs`) y la API devuelva `image_urls`.
- [ ] Pendiente: probar contra el servidor desplegado, sincronización entre dispositivos y descanso/pausa compartidos (polling), aviso de sesión activa en Inicio.
- [x] Heatmap de actividad en Inicio (rama `feat/gym-heatmap-ios`, igual que la web): cabecera "Actividad" con la racha integrada (llama naranja desaturada), cuadrícula de 53 semanas × 7 días (lunes primero, `Canvas`; por debajo de ~1000 pt de ancho, celdas de 16 pt con separación de 3 pt y scroll horizontal anclado a la semana actual, o a enero en años pasados, con L/X/V/D fijos; a partir de ~1000 pt, año entero sin scroll y a todo el ancho de la columna), etiquetas de mes sin solaparse, leyenda Menos/Más, hoy destacado, días futuros vacíos, selector de años (los pasados de enero a diciembre, cargados con `GET /activity?year=`) y detalle del día al tocar. Los niveles 0-4 vienen del servidor (`level`) y no se recalculan; colores = acento al 30/52/76/100 %. La lógica está en `GymKit/Activity.swift` con tests. Depende de la API de `feat/gym-heatmap-home` (`activity_from`, `activity`, `activity_years` en `/home` y `/activity`); con un servidor antiguo la cuadrícula sale vacía y sin años pasados. Sin compilar en CI.
- [ ] Heatmap: el detalle de un día se abre con `GET /sessions` (lista completa) filtrando por día, porque `calendar` de `/home` solo trae las sesiones recientes. Si `/sessions` pagina o limita en el servidor, los días antiguos no abrirían detalle: comprobarlo con el servidor real.
- [x] Progreso de Gym como la web (rama `feat/gym-progreso-ios`, desde `feat/gym-heatmap-ios`; sin compilar en CI, solo `swiftc -parse` y `swift test` de `GymKit`): pestaña **Fuerza** (selector de ejercicio en hoja con miniatura, chips con contador, lupa que se expande, orden "Más entrenados"/A-Z; curva de 1RM con eje temporal real y año en etiquetas si cruza año o supera 365 días; récords por rango de repeticiones) y **mapa de músculos** (silueta frente/espalda con los trazados SVG de la web, intensidad `0,25 + 0,7 · series/máx`; recuadros solo con ancho de gráfico ≥ 560 pt, en estrecho solo color; barras debajo). Todo consume `GET /progress/strength` y `GET /progress/muscle-volume` sin calcular nada en cliente (`GymClient.strength` y `muscleVolume`; el mock simula el servidor).
- [x] UI general de Gym (misma regla que la web): dato no clicable sin tarjeta y lista plana con separadores finos (solo lo clicable lleva tarjeta); resumen en una línea (`GymStatLine`: sesiones, tiempo `h min`, volumen kg + rango; en detalles ejercicio "Mejor serie / 1RM est.", rutina "Mejor sesión / Volumen medio", entrenamiento fecha, hora, duración y volumen); cabecera con título y pestañas agrupados y más aire entre grupos; en pantalla estrecha el rango es un selector compacto arriba a la derecha ("Año ⌄") que abre una hoja con Semana/2 semanas/Mes/3 meses/Año/Todo (en vista web sigue la barra de rangos en la cabecera).
- [x] **Dependencia de la API:** `/progress/strength` y `/progress/muscle-volume` llegan a producción con el release conjunto de Gym 0.9.0 (iOS 0.5.0); si la app se instala antes de que la web esté desplegada, Fuerza y Músculos mostrarán el aviso de carga fallida.
- [ ] Fuerza y mapa: revisar visualmente en iPad y iPhone (trazados aproximados de la silueta, posición de recuadros, tamaño de texto de "FRENTE/ESPALDA" en estrecho, tocar un punto de la curva para ver su detalle).
- [x] Reporte mensual de Gym como la web (rama `feat/gym-reporte-ios`; sin compilar en CI, solo `swiftc -parse` y `swift test` de `GymKit`): botón de gráfico junto a Ajustes en Inicio que abre una hoja nativa con selector de mes (sin meses futuros), línea sesiones / tiempo / volumen con delta % vs mes anterior, días entrenados, récords del mes (8 y "Ver más") y top 6 de músculos con barra y delta de series. Consume `GET /progress/report?month=` (`GymClient.monthlyReport`; el mock lo simula) y no calcula nada salvo el delta, aislado en `ReportDelta.pct` (`Sources/GymKit/Report.swift`). La caché sin red sirve los meses ya vistos (clave = URL con `month`).
- [x] Deltas del reporte en el mes en curso: se comparan con el ritmo del mes anterior (anterior × día de hoy / días del mes), no se muestran los 6 primeros días y aparece la nota "% frente al ritmo del mes anterior". Meses pasados, sin cambios. Lógica en `ReportDelta` (`Sources/GymKit/Report.swift`).
- [ ] Paridad: aplicar la misma regla de deltas en la web (`apps/gym/src/lib/report-month.ts` y `report-modal.tsx`). La API de `/progress/report` aún no está en producción.
- [ ] Sustituir `MockGymRepository` por el cliente real cuando exista la API; después sesión en vivo, progreso y ejercicios.

## Paridad con la web de Finance (nov 2026)

Hecho en nativo (mismo comportamiento que la web 0.8.3): home con patrimonio (porcentajes, reserva disponible, piso), avisos de presupuesto, recurrentes (lista, marcar pagado, ajustar pago, editar y borrar plantilla), informe mensual, histórico con filtros (rango, tipo, cuenta, categoría, importe, orden), movimientos con tipo Ajuste y recurrentes, categoría obligatoria, cuentas con detalle (saldo del último año e historial), presupuestos con crear, editar, eliminar e histórico, categorías (crear, editar, eliminar, icono), patrimonio y vivienda (editar piso, añadir pago, sumar o no), ajustes.

Flujo del dinero (Sankey, web 0.9.0, rama `finance-sankey-ios`): tarjeta como cabecera del Dashboard de la Home (sigue su rango, "Ver detalle") y hoja de detalle con rangos Día…Todo, flechas de mes, resumen, Flujo/Barras, agrupar por, vista, filtros, zoom como transformación nativa (el nodo tocado se convierte en la cabecera del nivel y sus flujos brotan de él; en la web es un zoom de cámara) con miga de pan, tooltip al mantener pulsado y apertura de Movimientos filtrados. El layout es un port del de recharts con test dorado contra su salida. En iPhone, carrusel por columnas con snap (iOS 17+; en iOS 16 sin snap) y puntos. Usa `GET /reports/cashflow`, que solo está en la API de main hasta el release de la web. Sin compilar aún en CI.

Pendiente respecto a la web:
- Dashboard desplegable de la home (gráficos por categoría y cuenta).
- Bancos conectados (open banking): se abre la web desde Ajustes.
- Reordenar cuentas y categorías arrastrando, y color de cuenta.
- Editar en un movimiento si es recurrente o está ligado al piso.
- Dividir un movimiento (split).
- Pagos con "Estimado" visibles como tales en el calendario.

## Identidad visual e iPad (rama `feat/gruvbox-ipad`)

Motivo: la UI de Finance se construyó con piezas de sistema (`Form`, `Picker`, `TabView`, `glassEffect`, tipografía redondeada, colores saturados) y perdió el gruvbox y el minimalismo de la web. El iPad pasa a ser el dispositivo de desarrollo; el iPhone se actualiza cuando haya una versión sólida.

Hecho (sin compilar en CI todavía; solo análisis sintáctico y tests de la lógica en Linux):
- [x] `Palette` con los tokens de la web (`globals.css`) en oscuro y claro, dinámicos. `FinanceStyle` apunta a ellos (ingreso sage, gasto rose, líquido beige, inversión, piso tan).
- [x] Liquid Glass nativo (`glassEffect`) en tarjetas, cápsulas y ✓ redondo en iOS 26 o superior, con tinte cálido muy suave, filete fino y radio 30 como las tarjetas de la web; fallback gruvbox casi opaco con filete por debajo (`gruvboxSurface`). Fondo liso `bg0`, `Hairline` en lugar de `Divider`.
- [x] Tipografía: marca `I&A Finance App` en serif, títulos de página en serif cursiva sage, sin `.rounded`.
- [x] Navegación: `TabView` nativo (barra de cristal que se minimiza al desplazar en iOS 26; barra lateral adaptable en iPad con iOS 18 o superior). El botón de nuevo movimiento vuelve al encabezado.
- [x] `FormKit`: selector de tipo en píldora suave, importe de 56 pt sin caja, campos con solo línea inferior, filas con icono, selector en cuadrícula con hoja inferior, pestañas con punto, ✓ redondo, casilla cuadrada.
- [x] Formulario de nuevo movimiento rehecho según la norma (sin título, sin X, sin `Form`).
- [x] Login con campos de línea inferior y botón redondo.
- [x] iPad: `TARGETED_DEVICE_FAMILY` 1,2 y las cuatro orientaciones. Hub 0.4.0.
- [x] Sello de compilación en el Hub (`v0.4.0 · #número de ejecución · commit`) para saber qué `.ipa` hay instalado; el workflow pasa `CURRENT_PROJECT_VERSION` y `GIT_SHA`. Solo nativo.

Pendiente (misma norma de UI, pantalla a pantalla):
- [ ] Sustituir `Form`/`List`/`Picker` de sistema en Cuentas, Presupuestos, Categorías, Ajustes, Vivienda y pagos recurrentes por `FormKit`.
- [ ] `SheetContainer` aún lleva título y "Cerrar": la norma pide arrastrar para cerrar y sin título.
- [ ] Selector de fecha con calendario propio como la web (hoy hoja con `DatePicker` gráfico).
- [ ] Recurrentes y Ajustes como destinos propios en la barra lateral del iPad.
- [x] **Vista adaptable por ancho, primera versión:** se mide el ancho de la ventana y, a partir de 1000 pt (`FinanceLayout.webBreakpoint`), Home pasa a la vista web: columna principal (rango, actividad, resumen, últimos movimientos) y columna lateral de 380 pt (patrimonio, alertas, recurrentes), con hasta 1180 pt de ancho. Por debajo, la vista móvil de siempre. Reacciona al redimensionar (Split View, Stage Manager) y al girar. El ancho se mide dentro de cada página (`adaptiveWidth`), no desde la raíz: medirlo en la raíz del `TabView` no activó la vista web en el iPad. Cada página muestra abajo a la derecha una etiqueta temporal `<ancho> pt · <modo>` para depurar; quitarla cuando esté estable. Cuentas, Histórico, Presupuestos, Recurrentes y Categorías ensanchan su columna centrada a 820 pt. La navegación la adapta el sistema (`TabView` con `sidebarAdaptable`).
- [x] Vista web de Home igual que la de la web (`page.tsx`, bloque `lg`): fila superior de dos columnas iguales (Patrimonio | Actividad), alertas de presupuesto y recurrentes a todo el ancho, y Resumen como una sola tarjeta con tres columnas e iconos (en móvil también). Hoja de nuevo movimiento a la altura de su contenido.
- [x] Dashboard plegable como el de la web: evolución del patrimonio, saldo por cuenta con chips, gastos e ingresos acumulados, y columna lateral con patrimonio, top movimientos y top categorías; Últimos movimientos (solo nativo) al final.
- [x] Barra lateral con Recurrentes y Ajustes como destinos y rangos con las etiquetas de la web, incluido Mes pasado (solo en la barra lateral; en móvil siguen los siete). El tema sigue como botón único: el usuario pidió no tocarlo.
- [x] Barra lateral propia en vista web (Liquid Glass, gruvbox): navegación, rangos como línea de tiempo vertical (igual que la web), versión, tema y salir. En vista móvil se mantiene la barra nativa.
- [x] Rendimiento: sesión guardada en el llavero (sin login al arrancar), relogin único ante 401 simultáneos, peticiones GET idénticas fusionadas, datos de Home separados en estáticos y por rango con caché en memoria (cambiar de filtro es instantáneo si ya se vio), barra de progreso, y aviso a `/health/db` al abrir el Hub para despertar Vercel y Neon.
- [x] Rendimiento, tanda 2: caché de respuestas GET en disco (`DiskResponseStore`, se borra al cerrar sesión) que se reproduce sin red (`ReplayTransport`) para pintar Home al instante al abrir, precarga en segundo plano de Semana, 3 meses, Año y Mes pasado, esqueletos con brillo, entrada escalonada de las tarjetas, cálculos del Dashboard fuera del hilo principal y una etiqueta temporal con los ms de la última carga o "caché".
- [ ] Rendimiento, siguiente: caché instantánea también en Cuentas, Histórico y Presupuestos; medir en dispositivo con la etiqueta de ms; la clave de caché incluye la fecha de hoy, así que el primer arranque de cada día no encuentra caché.
- [ ] Vista adaptable, pendiente: rejilla de varias columnas en Cuentas, Histórico y Presupuestos, y el Dashboard de la web (gráfico por categoría, barras mensuales y saldo por cuenta), que nunca existió en nativo. El umbral se ajusta tras probarlo en el iPad.
- [ ] Versión 0.9.0 de Finance: esperar a tener todas las pantallas migradas y la vista adaptable. La versión que muestra el Hub para Finance es la de `package.json` de la web (hoy 0.8.3); subirla implica un release de la web, así que se hace en las dos a la vez, no antes.
- [ ] Ancho de contenido en iPad: hoy 640 pt centrado; valorar rejilla de dos columnas.
- [ ] Gym sigue con su acento naranja; alinear cuando se decida.

- [x] Recurrentes: calendario mensual (con detalle del día) y lista, con el interruptor de la web; widget y lista agrupados en dos niveles con el botón Cadencia/Categoría.
- [x] Dashboard: donut de gasto por categoría como el de la web y tarjeta Ingresos vs Gastos mensual.

- [x] Fiabilidad de red: reintento de GET ante 5xx y fallos de red (3 intentos con espera creciente) y máximo 4 peticiones simultáneas; Cuentas con esqueleto y reintento propio.
- [x] Cuentas: detalle y alta/edición con la norma (sin cabecera, selector de la web, importe grande, tipo en cuadrícula). Histórico: buscador que se expande, botón de filtros con insignia, filtros activos como etiquetas y hoja de filtros como la web. Gráficos: animación de dibujado al aparecer.

- [x] Formularios de Presupuesto, Categoría, Editar piso y Pago del piso con la norma (FormSheet, UnderlineField, cuadrículas). Ajustes con la norma y Face ID (`AppLock`: bloqueo al entrar y tras 20 s fuera, escudo de privacidad en el selector de apps, interruptor en Ajustes). Háptica en guardado, selección, filtros y donut. Iconos de trazo fino en toda la app, incluida la barra de pestañas (`ThinSymbol`). Cuentas e Histórico pintan al instante desde caché y van a dos columnas en vista web.
- [ ] Pendiente: caché instantánea de Presupuestos; vista web multicolumna de Presupuestos.
- [ ] Pendiente (paridad con la web): reordenar cuentas y categorías arrastrando, color de cuenta, dividir un movimiento (split), movimiento ligado al piso al editar, bancos conectados nativo.
- [ ] Atajo de añadir movimiento **sin abrir la app**: iOS no permite un formulario propio en widgets ni en la isla dinámica (solo botones). Alternativa viable: App Intent "Añadir gasto" para botón de Acción, Spotlight y Atajos, que pide importe, categoría y cuenta con el diálogo del sistema y lo crea con la sesión guardada. Pendiente de decidir cuenta y categoría por defecto.
- [ ] Notificaciones locales de recurrentes que vencen (más adelante, a petición del usuario). Atajos de teclado en iPad (aplazados).

- [x] Paridad web (tanda 3): color de cuenta con las paletas Tierra y Arena (colores usados en filas y detalle), reordenar cuentas (dentro de su grupo) y categorías (entre hermanas) con botones subir y bajar, "Piso" al editar un gasto (vincular, cambiar de fase o desvincular, con `null` explícito), y Bancos conectados nativo (listar, sincronizar, enlazar cuentas, desvincular; conectar uno nuevo abre la web porque el retorno OAuth apunta a una página web).
- Sin paridad posible: **dividir un movimiento (split)**. La API tiene `POST /transactions/{id}/split`, pero la web no tiene ninguna pantalla que lo use.
- [ ] Reordenar arrastrando (hoy son botones subir y bajar).

## Login único del Hub (rama `feat/hub-login-ios`)

- [x] Sin sesión, la portada del Hub solo muestra el login terminal (`ia-hub login:` / `password:`, atajo de `@gmail.com`, `Login incorrect`, `authenticating…`), igual que la web. Valida con el login móvil de Gym (`GymAuthSession`, token en el Keychain), que pasa a ser la sesión del Hub y se restaura al arrancar.
- [x] Con sesión: prompt `usuario@ia-hub` y `> exit`, que cierra la sesión del Hub y borra el token de Finance y su caché.
- [x] Gym y Finance no tienen login propio ni "Cerrar sesión": solo "Volver al Hub" (Ajustes y barra lateral). Mientras se resuelve la sesión, pantalla de carga con el nombre de la app y una barra (`HubLoader`, como `hub-loader` de la web). Sin sesión del Hub vuelven al Hub.
- [x] Finance ya no guarda credenciales: el token de su API se obtiene canjeando el token de Gym (`HubExchange`) y se renueva igual ante un 401. Al arrancar se borran las credenciales que hubiera guardadas de versiones anteriores.
- [x] Endpoints del canje en producción (Gym 0.9.3 y Finance web 0.9.3, `ab3c215`). Si el canje falla, Finance nativo muestra el error del servidor con Reintentar y `← ia-hub`.
  1. Gym `POST /api/mobile/auth/pass` con `Authorization: Bearer <token móvil de Gym>` y `{"aud":"finance"}` → `{"pass":"<body>.<sig>"}`. Mismo pase que `apps/hub/src/lib/pass.ts` (`HUB_PASS_SECRET`, `sub:"hub"`, 60 s, `jti`). 401 si el token no es válido.
  2. Finance web `POST /api/mobile/hub-token` con `{"pass":"..."}` → `verifyPass(pass, "finance")` y `apiLogin(FINANCE_HUB_EMAIL, FINANCE_HUB_PASSWORD)` → `{"access_token","user"}` (mismo formato que `/auth/login` de la API). 401 si el pase no vale; `Cache-Control: no-store`.
- [ ] Siguiente (más adelante): conectar un banco nuevo sin salir de la app. Hoy abre la web, que ya no tiene sesión porque la app no guarda credenciales.

## Reads nativo (rama `feat/reads-ios`)

Biblioteca EPUB local, lector propio y sync kosync con KOReader (sync.crosspointreader.com). Solo iOS por ahora.

- Motor: Readium Swift Toolkit 3.11.1 (iOS 15+, SPM). Solo lo enlaza `project.yml`; `Package.swift` no lo declara para que `swift test` siga corriendo en Linux.
- `ReadsKit` (Linux): MD5, hash parcial de KOReader (`DocumentHash`), estado de biblioteca (filtros, orden, colecciones, búsqueda) y ajustes del lector.
- `Sources/IAHub/Reads`: Home con portadas, importación (carpeta Reads visible en Archivos y selector), lector y ajustes de lectura (papel, sepia, oscuro, negro; tamaño, fuente, interlineado, márgenes, justificado, guionización, scroll).
- Hecho: fase 1 (biblioteca) y fase 2 (lector con ajustes). Pendiente: fase 3 (sync de lectura), fase 4 (sync de escritura), modal de estadísticas y ajustes de sync.
- Sin compilar SwiftUI ni Readium en Linux: la validación real es build-ipa.

### Cómics y manga en Reads (en curso, rama `feat/reads-comics`)

Decidido con Ander (2026-12-05): solo CBZ; lector página a página con modo manga (derecha a izquierda) y página doble en horizontal; sincronización por el hub (valoración, fechas, colecciones, nombres) como los EPUB, sin pasar por el Kindle. Biblioteca con selector Libros / Cómics (`Book.kind`, por defecto según la extensión). Lector propio sobre `Publication.readingOrder` de Readium (no `CBZNavigatorViewController`). Progreso por página con locator `page:N`. Fuera de esta primera versión: CBR y PDF, scroll vertical (webtoon), panel a panel, detección de páginas anchas.

### Notas previas sobre cómics y manga en Reads

Ander usa la app Panels para leer cómic y manga y quiere tenerlo dentro de Reads. Sin diseñar todavía; pendiente de ver la captura de Panels.

- Formatos candidatos: CBZ (Readium trae `CBZNavigatorViewController`), y quizá CBR y PDF.
- Mismo Home y mismas colecciones; portada y progreso por página.
- Preguntas abiertas: dirección de lectura (manga de derecha a izquierda), página doble en iPad, zoom, y si el sync kosync aplica (KOReader también lee CBZ).
- Home con selector Libros / Cómics (pedido por Ander) para que no se mezclen. Cada uno con sus filtros, orden y colecciones. Implica un campo `kind` en `Book` (por defecto libro) y filtrar la biblioteca por él; los EPUB actuales quedan como libros.

### Servidor de sincronización (CrossPoint Sync) y futuro de Reads

- El servidor (`sync.crosspointreader.com`) es de código abierto (MIT, repo `crosspoint-reader/crosspoint-sync`), autoalojable con Docker. Su contrato está en `docs/API.md` de ese repo.
- Guarda **una fila por (usuario, libro, dispositivo)**; `GET /syncs/progress/{doc}` devuelve la más reciente por `timestamp` entre todos los dispositivos. `GET /api/v1/progress/{doc}` devuelve todas las filas (una por dispositivo). `GET /api/v1/progress` lista todos los libros con título y nombre de archivo.
- Estadísticas: el plugin de KOReader `crosspoint.koplugin` sube historial, subrayados y marcadores. Se leen con `GET /api/v1/stats/overview` y se pueden subir sesiones de la app con `PUT /api/v1/stats/sessions`.
- Los ids de libro no se unifican entre métodos (contenido o nombre de archivo): un libro con los dos métodos son dos documentos.
- Pendiente: mostrar en la hoja de sincronización todos los dispositivos con su posición y hora (diagnóstico).
- Pendiente: estadísticas de lectura (modal), leyendo del servidor y subiendo las sesiones del iPad.
- Idea: Home estilo "Mistbook" (app de lectura muy completa). Sin diseñar; hay que ver referencias.
- Idea: modificar KOReader (plugins en Lua) con el Kindle conectado al PC.
- Pendiente: animaciones, después del pase de UI/UX.

### Reads 0.2.0: lo esencial del lector (dic 2026)

- Hecho: hoja de sincronización con los dispositivos y enlace por título; índice y marcadores; pág. X de Y y tiempo restante; búsqueda; notas a pie; marcadores sincronizados con el servidor; registro de sesiones subido al servidor; fuentes del sistema, grosor y dos columnas; pantalla encendida mientras se lee.
- Fuera por decisión de Ander: brillo propio y diccionario.
- Pendiente: modal de estadísticas (lee `/api/v1/stats/overview` y las sesiones locales), subrayados con notas, selector Libros/Cómics, Home tipo Mistbook, animaciones, plugin de KOReader.

### Reads: subrayados y estadísticas (dic 2026)

- Subrayados: menú "Subrayar" al seleccionar texto, nota y color (amarillo, verde, azul, rosa), pestaña "Subrayados" en el índice y sincronización con los clippings del servidor (`/api/v1/clippings`).
- Estadísticas: modal con tiempo por día, racha, calendario de lectura, libros con más tiempo y datos del servidor (`/api/v1/stats/overview`).
- Pendiente: sección de cómics (CBZ), Home tipo Mistbook, animaciones, plugin de KOReader.
