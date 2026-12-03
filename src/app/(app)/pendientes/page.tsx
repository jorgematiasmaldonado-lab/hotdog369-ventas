"use client";
import { useState } from "react";
import useSWR from "swr";
import { CheckSquare, Square, MessageSquare, Pencil, Trash2, Plus } from "lucide-react";
import { useMe } from "@/components/me";
import { NoAccess } from "@/components/app-shell";
import { Button, Card, Empty, Field, Input, Loading, Modal, PageTitle, Textarea, cx, useToast } from "@/components/ui";
import { RequestBox, type StoreRequest } from "@/components/tasks";
import { api, fetcher } from "@/lib/client/fetcher";
import { fmtDateTime } from "@/lib/format";

export default function PendientesPage() {
  const { can, me } = useMe();
  const manage = can("pendientes.gestionar");
  const on = !!me?.tasks_ok && can("pendientes.gestionar", "pendientes.pedir");
  const { data, mutate } = useSWR<{ items: StoreRequest[]; can_manage: boolean }>(on ? "/api/requests" : null, fetcher, { refreshInterval: 30000 });
  const [editing, setEditing] = useState<StoreRequest | null>(null);
  const [noting, setNoting] = useState<StoreRequest | null>(null);
  const toast = useToast();
  if (!can("pendientes.gestionar", "pendientes.pedir")) return <NoAccess />;
  if (!me?.tasks_ok)
    return <div><PageTitle title="Pendientes del local" /><Card><Empty>Para usar los pendientes, ejecutá en Supabase el archivo <b>08_tareas_y_pendientes.sql</b>.</Empty></Card></div>;

  if (!manage)
    return (
      <div className="mx-auto max-w-xl">
        <PageTitle title="Pendientes del local" subtitle="Anotá lo que hace falta y seguí cómo va lo que pediste" />
        <Card><RequestBox /></Card>
      </div>
    );

  if (!data) return <Loading />;
  const open = data.items.filter((r) => !r.done_at);
  const done = data.items.filter((r) => r.done_at);
  const refresh = () => { mutate(); };
  const toggle = async (r: StoreRequest) => {
    try { await api(`/api/requests/${r.id}`, { method: "PUT", body: { done: !r.done_at } }); refresh(); } catch (e) { toast((e as Error).message, "bad"); }
  };

  const Item = ({ r }: { r: StoreRequest }) => (
    <li className={cx("flex items-start gap-3 rounded-xl border px-3 py-3", r.done_at ? "border-good/40 bg-good/10" : "border-border bg-surface")}>
      <button onClick={() => toggle(r)} className="mt-0.5 shrink-0" aria-label={r.done_at ? "Marcar como pendiente" : "Marcar como resuelto"}>
        {r.done_at ? <CheckSquare className="size-6 text-good" /> : <Square className="size-6 text-muted hover:text-primary" />}
      </button>
      <div className="min-w-0 flex-1">
        <div className={cx("font-semibold", r.done_at && "text-muted line-through")}>{r.text}</div>
        <div className="text-xs text-muted">
          Pidió {r.created_by_name ?? "—"} · {fmtDateTime(r.created_at)}
          {r.done_at && <> · <span className="text-good">Resuelto {fmtDateTime(r.done_at)}{r.done_by_name ? ` por ${r.done_by_name}` : ""}</span></>}
        </div>
        {r.note && <div className="mt-1 flex items-start gap-1 rounded-lg bg-surface-2 px-2 py-1 text-xs"><MessageSquare className="mt-0.5 size-3 shrink-0" /><span><b>{r.note_by_name ?? "Nota"}:</b> {r.note}</span></div>}
      </div>
      <div className="flex shrink-0 gap-0.5">
        <button onClick={() => setNoting(r)} className="p-1.5 text-muted hover:text-primary" aria-label="Anotar"><MessageSquare className="size-4" /></button>
        <button onClick={() => setEditing(r)} className="p-1.5 text-muted hover:text-primary" aria-label="Editar"><Pencil className="size-4" /></button>
      </div>
    </li>
  );

  return (
    <div>
      <PageTitle title="Pendientes del local" subtitle="Lo que pide el personal. Tildá cuando esté resuelto; el empleado ve el estado y tus notas." />
      <div className="grid gap-4 lg:grid-cols-[1fr_360px]">
        <div className="space-y-4">
          <Card title={`Sin resolver (${open.length})`}>
            {!open.length ? <Empty>No hay pendientes. ¡Todo al día!</Empty> : <ul className="space-y-2">{open.map((r) => <Item key={r.id} r={r} />)}</ul>}
          </Card>
          {done.length > 0 && (
            <Card title="Resueltos (últimos 7 días)">
              <ul className="space-y-2">{done.map((r) => <Item key={r.id} r={r} />)}</ul>
            </Card>
          )}
        </div>
        <AddBox onDone={refresh} />
      </div>
      {noting && <NoteModal r={noting} onClose={() => setNoting(null)} onDone={() => { setNoting(null); refresh(); }} />}
      {editing && <EditModal r={editing} onClose={() => setEditing(null)} onDone={() => { setEditing(null); refresh(); }} />}
    </div>
  );
}

function AddBox({ onDone }: { onDone: () => void }) {
  const toast = useToast();
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      const r = await api<{ created: number }>("/api/requests", { body: { text } });
      toast(r.created === 1 ? "Pendiente agregado" : `${r.created} pendientes agregados`);
      setText(""); onDone();
    } catch (e) { toast((e as Error).message, "bad"); }
    setBusy(false);
  };
  return (
    <Card title="Agregar pendientes">
      <Field label="Uno por renglón">
        <Textarea rows={4} value={text} onChange={(e) => setText(e.target.value)} maxLength={4000} placeholder={"Comprar más pan\nLlamar al proveedor de gaseosas"} />
      </Field>
      <Button className="mt-2 w-full" disabled={busy || !text.trim()} onClick={save}><Plus className="size-4" />Agregar</Button>
    </Card>
  );
}

function NoteModal({ r, onClose, onDone }: { r: StoreRequest; onClose: () => void; onDone: () => void }) {
  const toast = useToast();
  const [note, setNote] = useState(r.note ?? "");
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try { await api(`/api/requests/${r.id}`, { method: "PUT", body: { note } }); toast("Nota guardada"); onDone(); } catch (e) { toast((e as Error).message, "bad"); setBusy(false); }
  };
  return (
    <Modal open onClose={onClose} title={`Nota: ${r.text}`} footer={<Button className="w-full" disabled={busy} onClick={save}>Guardar nota</Button>}>
      <Field label="Observación" hint="La ve también quien lo pidió">
        <Textarea rows={3} value={note} onChange={(e) => setNote(e.target.value)} maxLength={500} placeholder="ej: el pan llega mañana a la mañana" autoFocus />
      </Field>
    </Modal>
  );
}

function EditModal({ r, onClose, onDone }: { r: StoreRequest; onClose: () => void; onDone: () => void }) {
  const toast = useToast();
  const [text, setText] = useState(r.text);
  const [busy, setBusy] = useState(false);
  const run = async (fn: () => Promise<unknown>, msg: string) => {
    setBusy(true);
    try { await fn(); toast(msg); onDone(); } catch (e) { toast((e as Error).message, "bad"); setBusy(false); }
  };
  return (
    <Modal open onClose={onClose} title="Editar pendiente"
      footer={<div className="flex gap-2">
        <Button variant="secondary" className="text-bad" disabled={busy} onClick={() => run(() => api(`/api/requests/${r.id}`, { method: "DELETE" }), "Pendiente borrado")}><Trash2 className="size-4" />Borrar</Button>
        <Button className="flex-1" disabled={busy || !text.trim()} onClick={() => run(() => api(`/api/requests/${r.id}`, { method: "PUT", body: { text } }), "Pendiente guardado")}>Guardar</Button>
      </div>}>
      <Field label="Pendiente"><Input value={text} onChange={(e) => setText(e.target.value)} maxLength={200} /></Field>
    </Modal>
  );
}
