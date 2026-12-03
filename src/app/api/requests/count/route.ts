import { sql } from "@/lib/db";
import { route } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { tasksOk } from "@/lib/schema";

// Cantidad de pendientes sin resolver (para el número rojo del menú y el panel)
export const GET = route(async () => {
  await requireUser("pendientes.gestionar");
  if (!(await tasksOk())) return { open: 0, items: [] };
  const items = await sql`
    SELECT r.id, r.text, r.created_at, u.name AS created_by_name
    FROM store_requests r LEFT JOIN users u ON u.id = r.created_by
    WHERE NOT r.deleted AND r.done_at IS NULL ORDER BY r.created_at LIMIT 200`;
  return { open: items.length, items: items.slice(0, 6) };
});
