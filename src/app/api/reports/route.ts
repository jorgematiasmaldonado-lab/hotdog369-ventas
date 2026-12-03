import { route } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { bizRange } from "@/lib/business-day";
import { reports } from "@/lib/reports";

export const GET = route(async (req) => {
  await requireUser("reportes.ver");
  const u = new URL(req.url);
  const { from, to, cutoff } = await bizRange(u.searchParams, "mes");
  return reports(from, to, cutoff);
});
