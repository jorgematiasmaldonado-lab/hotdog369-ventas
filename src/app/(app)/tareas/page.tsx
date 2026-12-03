"use client";
import { useState } from "react";
import useSWR from "swr";
import Link from "next/link";
import { Plus, Pencil, Trash2, Repeat, CircleDot, CheckCircle2 } from "lucide-react";
import { useMe } from "@/components/me";
import { NoAccess } from "@/components/app-shell";
import { Badge, Button, Card, Empty, Field, Input, Loading, Modal, PageTitle, Select, Textarea, cx, useToast } from "@/components/ui";
import { api, fetcher } from "@/lib/client/fetcher";
import { fmtDateTime, fmtTime } from "@/lib/format";

type Def = {
  id: number; text: string; shift_type_id: number | null; user_id: number | null; recurring: boolean; used_at: string | null;
  shift_type_name: string | null; user_name: string | null;
  last_use: { shift_id: number; user_name: string; opened_at: string; shift_type_name: string | null; done_at: string | null } | null;
};
type OpenShift = { id: number; opened_at: string; user_name: string; shift_type_name: string | null; tasks_total: number; tasks_done: number };
type Data = { defs: Def[]; open: OpenShift[]; users: { id: number; name: string }[]; shiftTypes: { id: number; name: string }[] };

const whenText = (d: { shift_type_name: string | null; recurring: boolean }) =>
  d.recurring ? (d.shift_type_name ? `Todos los turnos ${d.shift_type_name}` : "Todos los turnos") : d.shift_type_name ? `Próximo turno ${d.shift_type_name}` : "Próximo turno que se abra";

export default function TareasPage() {
  const { can, me } = useMe();
  const { data, mutate, error } = useSWR<Data>(can("tareas.gestionar") && me?.tasks_ok ? "/api/tasks" : null, fetcher, { refreshInterval: 30000 });
  const [editing, setEditing] = useState<Def | null>(null);
  const toast = useToast();
  if (!can("tareas.gestionar")) return <NoAccess />;
  if (!me?.tasks_ok)
    return <div><PageTitle title="Tareas" /><Card><Empty>Para usar las tareas, ejecutá en Supabase el archivo <b>08_tareas_y_pendientes.sql</b>.</Empty></Card></div>;
  if (error) return <Card><Empty>{(error as Error).message}</Empty></Card>;
  if (!data) return <Loading />;

  const waiting = data.defs.filter((d) => d.recurring || !d.used_at);
  const assigned = data.defs.filter((d) => !d.recurring && d.used_at);
  const remove = async (d: Def) => {
    try { await api(`/api/tasks/${d.id}`, { method: "DELETE" }); toast("Tarea eliminada"); mutate(); } catch (e) { toast((e as Error).message, "bad"); }
  };

  return (
    <div>
      <PageTitle title="Tareas de los turnos" subtitle="Lo que el empleado tiene que hacer en su turno. Le aparece como ficha para ir tildando." />
      <div className="grid gap-4 lg:grid-cols-[420px_1fr]">
        <NewTask data={data} onDone={() => mutate()} />
        <div className="space-y-4">
          {data.open.length > 0 && (
            <Card title="Turnos abiertos ahora">
              <div className="divide-y divide-border">
                {data.open.map((s) => (
                  <Link key={s.id} href={`/turnos/${s.id}`} className="flex items-center justify-between gap-2 py-2 hover:text-primary">
                    <span><b>{s.shift_type_name ?? "Turno"}</b> · {s.user_name} <span className="text-xs text-muted">desde {fmtTime(s.opened_at)}</span></span>
                    {s.tasks_total ? <Badge tone={s.tasks_done === s.tasks_total ? "good" : "accent"}>Tareas {s.tasks_done}/{s.tasks_total}</Badge> : <span className="text-xs text-muted">sin tareas</span>}
                  </Link>
                ))}
              </div>
            </Card>
          )}
          <Card title="Tareas cargadas">
            {!waiting.length ? <Empty>No hay tareas esperando turno.</Empty> : (
              <ul className="divide-y divide-border">
                {waiting.map((d) => (
                  <li key={d.id} className="flex items-start gap-3 py-2.5">
                    {d.recurring ? <Repeat className="mt-0.5 size-4 shrink-0 text-primary" /> : <CircleDot className="mt-0.5 size-4 shrink-0 text-warn" />}
                    <div className="min-w-0 flex-1">
                      <div className="font-semibold">{d.text}</div>
                      <div className="text-xs text-muted">{whenText(d)} · {d.user_name ?? "cualquier empleado"}</div>
                    </div>
                    <button onClick={() => setEditing(d)} className="p-1.5 text-muted hover:text-primary" aria-label="Editar"><Pencil className="size-4" /></button>
                    <button onClick={() => remove(d)} className="p-1.5 text-muted hover:text-bad" aria-label="Eliminar"><Trash2 className="size-4" /></button>
                  </li>
                ))}
              </ul>
            )}
          </Card>
          {assigned.length > 0 && (
            <Card title="Ya asignadas (últimos 3 días)">
              <ul className="divide-y divide-border">
                {assigned.map((d) => (
                  <li key={d.id} className="flex items-start gap-3 py-2.5">
                    {d.last_use?.done_at ? <CheckCircle2 className="mt-0.5 size-4 shrink-0 text-good" /> : <CircleDot className="mt-0.5 size-4 shrink-0 text-muted" />}
                    <div className="min-w-0 flex-1">
                      <div className="font-semibold">{d.text}</div>
                      {d.last_use && (
                        <Link href={`/turnos/${d.last_use.shift_id}`} className="text-xs text-muted hover:text-primary">
                          Turno {d.last_use.shift_type_name ?? ""} de {d.last_use.user_name} · {fmtDateTime(d.last_use.opened_at)} · {d.last_use.done_at ? `hecha ${fmtTime(d.last_use.done_at)}` : "sin hacer"}
                        </Link>
                      )}
                    </div>
                    <button onClick={() => setEditing(d)} className="p-1.5 text-muted hover:text-primary" aria-label="Volver a usar"><Pencil className="size-4" /></button>
                  </li>
                ))}
              </ul>
            </Card>
          )}
        </div>
      </div>
      {editing && <EditTask def={editing} data={data} onClose={() => setEditing(null)} onDone={() => { setEditing(null); mutate(); }} />}
    </div>
  );
}

/** Selectores de turno, empleado y frecuencia */
function TargetFields({ data, v, set, allowOpen }: {
  data: Data; v: { when: string; user: string; recurring: boolean }; set: (v: { when: string; user: string; recurring: boolean }) => void; allowOpen?: boolean;
}) {
  const toOpen = v.when.startsWith("open:");
  const typeName = data.shiftTypes.find((t) => String(t.id) === v.when)?.name;
  return (
    <>
      <Field label="¿En qué turno?">
        <Select value={v.when} onChange={(e) => set({ ...v, when: e.target.value })}>
          <option value="">El próximo turno que se abra</option>
          {data.shiftTypes.map((t) => <option key={t.id} value={t.id}>Turno {t.name}</option>)}
          {allowOpen && data.open.map((s) => <option key={"o" + s.id} value={"open:" + s.id}>Ahora: turno abierto de {s.user_name}{s.shift_type_name ? ` (${s.shift_type_name})` : ""}</option>)}
        </Select>
      </Field>
      {!toOpen && (
        <>
          <Field label="¿Para quién?">
            <Select value={v.user} onChange={(e) => set({ ...v, user: e.target.value })}>
              <option value="">Cualquier empleado</option>
              {data.users.map((u) => <option key={u.id} value={u.id}>{u.name}</option>)}
            </Select>
          </Field>
          <div>
            <span className="mb-1 block text-sm font-medium text-text-2">¿Cada cuánto?</span>
            <div className="grid grid-cols-2 gap-2">
              {[false, true].map((r) => (
                <button key={String(r)} type="button" onClick={() => set({ ...v, recurring: r })}
                  className={cx("rounded-xl border px-3 py-2.5 text-sm font-semibold", v.recurring === r ? "border-primary bg-primary text-white" : "border-border bg-surface-2")}>
                  {r ? (typeName ? `Todos los turnos ${typeName}` : "Todos los turnos") : "Una sola vez"}
                </button>
              ))}
            </div>
          </div>
        </>
      )}
    </>
  );
}

function NewTask({ data, onDone }: { data: Data; onDone: () => void }) {
  const toast = useToast();
  const [text, setText] = useState("");
  const [v, setV] = useState({ when: "", user: "", recurring: false });
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      if (v.when.startsWith("open:")) {
        await api(`/api/shifts/${v.when.slice(5)}/tasks`, { method: "PATCH", body: { add: text } });
        toast("Tareas agregadas al turno abierto");
      } else {
        const r = await api<{ created: number }>("/api/tasks", { body: { text, shift_type_id: v.when ? Number(v.when) : null, user_id: v.user ? Number(v.user) : null, recurring: v.recurring } });
        toast(r.created === 1 ? "Tarea cargada" : `${r.created} tareas cargadas`);
      }
      setText("");
      onDone();
    } catch (e) { toast((e as Error).message, "bad"); }
    setBusy(false);
  };
  return (
    <Card title="Nueva tarea">
      <div className="space-y-3">
        <Field label="Tareas" hint="Una por renglón">
          <Textarea rows={5} value={text} onChange={(e) => setText(e.target.value)} maxLength={4000} placeholder={"Limpiar la plancha\nReponer heladera de bebidas\nBarrer la vereda"} />
        </Field>
        <TargetFields data={data} v={v} set={setV} allowOpen />
        <Button className="w-full" size="lg" disabled={busy || !text.trim()} onClick={save}><Plus className="size-4" />Cargar tareas</Button>
        <p className="text-xs text-muted">Cuando el empleado abre el turno, le aparece la ficha con sus tareas. Si al cerrar quedan tareas sin hacer, tiene que explicar por qué.</p>
      </div>
    </Card>
  );
}

function EditTask({ def, data, onClose, onDone }: { def: Def; data: Data; onClose: () => void; onDone: () => void }) {
  const toast = useToast();
  const used = !def.recurring && !!def.used_at;
  const [text, setText] = useState(def.text);
  const [v, setV] = useState({ when: def.shift_type_id ? String(def.shift_type_id) : "", user: def.user_id ? String(def.user_id) : "", recurring: def.recurring });
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      await api(`/api/tasks/${def.id}`, { method: "PUT", body: { text, shift_type_id: v.when ? Number(v.when) : null, user_id: v.user ? Number(v.user) : null, recurring: v.recurring, reuse: used } });
      toast(used ? "La tarea va a salir de nuevo" : "Tarea guardada");
      onDone();
    } catch (e) { toast((e as Error).message, "bad"); }
    setBusy(false);
  };
  return (
    <Modal open onClose={onClose} title={used ? "Volver a usar la tarea" : "Editar tarea"}
      footer={<Button className="w-full" disabled={busy || !text.trim()} onClick={save}>{used ? "Asignar de nuevo" : "Guardar"}</Button>}>
      <div className="space-y-3">
        <Field label="Tarea"><Input value={text} onChange={(e) => setText(e.target.value)} maxLength={200} /></Field>
        <TargetFields data={data} v={v} set={setV} />
        {used && <p className="text-xs text-muted">Esta tarea ya se asignó a un turno. Al guardar, vuelve a quedar lista para el próximo turno que elijas.</p>}
      </div>
    </Modal>
  );
}
