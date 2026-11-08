# Contrato de la API de Gym (propuesto, NO implementado)

Gym web no tiene API: todo va por server actions de Next.js (`apps/gym/src/lib/actions/*`). La app nativa necesita endpoints REST. Implementarlos exige tocar el repo `finance-app`, que está fuera de alcance salvo autorización explícita del usuario. Hasta entonces la app usa `MockGymRepository` (datos de ejemplo, marcados como "EJEMPLO" en la UI).

## Reglas

- Base: `https://ia-hub-gym.vercel.app/api/mobile`.
- Auth: `POST /auth/login` devuelve un token de portador (JWT) con caducidad larga o refresco; el resto de rutas llevan `Authorization: Bearer <token>`. No reutilizar la cookie de NextAuth.
- JSON en snake_case; fechas de día como `YYYY-MM-DD`, instantes en ISO 8601.
- Todas las consultas filtran por el usuario del token (igual que las server actions actuales).
- Cada endpoint reutiliza la lógica existente de `apps/gym/src/lib/actions/*` y de `app/(app)/page.tsx` para no duplicar reglas (recurrentes, racha, récords).

## Endpoints

| Método y ruta | Devuelve / hace | Origen en la web |
|---|---|---|
| `POST /auth/login` `{email,password}` | `{access_token, user}` | NextAuth credentials |
| `GET /home` | `GymHome` (ver abajo) | `app/(app)/page.tsx` |
| `GET /routines` | `[Routine]` con ejercicios | `lib/actions/routines.ts` |
| `GET /routines/{id}` | `Routine` | `getRoutine` |
| `POST /routines` · `PUT /routines/{id}` · `DELETE /routines/{id}` | CRUD, incluidos `weekdays` y orden de ejercicios | `routines.ts` |
| `PUT /checks` `{routine_id, week_start, weekday, status}` | marcar hecho / pospuesto | `workout-checks.ts` |
| `GET /exercises?query=&category=` | catálogo | `actions/exercises` |
| `POST /sessions` `{routine_id?}` | inicia sesión; devuelve sesión activa | `sessions.ts` |
| `GET /sessions/active` | sesión en curso (para sincronizar entre dispositivos) | `getActiveSession` |
| `PUT /sessions/{id}/sets/{set_id}` `{weight_kg,reps,completed}` | guardar serie | `sessions.ts` |
| `PUT /sessions/{id}/rest` · `/pause` | descanso y pausa persistidos | `session-pause.ts` |
| `POST /sessions/{id}/finish` | termina y devuelve resumen con récords | `sessions.ts` |
| `GET /progress?range=` | series y estadísticas | `app/(app)/progreso` |

## `GymHome`

```json
{
  "calendar": [{"id": "uuid", "day": "2026-11-03", "routine_name": "Empuje"}],
  "recurring": [{
    "routine_id": "uuid", "name": "Empuje", "weekday": 0, "exercise_count": 4,
    "status": "done|skipped|pending", "done_day": "2026-11-02",
    "avg_minutes": 55, "last_day": "2026-10-26"
  }],
  "weekly_volume": [{"start": "2026-11-02", "volume": 10400.5}],
  "streak": 4,
  "records": [{"id": "uuid", "exercise": "Press banca", "weight_kg": 82.5, "reps": 6, "day": "2026-11-05"}]
}
```

`weekday` es 0 = lunes. Estos tipos ya existen en `Sources/GymKit/Models.swift` y se decodifican con `convertFromSnakeCase` (hay test).

## Tiempo real

La web sincroniza la sesión en vivo por *polling* cada 3 s más foco/visibilidad. El cliente nativo puede hacer lo mismo contra `GET /sessions/active`, o usar notificaciones push más adelante.

## Cambios previstos en finance-app (a pedir al usuario)

- Rama aparte (`feat/gym-mobile-api`), sin merge ni deploy hasta que lo revise.
- Route handlers en `apps/gym/src/app/api/mobile/**`, extrayendo la lógica de las server actions a funciones compartidas.
- Emisión y validación de token propias (sin tocar NextAuth).
- Sin migraciones de base de datos.
