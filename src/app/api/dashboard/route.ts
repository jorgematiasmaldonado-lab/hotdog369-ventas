import { route } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { bizRange } from "@/lib/business-day";
import { dashboard } from "@/lib/reports";

export const GET = route(async (req) => {
  await requireUser("dashboard.ver");
  const u = new URL(req.url);
  const { from, to, cutoff } = await bizRange(u.searchParams, "hoy");
  return dashboard(from, to, cutoff);
});
