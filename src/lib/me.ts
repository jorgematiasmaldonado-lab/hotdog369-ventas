import "server-only";
import { sql } from "./db";
import type { SessionUser } from "./auth";
import { schemaOk, tasksOk } from "./schema";

/** Datos de sesión que recibe la app: usuario, módulos, configuración (sin claves) y estado de la base. */
export async function meData(user: SessionUser) {
  const modules = await sql`SELECT key, enabled FROM modules ORDER BY sort`;
  const settings = Object.fromEntries((await sql`SELECT key, value FROM settings WHERE key NOT IN ('vapid_keys', 'cron_secret')`).map((r) => [r.key, r.value]));
  const [schema_ok, tasks_ok] = await Promise.all([schemaOk(), tasksOk()]);
  return { user, modules: Object.fromEntries(modules.map((m) => [m.key, m.enabled])) as Record<string, boolean>, settings, schema_ok, tasks_ok };
}
