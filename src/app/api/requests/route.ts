import { after } from "next/server";
import { sql } from "@/lib/db";
import { route, body, str, ApiError } from "@/lib/api";
import { requireUser, can } from "@/lib/auth";
import { needTasks, splitLines } from "@/lib/tasks";
import { sendPush } from "@/lib/push";
import { audit } from "@/lib/audit";

/**
 * Pendientes del local (lo que pide el personal: comprar pan, preparar mayonesa…).
 * Quien los gestiona (administrador y dueño) ve todos; el empleado ve solo los suyos.
 * Los resueltos se muestran 7 días y después se ocultan.
 */
export const GET = route(async () => {
  const user = await requireUser("pendientes.pedir", "pendientes.gestionar");
  await needTasks();
  const all = can(user, "pendientes.gestionar");
  const items = await sql`
    SELECT r.id, r.text, r.created_at, r.created_by, r.done_at, r.note, r.note_at,
           cu.name AS created_by_name, du.name AS done_by_name, nu.name AS note_by_name
    FROM store_requests r
    LEFT JOIN users cu ON cu.id = r.created_by LEFT JOIN users du ON du.id = r.done_by LEFT JOIN users nu ON nu.id = r.note_by
    WHERE NOT r.deleted AND (r.done_at IS NULL OR r.done_at > now() - interval '7 days')
      ${all ? sql`` : sql`AND r.created_by = ${user.id}`}
    ORDER BY (r.done_at IS NOT NULL), CASE WHEN r.done_at IS NULL THEN r.created_at END ASC, r.done_at DESC
    LIMIT 300`;
  return { items, can_manage: all };
});

// Nuevos pendientes: un renglón por pendiente
export const POST = route(async (req) => {
  const user = await requireUser("pendientes.pedir", "pendientes.gestionar");
  await needTasks();
  const b = await body(req);
  const lines = splitLines(str(b.text, "pendiente", { max: 4000 })!).map((l) => l.slice(0, 200));
  if (!lines.length) throw new ApiError(400, "Escribí al menos un pendiente.");
  const [shift] = await sql`SELECT id FROM shifts WHERE user_id = ${user.id} AND status = 'abierto'`;
  await sql.begin(async (tx) => {
    for (const l of lines) await tx`INSERT INTO store_requests (text, created_by, shift_id) VALUES (${l}, ${user.id}, ${shift?.id ?? null})`;
    await audit(tx, user.id, "crear", "pendiente", null, undefined, { pendientes: lines });
  });
  after(() =>
    sendPush(
      {
        title: lines.length === 1 ? `Pendiente: ${lines[0]}` : `${lines.length} pendientes nuevos`,
        body: `${user.name} anotó${lines.length === 1 ? "" : ":\n" + lines.slice(0, 5).join("\n") + (lines.length > 5 ? `\ny ${lines.length - 5} más` : "")}`,
        url: "/pendientes",
        tag: "pendientes",
      },
      { perms: ["pendientes.gestionar"], exceptUserId: user.id },
    ),
  );
  return { created: lines.length };
});
