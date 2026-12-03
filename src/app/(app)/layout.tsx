import { redirect } from "next/navigation";
import { getUser } from "@/lib/auth";
import { MeProvider } from "@/components/me";
import { AppShell } from "@/components/app-shell";
import { ToastProvider } from "@/components/ui";
import type { Me } from "@/lib/client/types";
import { meData } from "@/lib/me";

export const dynamic = "force-dynamic";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const user = await getUser();
  if (!user) redirect("/login");
  const me: Me = await meData(user);
  return (
    <MeProvider initial={me}>
      <ToastProvider>
        <AppShell>{children}</AppShell>
      </ToastProvider>
    </MeProvider>
  );
}
