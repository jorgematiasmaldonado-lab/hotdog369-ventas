import { sql } from "@/lib/db";
import { route, body, str, ApiError } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { splitLines, needTasks, target } from "@/lib/tasks";
import { audit } from "@/lib/audit";

// Tareas cargadas por el administrador + turnos abiertos ahora (para agregarles tareas al momento)
export const GET = route(async () => {
  await requireUser("tareas.gestionar");
  await needTasks();
  const defs = await sql`
    SELECT d.id, d.text, d.shift_type_id, d.user_id, d.recurring, d.used_at, d.created_at,
           st.name AS shift_type_name, u.name AS user_name,
           (SELECT json_build_object('shift_id', s.id, 'user_name', su.name, 'opened_at', s.opened_at, 'shift_type_name', sst.name,
                    'done_at', t.done_at)
              FROM shift_tasks t JOIN shifts s ON s.id = t.shift_id JOIN users su ON su.id = s.user_id
              LEFT JOIN shift_types sst ON sst.id = s.shift_type_id
             WHERE t.task_def_id = d.id ORDER BY t.id DESC LIMIT 1) AS last_use
    FROM task_defs d LEFT JOIN shift_types st ON st.id = d.shift_type_id LEFT JOIN users u ON u.id = d.user_id
    WHERE d.active AND (d.recurring OR d.used_at IS NULL OR d.used_at > now() - interval '3 days')
    ORDER BY (d.used_at IS NOT NULL AND NOT d.recurring), d.id DESC`;
  const open = await sql`
    SELECT s.id, s.opened_at, u.name AS user_name, st.name AS shift_type_name,
           (SELECT count(*)::int FROM shift_tasks WHERE shift_id = s.id) AS tasks_total,
           (SELECT count(*)::int FROM shift_tasks WHERE shift_id = s.id AND done_at IS NOT NULL) AS tasks_done
    FROM shifts s JOIN users u ON u.id = s.user_id LEFT JOIN shift_types st ON st.id = s.shift_type_id
    WHERE s.status = 'abierto' ORDER BY s.opened_at`;
  // Quienes pueden abrir turnos (para elegir a quién va la tarea)
  const users = await sql`SELECT u.id, u.name FROM users u JOIN roles r ON r.id = u.role_id
    WHERE u.active AND 'turnos.operar' = ANY(r.permissions) ORDER BY u.name`;
  const shiftTypes = await sql`SELECT id, name FROM shift_types WHERE active ORDER BY sort, name`;
  return { defs, open, users, shiftTypes };
});

// Nueva tarea (un renglón por tarea)
export const POST = route(async (req) => {
  const user = await requireUser("tareas.gestionar");
  await needTasks();
  const b = await body(req);
  const lines = splitLines(str(b.text, "tarea", { max: 4000 })!).map((l) => l.slice(0, 200));
  if (!lines.length) throw new ApiError(400, "Escribí al menos una tarea.");
  const t = await target(b);
  const rows = await sql.begin(async (tx) => {
    const out = [];
    for (const l of lines)
      out.push((await tx`INSERT INTO task_defs (text, shift_type_id, user_id, recurring, created_by)
        VALUES (${l}, ${t.shiftTypeId}, ${t.userId}, ${t.recurring}, ${user.id}) RETURNING *`)[0]);
    await audit(tx, user.id, "crear", "tarea", out[0].id, undefined, { tareas: lines, turno: t.shiftTypeId, empleado: t.userId, siempre: t.recurring });
    return out;
  });
  return { created: rows.length };
});
