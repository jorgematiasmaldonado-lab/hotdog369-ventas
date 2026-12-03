import { sql } from "@/lib/db";
import { route, body, id, str, ApiError } from "@/lib/api";
import { requireUser, can } from "@/lib/auth";
import { needTasks } from "@/lib/tasks";
import { audit } from "@/lib/audit";

async function find(reqId: number) {
  const [r] = await sql`SELECT * FROM store_requests WHERE id = ${reqId} AND NOT deleted`;
  if (!r) throw new ApiError(404, "El pendiente no existe.");
  return r;
}

/**
 * Cambios sobre un pendiente:
 *  { done }   tildar / destildar (queda quién y cuándo)       — administrador y dueño
 *  { note }   observación (la ve también quien lo pidió)       — administrador y dueño
 *  { text }   corregir el texto                                — administrador y dueño, o quien lo pidió si sigue sin resolver
 */
export const PUT = route(async (req, { params }) => {
  const user = await requireUser("pendientes.pedir", "pendientes.gestionar");
  await needTasks();
  const r = await find(id(await params));
  const manage = can(user, "pendientes.gestionar");
  const own = r.created_by === user.id && !r.done_at;
  const b = await body(req);
  if (b.done !== undefined) {
    if (!manage) throw new ApiError(403, "No tenés permiso para tildar pendientes.");
    const done = b.done === true;
    await sql`UPDATE store_requests SET done_at = ${done ? sql`now()` : null}, done_by = ${done ? user.id : null} WHERE id = ${r.id}`;
  }
  if (b.note !== undefined) {
    if (!manage) throw new ApiError(403, "No tenés permiso para anotar en los pendientes.");
    const note = str(b.note, "observación", { required: false, max: 500 });
    await sql`UPDATE store_requests SET note = ${note}, note_by = ${note ? user.id : null}, note_at = ${note ? sql`now()` : null} WHERE id = ${r.id}`;
  }
  if (b.text !== undefined) {
    if (!manage && !own) throw new ApiError(403, "No podés modificar este pendiente.");
    await sql`UPDATE store_requests SET text = ${str(b.text, "pendiente", { max: 200 })} WHERE id = ${r.id}`;
  }
  const [after] = await sql`SELECT * FROM store_requests WHERE id = ${r.id}`;
  await audit(sql, user.id, "editar", "pendiente", r.id, r, after);
  return after;
});

export const DELETE = route(async (_req, { params }) => {
  const user = await requireUser("pendientes.pedir", "pendientes.gestionar");
  await needTasks();
  const r = await find(id(await params));
  if (!can(user, "pendientes.gestionar") && !(r.created_by === user.id && !r.done_at))
    throw new ApiError(403, "No podés borrar este pendiente.");
  await sql`UPDATE store_requests SET deleted = true WHERE id = ${r.id}`;
  await audit(sql, user.id, "eliminar", "pendiente", r.id, r, undefined);
  return { ok: true };
});
