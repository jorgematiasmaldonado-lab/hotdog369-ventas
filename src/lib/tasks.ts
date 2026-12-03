import "server-only";
import { sql, type Tx } from "./db";
import { ApiError, num, bool } from "./api";
import { tasksOk } from "./schema";

export type ShiftTask = { id: number; text: string; sort: number; done_at: string | null; done_by_name: string | null };

/** Divide un texto en renglones (uno por tarea o pendiente), sin viñetas ni renglones vacíos. */
export function splitLines(text: string, max = 20) {
  return text
    .split(/\r?\n/)
    .map((l) => l.replace(/^\s*(?:[-*•·]|\d+[.)])\s*/, "").trim())
    .filter(Boolean)
    .slice(0, max);
}

/**
 * Asigna al turno recién abierto las tareas que le corresponden:
 * las de "cualquier turno" o de su tipo, para cualquier empleado o para quien lo abre.
 * Las de una sola vez se marcan como usadas (SKIP LOCKED: si dos turnos abren a la vez, la toma uno solo).
 */
export async function assignTasks(tx: Tx, shift: { id: number; shift_type_id: number | null; user_id: number }) {
  const defs = await tx`
    SELECT id, text, recurring FROM task_defs
    WHERE active AND (recurring OR used_at IS NULL)
      AND (shift_type_id IS NULL OR shift_type_id = ${shift.shift_type_id})
      AND (user_id IS NULL OR user_id = ${shift.user_id})
    ORDER BY id FOR UPDATE SKIP LOCKED`;
  let sort = 0;
  for (const d of defs) {
    await tx`INSERT INTO shift_tasks (shift_id, task_def_id, text, sort) VALUES (${shift.id}, ${d.id}, ${d.text}, ${sort++})`;
    if (!d.recurring) await tx`UPDATE task_defs SET used_at = now() WHERE id = ${d.id}`;
  }
  return defs.length;
}

export async function shiftTasks(shiftId: number, db: Tx = sql): Promise<ShiftTask[]> {
  return (await db`
    SELECT t.id, t.text, t.sort, t.done_at, u.name AS done_by_name
    FROM shift_tasks t LEFT JOIN users u ON u.id = t.done_by
    WHERE t.shift_id = ${shiftId} ORDER BY t.sort, t.id`) as unknown as ShiftTask[];
}

export async function needTasks() {
  if (!(await tasksOk())) throw new ApiError(409, "Falta actualizar la base de datos: ejecutá el archivo 08_tareas_y_pendientes.sql en Supabase.");
}

/** Valida a qué turno y empleado va la tarea. */
export async function target(b: Record<string, unknown>) {
  const shiftTypeId = num(b.shift_type_id, "turno", { required: false, int: true });
  const userId = num(b.user_id, "empleado", { required: false, int: true });
  if (shiftTypeId) {
    const [t] = await sql`SELECT 1 FROM shift_types WHERE id = ${shiftTypeId}`;
    if (!t) throw new ApiError(400, "El turno elegido no existe.");
  }
  if (userId) {
    const [u] = await sql`SELECT 1 FROM users WHERE id = ${userId} AND active`;
    if (!u) throw new ApiError(400, "El empleado elegido no existe.");
  }
  return { shiftTypeId, userId, recurring: bool(b.recurring, false) };
}

