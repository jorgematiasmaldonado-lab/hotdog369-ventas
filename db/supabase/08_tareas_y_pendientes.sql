-- =====================================================================
-- HOT DOG 369 · Actualización: TAREAS del turno y PENDIENTES del local.
--  · Tareas: el administrador las carga y al empleado le aparecen como ficha para tildar.
--  · Pendientes: el personal anota lo que falta (comprar pan, preparar mayonesa…)
--    y al administrador y al dueño les llega para tildar y anotar.
-- Para una base que YA está funcionando (después de 06 y 07).
-- Cómo usar: Supabase → SQL Editor → New query → pegar TODO → Run.
-- No borra ventas ni datos. Se puede ejecutar más de una vez.
-- =====================================================================

BEGIN;


-- Tareas que carga el administrador. Se asignan al turno cuando se abre.
--   shift_type_id NULL = el próximo turno que se abra (cualquiera); si no, solo ese tipo de turno
--   user_id NULL       = cualquier empleado; si no, solo cuando abre ese empleado
--   recurring          = se repite en cada turno que coincida; si no, se usa una sola vez (used_at)
CREATE TABLE IF NOT EXISTS task_defs (
  id            serial PRIMARY KEY,
  text          text NOT NULL,
  shift_type_id int REFERENCES shift_types(id) ON DELETE SET NULL,
  user_id       int REFERENCES users(id) ON DELETE SET NULL,
  recurring     boolean NOT NULL DEFAULT false,
  active        boolean NOT NULL DEFAULT true,
  used_at       timestamptz,
  created_by    int REFERENCES users(id),
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Tareas de cada turno (copia del texto: si después se edita la tarea, el turno conserva lo que tenía)
CREATE TABLE IF NOT EXISTS shift_tasks (
  id          serial PRIMARY KEY,
  shift_id    int NOT NULL REFERENCES shifts(id) ON DELETE CASCADE,
  task_def_id int REFERENCES task_defs(id) ON DELETE SET NULL,
  text        text NOT NULL,
  sort        int NOT NULL DEFAULT 0,
  done_at     timestamptz,
  done_by     int REFERENCES users(id)
);
CREATE INDEX IF NOT EXISTS shift_tasks_shift_idx ON shift_tasks (shift_id);

-- Observaciones del empleado sobre las tareas del turno
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS tasks_note text;

-- Pendientes del local: lo que pide el personal (comprar pan, preparar mayonesa…)
CREATE TABLE IF NOT EXISTS store_requests (
  id         serial PRIMARY KEY,
  text       text NOT NULL,
  created_by int REFERENCES users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  shift_id   int REFERENCES shifts(id) ON DELETE SET NULL,
  done_at    timestamptz,
  done_by    int REFERENCES users(id),
  note       text,
  note_by    int REFERENCES users(id),
  note_at    timestamptz,
  deleted    boolean NOT NULL DEFAULT false
);
CREATE INDEX IF NOT EXISTS store_requests_open_idx ON store_requests (created_at) WHERE NOT deleted;

ALTER TABLE task_defs ENABLE ROW LEVEL SECURITY;
ALTER TABLE shift_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE store_requests ENABLE ROW LEVEL SECURITY;

-- Permisos nuevos
UPDATE roles SET permissions = permissions || ARRAY['tareas.gestionar']::text[]
  WHERE key = 'admin' AND NOT ('tareas.gestionar' = ANY(permissions));
UPDATE roles SET permissions = permissions || ARRAY['pendientes.gestionar']::text[]
  WHERE key IN ('admin', 'dueno') AND NOT ('pendientes.gestionar' = ANY(permissions));
UPDATE roles SET permissions = permissions || ARRAY['pendientes.pedir']::text[]
  WHERE key IN ('admin', 'empleado') AND NOT ('pendientes.pedir' = ANY(permissions));

INSERT INTO schema_migrations (name) VALUES ('008_tareas.sql') ON CONFLICT (name) DO NOTHING;

COMMIT;

SELECT 'Actualización aplicada' AS resultado, (SELECT count(*) FROM schema_migrations) AS migraciones;
