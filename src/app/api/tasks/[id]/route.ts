import { sql } from "@/lib/db";
import { route, body, id, str, ApiError } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { audit } from "@/lib/audit";
import { needTasks, target } from "@/lib/tasks";

// Editar una tarea (los turnos que ya la tienen conservan el texto anterior)
export const PUT = route(async (req, { params }) => {
  const user = await requireUser("tareas.gestionar");
  await needTasks();
  const taskId = id(await params);
  const b = await body(req);
  const text = str(b.text, "tarea", { max: 200 })!;
  const t = await target(b);
  const [before] = await sql`SELECT * FROM task_defs WHERE id = ${taskId} AND active`;
  if (!before) throw new ApiError(404, "La tarea no existe.");
  // Si era de una vez y ya se usó, volver a guardarla la deja lista para el próximo turno
  const reuse = b.reuse === true;
  const [row] = await sql`UPDATE task_defs SET text = ${text}, shift_type_id = ${t.shiftTypeId}, user_id = ${t.userId}, recurring = ${t.recurring}
    ${reuse ? sql`, used_at = NULL` : sql``} WHERE id = ${taskId} RETURNING *`;
  await audit(sql, user.id, "editar", "tarea", taskId, before, row);
  return row;
});

export const DELETE = route(async (_req, { params }) => {
  const user = await requireUser("tareas.gestionar");
  await needTasks();
  const taskId = id(await params);
  const [row] = await sql`UPDATE task_defs SET active = false WHERE id = ${taskId} RETURNING *`;
  if (!row) throw new ApiError(404, "La tarea no existe.");
  await audit(sql, user.id, "eliminar", "tarea", taskId, row, undefined);
  return { ok: true };
});
