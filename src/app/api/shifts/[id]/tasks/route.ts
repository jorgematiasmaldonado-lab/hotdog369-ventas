import { sql } from "@/lib/db";
import { route, body, id, num, str, bool, ApiError } from "@/lib/api";
import { requireUser, can } from "@/lib/auth";
import { tasksOk } from "@/lib/schema";
import { shiftTasks, splitLines } from "@/lib/tasks";
import { audit } from "@/lib/audit";

async function load(shiftId: number) {
  if (!(await tasksOk())) throw new ApiError(409, "Falta actualizar la base de datos (archivo 08) para usar las tareas.");
  const [s] = await sql`SELECT id, user_id, status, tasks_note FROM shifts WHERE id = ${shiftId}`;
  if (!s) throw new ApiError(404, "El turno no existe.");
  return s;
}

// Tareas del turno y observaciones
export const GET = route(async (_req, { params }) => {
  const user = await requireUser("turnos.operar", "turnos.ver_todos");
  const s = await load(id(await params));
  if (s.user_id !== user.id && !can(user, "turnos.ver_todos")) throw new ApiError(403, "No tenés permiso para ver este turno.");
  return { tasks: await shiftTasks(s.id), note: s.tasks_note ?? null };
});

/**
 * Cambios sobre las tareas del turno:
 *  { task_id, done }  tildar / destildar (quien tiene el turno, o el administrador)
 *  { note }           observaciones de tareas (quien tiene el turno, o el administrador)
 *  { add: "texto" }   agregar tareas a un turno (administrador; un renglón por tarea)
 *  { remove: id }     quitar una tarea del turno (administrador)
 */
export const PATCH = route(async (req, { params }) => {
  const user = await requireUser("turnos.operar", "tareas.gestionar");
  const s = await load(id(await params));
  const admin = can(user, "tareas.gestionar");
  if (s.user_id !== user.id && !admin) throw new ApiError(403, "Solo podés marcar las tareas de tu turno.");
  if (s.status !== "abierto" && !admin) throw new ApiError(409, "El turno ya está cerrado.");
  const b = await body(req);

  if (b.task_id !== undefined) {
    const taskId = num(b.task_id, "tarea", { int: true })!;
    const done = bool(b.done, true);
    const [t] = await sql`UPDATE shift_tasks SET done_at = ${done ? sql`now()` : null}, done_by = ${done ? user.id : null}
      WHERE id = ${taskId} AND shift_id = ${s.id} RETURNING id, text`;
    if (!t) throw new ApiError(404, "La tarea no existe.");
  } else if (b.note !== undefined) {
    const note = str(b.note, "observaciones", { required: false, max: 1000 });
    await sql`UPDATE shifts SET tasks_note = ${note} WHERE id = ${s.id}`;
  } else if (b.add !== undefined) {
    if (!admin) throw new ApiError(403, "No tenés permiso para agregar tareas.");
    const lines = splitLines(str(b.add, "tarea", { max: 4000 })!).map((l) => l.slice(0, 200));
    const [m] = await sql`SELECT COALESCE(max(sort), -1)::int AS m FROM shift_tasks WHERE shift_id = ${s.id}`;
    let sort = m.m + 1;
    for (const l of lines) await sql`INSERT INTO shift_tasks (shift_id, text, sort) VALUES (${s.id}, ${l}, ${sort++})`;
    await audit(sql, user.id, "agregar", "tareas_turno", s.id, undefined, { tareas: lines });
  } else if (b.remove !== undefined) {
    if (!admin) throw new ApiError(403, "No tenés permiso para quitar tareas.");
    await sql`DELETE FROM shift_tasks WHERE id = ${num(b.remove, "tarea", { int: true })} AND shift_id = ${s.id}`;
  } else throw new ApiError(400, "Nada para cambiar.");

  const [n] = await sql`SELECT tasks_note FROM shifts WHERE id = ${s.id}`;
  return { tasks: await shiftTasks(s.id), note: n.tasks_note ?? null };
});
