import { route } from "@/lib/api";
import { requireUser } from "@/lib/auth";
import { meData } from "@/lib/me";

export const GET = route(async () => meData(await requireUser()));
