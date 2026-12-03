import { sql } from "./db";

/** Migración que necesitan las funciones de caja, horarios y recargos (005 a 007). */
export const REQUIRED_MIGRATION = "007_recargos.sql";
/** Migración de tareas del turno y pendientes del local. Si falta, esas secciones se ocultan y el resto funciona. */
export const TASKS_MIGRATION = "008_tareas.sql";
/** La más reciente: si falta, se avisa al administrador que actualice la base. */
export const LATEST_MIGRATION = TASKS_MIGRATION;

const cache = new Map<string, { ok: boolean; at: number }>();

/** ¿La base tiene aplicada esa migración? (se consulta como mucho una vez por minuto) */
export async function hasMigration(name: string): Promise<boolean> {
  const c = cache.get(name);
  if (c && Date.now() - c.at < 60_000) return c.ok;
  let ok = false;
  try {
    const [r] = await sql`SELECT 1 AS x FROM schema_migrations WHERE name = ${name}`;
    ok = !!r;
  } catch {
    ok = false;
  }
  cache.set(name, { ok, at: Date.now() });
  return ok;
}

/** ¿Están las migraciones de caja, horarios y recargos? */
export const schemaOk = () => hasMigration(REQUIRED_MIGRATION);
/** ¿Están las tablas de tareas y pendientes? */
export const tasksOk = () => hasMigration(TASKS_MIGRATION);
