import { sql, type Tx } from "./db";

/** Migración que necesitan las funciones de caja, horarios y recargos (005 a 007). */
export const REQUIRED_MIGRATION = "007_recargos.sql";
/** Migración de tareas del turno y pendientes del local. Si falta, esas secciones se ocultan y el resto funciona. */
export const TASKS_MIGRATION = "008_tareas.sql";
/** La más reciente: si falta, se avisa al administrador que actualice la base. */
export const LATEST_MIGRATION = TASKS_MIGRATION;

// Se consulta la base como mucho una vez por minuto (SCHEMA_CACHE_MS=0 solo para pruebas)
const TTL = process.env.SCHEMA_CACHE_MS !== undefined ? Number(process.env.SCHEMA_CACHE_MS) : 60_000;
const cache = new Map<string, { ok: boolean; at: number }>();

/**
 * ¿La base tiene aplicada esa migración?
 * IMPORTANTE: dentro de una transacción hay que pasar `tx`. En Vercel cada instancia usa UNA sola
 * conexión: si se consulta con `sql` mientras la transacción la tiene tomada, la consulta espera
 * para siempre y la venta (y todo el servidor) queda trabada.
 */
export async function hasMigration(name: string, db: Tx = sql): Promise<boolean> {
  const c = cache.get(name);
  if (c && Date.now() - c.at < TTL) return c.ok;
  let ok = false;
  try {
    const [r] = await db`SELECT 1 AS x FROM schema_migrations WHERE name = ${name}`;
    ok = !!r;
  } catch {
    ok = false;
  }
  cache.set(name, { ok, at: Date.now() });
  return ok;
}

/** ¿Están las migraciones de caja, horarios y recargos? (dentro de una transacción, pasar `tx`) */
export const schemaOk = (db: Tx = sql) => hasMigration(REQUIRED_MIGRATION, db);
/** ¿Están las tablas de tareas y pendientes? (dentro de una transacción, pasar `tx`) */
export const tasksOk = (db: Tx = sql) => hasMigration(TASKS_MIGRATION, db);
