"use client";
import { useEffect, useState } from "react";
import useSWR from "swr";
import { CheckSquare, Square, ClipboardList, Send, Trash2, MessageSquare } from "lucide-react";
import { useMe } from "@/components/me";
import { Button, Modal, Textarea, Badge, cx, useToast } from "@/components/ui";
import { api, fetcher } from "@/lib/client/fetcher";
import { fmtTime, fmtDateTime } from "@/lib/format";

export type Task = { id: number; text: string; done_at: string | null; done_by_name: string | null };
type TasksResp = { tasks: Task[]; note: string | null };

/** Ficha de tareas del turno: se tildan a medida que se hacen y abajo van las observaciones. */
export function TaskSheet({ shiftId, tasks, note, editable, onChange }: {
  shiftId: number; tasks: Task[]; note: string | null; editable: boolean; onChange?: (r: TasksResp) => void;
}) {
  const toast = useToast();
  const [busy, setBusy] = useState<number | null>(null);
  const [text, setText] = useState(note ?? "");
  const [saved, setSaved] = useState(note ?? "");
  useEffect(() => { setText(note ?? ""); setSaved(note ?? ""); }, [note]);
  const done = tasks.filter((t) => t.done_at).length;

  const toggle = async (t: Task) => {
    if (!editable || busy) return;
    setBusy(t.id);
    try {
      onChange?.(await api<TasksResp>(`/api/shifts/${shiftId}/tasks`, { method: "PATCH", body: { task_id: t.id, done: !t.done_at } }));
    } catch (e) { toast((e as Error).message, "bad"); }
    setBusy(null);
  };
  const saveNote = async () => {
    if (text.trim() === saved.trim()) return;
    try {
      const r = await api<TasksResp>(`/api/shifts/${shiftId}/tasks`, { method: "PATCH", body: { note: text } });
      setSaved(r.note ?? "");
      onChange?.(r);
      toast("Observaciones guardadas");
    } catch (e) { toast((e as Error).message, "bad"); }
  };

  return (
    <div>
      <div className="mb-2 flex items-center justify-between text-sm">
        <span className="font-semibold text-muted">Tocá cada tarea cuando la termines</span>
        <Badge tone={done === tasks.length ? "good" : "warn"}>{done}/{tasks.length}</Badge>
      </div>
      <ul className="space-y-1.5">
        {tasks.map((t) => (
          <li key={t.id}>
            <button type="button" disabled={!editable || busy === t.id} onClick={() => toggle(t)}
              className={cx("flex w-full items-start gap-3 rounded-xl border px-3 py-3 text-left transition",
                t.done_at ? "border-good/40 bg-good/10" : "border-border bg-surface-2 hover:border-primary",
                !editable && "cursor-default")}>
              {t.done_at ? <CheckSquare className="mt-0.5 size-5 shrink-0 text-good" /> : <Square className="mt-0.5 size-5 shrink-0 text-muted" />}
              <span className="min-w-0 flex-1">
                <span className={cx("block font-semibold", t.done_at && "text-muted line-through")}>{t.text}</span>
                {t.done_at && <span className="text-xs text-muted">Hecha {fmtTime(t.done_at)}{t.done_by_name ? ` · ${t.done_by_name}` : ""}</span>}
              </span>
            </button>
          </li>
        ))}
      </ul>
      <label className="mt-3 block">
        <span className="mb-1 block text-sm font-semibold">Observaciones {done < tasks.length && <span className="font-normal text-muted">(si alguna no se pudo hacer, contá por qué)</span>}</span>
        {editable ? (
          <>
            <Textarea rows={3} value={text} onChange={(e) => setText(e.target.value)} onBlur={saveNote} maxLength={1000}
              placeholder="ej: no llegué a limpiar la heladera porque hubo mucha gente" />
            {text.trim() !== saved.trim() && <Button size="sm" variant="secondary" className="mt-1" onClick={saveNote}>Guardar observaciones</Button>}
          </>
        ) : (
          <div className="rounded-xl bg-surface-2 px-3 py-2 text-sm">{note || <span className="text-muted">Sin observaciones</span>}</div>
        )}
      </label>
    </div>
  );
}

/** Botón "Tareas 2/5" de la pantalla de venta. La ficha se abre sola una vez al empezar el turno. */
export function TasksButton({ shiftId, tasks, note, onChange }: { shiftId: number; tasks: Task[] | null | undefined; note: string | null; onChange: () => void }) {
  const { can, me } = useMe();
  const [open, setOpen] = useState(false);
  const [local, setLocal] = useState<TasksResp | null>(null);
  const list = local?.tasks ?? tasks ?? [];
  const n = local ? local.note : note;
  useEffect(() => setLocal(null), [tasks, note]);
  useEffect(() => {
    if (!tasks?.length) return;
    const key = "hd369_tasks_seen_" + shiftId;
    try {
      if (localStorage.getItem(key) !== "1") {
        setOpen(true);
        localStorage.setItem(key, "1");
      }
    } catch {}
  }, [shiftId, tasks?.length]);
  const canAsk = !!me?.tasks_ok && can("pendientes.pedir");
  if (!tasks) return null;
  if (!tasks.length && !canAsk) return null;
  const done = list.filter((t) => t.done_at).length;
  const close = () => { setOpen(false); if (local) onChange(); };
  return (
    <>
      <button onClick={() => setOpen(true)}
        className={cx("flex items-center gap-1 rounded-lg px-2.5 py-1 font-semibold",
          list.length && done < list.length ? "bg-brand-yellow text-brand-black" : "bg-white/10 hover:bg-white/20")}>
        <ClipboardList className="size-4" />{list.length ? <>Tareas {done}/{list.length}</> : "Pendientes"}
      </button>
      <Modal open={open} onClose={close} title={list.length ? "Tareas del turno" : "Pendientes del local"}
        footer={<Button onClick={close}>Seguir vendiendo</Button>}>
        {/* text-text: el botón está dentro del encabezado oscuro de la pantalla de venta */}
        <div className="text-left text-base font-normal text-text">
          {list.length > 0 && <TaskSheet shiftId={shiftId} tasks={list} note={n} editable onChange={setLocal} />}
          {canAsk && <div className={cx(list.length > 0 && "mt-5 border-t border-border pt-4")}><RequestBox /></div>}
        </div>
      </Modal>
    </>
  );
}

export type StoreRequest = {
  id: number; text: string; created_at: string; created_by: number; created_by_name: string | null;
  done_at: string | null; done_by_name: string | null; note: string | null; note_by_name: string | null; note_at: string | null;
};

/** Para el personal: anotar lo que hace falta en el local (un renglón por pendiente) y ver cómo va lo pedido. */
export function RequestBox({ showList = true }: { showList?: boolean }) {
  const toast = useToast();
  const { me } = useMe();
  const { data, mutate } = useSWR<{ items: StoreRequest[]; can_manage: boolean }>(showList ? "/api/requests" : null, fetcher, { refreshInterval: 60000 });
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const send = async () => {
    if (!text.trim()) return;
    setBusy(true);
    try {
      const r = await api<{ created: number }>("/api/requests", { method: "POST", body: { text } });
      setText("");
      toast(r.created === 1 ? "Pendiente enviado" : `${r.created} pendientes enviados`);
      mutate();
    } catch (e) { toast((e as Error).message, "bad"); }
    setBusy(false);
  };
  const remove = async (r: StoreRequest) => {
    try { await api(`/api/requests/${r.id}`, { method: "DELETE" }); mutate(); } catch (e) { toast((e as Error).message, "bad"); }
  };
  const mine = (data?.items ?? []).filter((r) => r.created_by === me?.user.id);
  return (
    <div>
      <div className="mb-1 text-sm font-bold">¿Falta algo en el local?</div>
      <p className="mb-2 text-xs text-muted">Escribí un pendiente por renglón (ej: comprar pan, preparar mayonesa, faltan servilletas). Le llega al administrador y al dueño.</p>
      <Textarea rows={3} value={text} onChange={(e) => setText(e.target.value)} maxLength={4000} placeholder={"Comprar más pan\nPreparar mayonesa\nFaltan servilletas"} />
      <Button className="mt-2 w-full" disabled={busy || !text.trim()} onClick={send}><Send className="size-4" />Enviar</Button>
      {showList && mine.length > 0 && (
        <div className="mt-4">
          <div className="mb-1 text-xs font-bold uppercase tracking-wide text-muted">Lo que pediste</div>
          <ul className="space-y-1.5">
            {mine.map((r) => (
              <li key={r.id} className={cx("rounded-xl border px-3 py-2 text-sm", r.done_at ? "border-good/40 bg-good/10" : "border-border bg-surface-2")}>
                <div className="flex items-start gap-2">
                  {r.done_at ? <CheckSquare className="mt-0.5 size-4 shrink-0 text-good" /> : <Square className="mt-0.5 size-4 shrink-0 text-muted" />}
                  <div className="min-w-0 flex-1">
                    <div className="font-semibold">{r.text}</div>
                    <div className="text-xs text-muted">
                      {fmtDateTime(r.created_at)} · {r.done_at ? `Resuelto ${fmtDateTime(r.done_at)}${r.done_by_name ? ` por ${r.done_by_name}` : ""}` : "Pendiente"}
                    </div>
                    {r.note && <div className="mt-1 flex items-start gap-1 text-xs"><MessageSquare className="mt-0.5 size-3 shrink-0" /><span><b>{r.note_by_name ?? "Nota"}:</b> {r.note}</span></div>}
                  </div>
                  {!r.done_at && <button onClick={() => remove(r)} className="p-1 text-muted hover:text-bad" aria-label="Borrar"><Trash2 className="size-4" /></button>}
                </div>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}
