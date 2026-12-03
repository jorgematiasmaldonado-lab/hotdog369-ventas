-- =====================================================================
-- HOT DOG 369 · Base de datos completa (estructura + datos iniciales)
-- Para un proyecto NUEVO y vacío. Supabase → SQL Editor → pegar TODO → Run.
-- Crea todas las tablas (ventas, stock, horas…), activa la seguridad (RLS) y
-- carga productos, medios de pago, roles, usuarios iniciales y los artículos del control de stock
-- (incluye tareas del turno y pendientes del local):
--   admin / PIN 3690 · empleado / PIN 1111 · dueno / PIN 2222
-- (cambiar los PIN desde Administración → Usuarios)
-- =====================================================================

BEGIN;

-- ---------- Estructura ----------
-- HOT DOG 369 · Esquema inicial
-- Montos en pesos enteros (numeric(12,2) para permitir centavos si algún día hiciera falta)

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE branches (
  id          serial PRIMARY KEY,
  name        text NOT NULL,
  active      boolean NOT NULL DEFAULT true,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE roles (
  id          serial PRIMARY KEY,
  key         text NOT NULL UNIQUE,
  name        text NOT NULL,
  description text,
  permissions text[] NOT NULL DEFAULT '{}',
  is_system   boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE users (
  id              serial PRIMARY KEY,
  name            text NOT NULL,
  username        text NOT NULL UNIQUE,
  pin_hash        text NOT NULL,
  role_id         int NOT NULL REFERENCES roles(id),
  branch_id       int REFERENCES branches(id),
  active          boolean NOT NULL DEFAULT true,
  failed_attempts int NOT NULL DEFAULT 0,
  locked_until    timestamptz,
  session_version int NOT NULL DEFAULT 1,
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE shift_types (
  id      serial PRIMARY KEY,
  name    text NOT NULL,
  sort    int NOT NULL DEFAULT 0,
  active  boolean NOT NULL DEFAULT true
);

CREATE TABLE shifts (
  id             serial PRIMARY KEY,
  branch_id      int NOT NULL REFERENCES branches(id),
  user_id        int NOT NULL REFERENCES users(id),
  shift_type_id  int REFERENCES shift_types(id),
  status         text NOT NULL DEFAULT 'abierto' CHECK (status IN ('abierto','cerrado')),
  opened_at      timestamptz NOT NULL DEFAULT now(),
  closed_at      timestamptz,
  opening_cash   numeric(12,2) NOT NULL DEFAULT 0,
  expected_cash  numeric(12,2),
  counted_cash   numeric(12,2),
  difference     numeric(12,2),
  notes          text
);
CREATE UNIQUE INDEX shifts_one_open_per_user ON shifts(user_id) WHERE status = 'abierto';

CREATE TABLE categories (
  id      serial PRIMARY KEY,
  name    text NOT NULL,
  color   text NOT NULL DEFAULT '#D71B22',
  sort    int NOT NULL DEFAULT 0,
  active  boolean NOT NULL DEFAULT true
);

CREATE TABLE products (
  id           serial PRIMARY KEY,
  category_id  int NOT NULL REFERENCES categories(id),
  name         text NOT NULL,
  price        numeric(12,2) NOT NULL CHECK (price >= 0),
  color        text,
  sort         int NOT NULL DEFAULT 0,
  active       boolean NOT NULL DEFAULT true,
  is_combo     boolean NOT NULL DEFAULT false,
  created_at   timestamptz NOT NULL DEFAULT now()
);

-- Componentes de un combo/promo (preparado para el futuro módulo de stock)
CREATE TABLE combo_items (
  combo_id    int NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  product_id  int NOT NULL REFERENCES products(id),
  qty         int NOT NULL DEFAULT 1,
  PRIMARY KEY (combo_id, product_id)
);

CREATE TABLE product_price_history (
  id          serial PRIMARY KEY,
  product_id  int NOT NULL REFERENCES products(id),
  old_price   numeric(12,2),
  new_price   numeric(12,2) NOT NULL,
  changed_by  int REFERENCES users(id),
  changed_at  timestamptz NOT NULL DEFAULT now()
);

-- kind: efectivo | transferencia | otro | fiado
CREATE TABLE payment_methods (
  id      serial PRIMARY KEY,
  name    text NOT NULL,
  kind    text NOT NULL DEFAULT 'otro' CHECK (kind IN ('efectivo','transferencia','otro','fiado')),
  color   text NOT NULL DEFAULT '#64748B',
  sort    int NOT NULL DEFAULT 0,
  active  boolean NOT NULL DEFAULT true
);

CREATE TABLE customers (
  id          serial PRIMARY KEY,
  name        text NOT NULL,
  phone       text,
  notes       text,
  active      boolean NOT NULL DEFAULT true,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE void_reasons (
  id      serial PRIMARY KEY,
  label   text NOT NULL,
  sort    int NOT NULL DEFAULT 0,
  active  boolean NOT NULL DEFAULT true
);

CREATE TABLE sales (
  id             uuid PRIMARY KEY,            -- generado en el dispositivo (permite modo sin conexión sin duplicados)
  number         bigserial UNIQUE,
  branch_id      int NOT NULL REFERENCES branches(id),
  shift_id       int REFERENCES shifts(id),
  user_id        int NOT NULL REFERENCES users(id),
  customer_id    int REFERENCES customers(id),
  created_at     timestamptz NOT NULL DEFAULT now(),
  total          numeric(12,2) NOT NULL,
  cash_received  numeric(12,2),
  change_given   numeric(12,2),
  status         text NOT NULL DEFAULT 'confirmada' CHECK (status IN ('confirmada','anulada')),
  void_reason    text,
  voided_by      int REFERENCES users(id),
  voided_at      timestamptz,
  edited_at      timestamptz,
  edited_by      int REFERENCES users(id),
  offline        boolean NOT NULL DEFAULT false
);
CREATE INDEX sales_created_at_idx ON sales(created_at);
CREATE INDEX sales_shift_idx ON sales(shift_id);

CREATE TABLE sale_items (
  id            serial PRIMARY KEY,
  sale_id       uuid NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
  product_id    int REFERENCES products(id),
  product_name  text NOT NULL,
  category_name text,
  unit_price    numeric(12,2) NOT NULL,
  qty           int NOT NULL CHECK (qty > 0),
  subtotal      numeric(12,2) NOT NULL
);
CREATE INDEX sale_items_sale_idx ON sale_items(sale_id);

CREATE TABLE sale_payments (
  id                 serial PRIMARY KEY,
  sale_id            uuid NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
  payment_method_id  int NOT NULL REFERENCES payment_methods(id),
  amount             numeric(12,2) NOT NULL CHECK (amount > 0)
);
CREATE INDEX sale_payments_sale_idx ON sale_payments(sale_id);

-- Cuenta corriente (fiados). cargo suma deuda; pago y anulacion la restan.
CREATE TABLE customer_movements (
  id                 serial PRIMARY KEY,
  customer_id        int NOT NULL REFERENCES customers(id),
  sale_id            uuid REFERENCES sales(id),
  shift_id           int REFERENCES shifts(id),
  type               text NOT NULL CHECK (type IN ('cargo','pago','anulacion','ajuste')),
  amount             numeric(12,2) NOT NULL CHECK (amount > 0),
  payment_method_id  int REFERENCES payment_methods(id),
  user_id            int REFERENCES users(id),
  notes              text,
  created_at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX customer_movements_customer_idx ON customer_movements(customer_id);

CREATE TABLE expense_categories (
  id      serial PRIMARY KEY,
  name    text NOT NULL,
  sort    int NOT NULL DEFAULT 0,
  active  boolean NOT NULL DEFAULT true
);

CREATE TABLE expenses (
  id                 serial PRIMARY KEY,
  branch_id          int NOT NULL REFERENCES branches(id),
  date               date NOT NULL,
  supplier           text,
  category_id        int REFERENCES expense_categories(id),
  amount             numeric(12,2) NOT NULL CHECK (amount > 0),
  payment_method_id  int REFERENCES payment_methods(id),
  notes              text,
  receipt_image      text,               -- imagen comprimida (data URL)
  user_id            int REFERENCES users(id),
  created_at         timestamptz NOT NULL DEFAULT now(),
  deleted_at         timestamptz
);

CREATE TABLE cash_movements (
  id          serial PRIMARY KEY,
  branch_id   int NOT NULL REFERENCES branches(id),
  shift_id    int REFERENCES shifts(id),
  type        text NOT NULL CHECK (type IN ('ingreso','retiro')),
  amount      numeric(12,2) NOT NULL CHECK (amount > 0),
  reason      text NOT NULL,
  user_id     int REFERENCES users(id),
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE modules (
  key          text PRIMARY KEY,
  name         text NOT NULL,
  description  text,
  enabled      boolean NOT NULL DEFAULT false,
  available    boolean NOT NULL DEFAULT true,   -- false = "próximamente"
  config       jsonb NOT NULL DEFAULT '{}',
  sort         int NOT NULL DEFAULT 0
);

CREATE TABLE settings (
  key    text PRIMARY KEY,
  value  jsonb NOT NULL
);

CREATE TABLE audit_log (
  id          bigserial PRIMARY KEY,
  at          timestamptz NOT NULL DEFAULT now(),
  user_id     int REFERENCES users(id),
  action      text NOT NULL,
  entity      text NOT NULL,
  entity_id   text,
  before      jsonb,
  after       jsonb,
  notes       text
);
CREATE INDEX audit_log_at_idx ON audit_log(at DESC);

CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now());

-- ---------- Seguridad (RLS) ----------
-- Seguridad para Supabase (y cualquier Postgres): activa Row Level Security en todas
-- las tablas del esquema public, sin políticas. Así la Data API de Supabase (roles anon /
-- authenticated) no puede leer ni modificar nada. La app se conecta como dueña de las
-- tablas, que no está alcanzada por RLS, por lo que sigue funcionando igual.
DO $$
DECLARE t record;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t.tablename);
  END LOOP;
END $$;

-- ---------- Stock, horas y respaldos ----------
-- HOT DOG 369 · Stock, control de stock al abrir turno, horas del personal y respaldos.
-- Idempotente: se puede ejecutar más de una vez sin romper nada.

-- ---------- Stock ----------
CREATE TABLE IF NOT EXISTS stock_items (
  id              serial PRIMARY KEY,
  name            text NOT NULL,
  unit            text NOT NULL DEFAULT 'u',
  quantity        numeric(12,3) NOT NULL DEFAULT 0,
  min_quantity    numeric(12,3) NOT NULL DEFAULT 0,      -- alerta de stock bajo
  cost            numeric(12,2),                          -- último costo unitario
  count_on_shift  boolean NOT NULL DEFAULT true,          -- se cuenta al abrir turno
  sort            int NOT NULL DEFAULT 0,
  active          boolean NOT NULL DEFAULT true,
  created_at      timestamptz NOT NULL DEFAULT now()
);

-- Qué artículos descuenta cada producto al venderse ("receta")
CREATE TABLE IF NOT EXISTS product_components (
  product_id     int NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  stock_item_id  int NOT NULL REFERENCES stock_items(id) ON DELETE CASCADE,
  qty            numeric(12,3) NOT NULL CHECK (qty > 0),
  PRIMARY KEY (product_id, stock_item_id)
);

CREATE TABLE IF NOT EXISTS stock_counts (
  id           serial PRIMARY KEY,
  shift_id     int REFERENCES shifts(id),
  user_id      int REFERENCES users(id),
  notes        text,
  items_count  int NOT NULL DEFAULT 0,
  differences  int NOT NULL DEFAULT 0,
  created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS stock_count_lines (
  count_id       int NOT NULL REFERENCES stock_counts(id) ON DELETE CASCADE,
  stock_item_id  int NOT NULL REFERENCES stock_items(id),
  expected       numeric(12,3) NOT NULL,
  counted        numeric(12,3) NOT NULL,
  difference     numeric(12,3) NOT NULL,
  PRIMARY KEY (count_id, stock_item_id)
);

-- Cada cambio de stock queda registrado (qty con signo: + entra, − sale)
CREATE TABLE IF NOT EXISTS stock_movements (
  id             bigserial PRIMARY KEY,
  stock_item_id  int NOT NULL REFERENCES stock_items(id) ON DELETE CASCADE,
  type           text NOT NULL CHECK (type IN ('ingreso','venta','anulacion','edicion','ajuste','control')),
  qty            numeric(12,3) NOT NULL,
  balance_after  numeric(12,3) NOT NULL,
  sale_id        uuid REFERENCES sales(id) ON DELETE SET NULL,
  count_id       int REFERENCES stock_counts(id) ON DELETE SET NULL,
  unit_cost      numeric(12,2),
  supplier       text,
  notes          text,
  user_id        int REFERENCES users(id),
  created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS stock_movements_item_idx ON stock_movements(stock_item_id, created_at DESC);
CREATE INDEX IF NOT EXISTS stock_movements_sale_idx ON stock_movements(sale_id);

-- ---------- Horas del personal ----------
CREATE TABLE IF NOT EXISTS time_entries (
  id          serial PRIMARY KEY,
  user_id     int NOT NULL REFERENCES users(id),
  clock_in    timestamptz NOT NULL,
  clock_out   timestamptz,
  shift_id    int REFERENCES shifts(id) ON DELETE SET NULL,
  source      text NOT NULL DEFAULT 'fichada' CHECK (source IN ('fichada','turno','manual')),
  notes       text,
  created_by  int REFERENCES users(id),
  edited_by   int REFERENCES users(id),
  created_at  timestamptz NOT NULL DEFAULT now(),
  CHECK (clock_out IS NULL OR clock_out > clock_in)
);
CREATE UNIQUE INDEX IF NOT EXISTS time_entries_one_open ON time_entries(user_id) WHERE clock_out IS NULL;
CREATE INDEX IF NOT EXISTS time_entries_user_idx ON time_entries(user_id, clock_in DESC);

CREATE TABLE IF NOT EXISTS time_off (
  id          serial PRIMARY KEY,
  user_id     int NOT NULL REFERENCES users(id),
  date        date NOT NULL,
  type        text NOT NULL CHECK (type IN ('franco','vacaciones','enfermedad','falta','licencia','otro')),
  notes       text,
  created_by  int REFERENCES users(id),
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, date)
);

-- ---------- Módulos y configuración ----------
UPDATE modules SET available = true, enabled = true,
  description = 'Artículos de stock, ingresos de mercadería y descuento automático al vender.'
  WHERE key = 'stock';
INSERT INTO modules (key, name, description, enabled, available, sort) VALUES
  ('personal', 'Horas del personal', 'Fichadas de entrada y salida, francos, vacaciones y faltas.', true, true, 5)
  ON CONFLICT (key) DO NOTHING;

INSERT INTO settings (key, value) VALUES
  ('stock_control_on_open', '"obligatorio"'),
  ('backup_reminder_days', '3')
  ON CONFLICT (key) DO NOTHING;

-- ---------- Permisos nuevos por rol ----------
UPDATE roles SET permissions = ARRAY(SELECT DISTINCT unnest(permissions || ARRAY[
  'stock.ver','stock.gestionar','stock.contar','horas.fichar','horas.ver','horas.gestionar','respaldo.gestionar']))
  WHERE key = 'admin';
UPDATE roles SET permissions = ARRAY(SELECT DISTINCT unnest(permissions || ARRAY['stock.contar','horas.fichar']))
  WHERE key = 'empleado';
UPDATE roles SET permissions = ARRAY(SELECT DISTINCT unnest(permissions || ARRAY['stock.ver','horas.ver']))
  WHERE key = 'dueno';

-- ---------- Seguridad: RLS en las tablas nuevas ----------
DO $$
DECLARE t record;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND NOT rowsecurity LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t.tablename);
  END LOOP;
END $$;

-- ---------- Avisos en el celular ----------
-- HOT DOG 369 · Notificaciones en el celular (Web Push) para avisos de stock bajo.
-- Idempotente.
CREATE TABLE IF NOT EXISTS push_subscriptions (
  id          serial PRIMARY KEY,
  user_id     int NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  endpoint    text NOT NULL UNIQUE,
  p256dh      text NOT NULL,
  auth        text NOT NULL,
  user_agent  text,
  created_at  timestamptz NOT NULL DEFAULT now(),
  last_ok_at  timestamptz
);
CREATE INDEX IF NOT EXISTS push_subscriptions_user_idx ON push_subscriptions(user_id);

DO $$
DECLARE t record;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND NOT rowsecurity LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t.tablename);
  END LOOP;
END $$;


-- ---------- Caja inicial, cierre a ciegas, conteo por paquetes y valor hora ----------
-- HOT DOG 369 · Conteo por paquetes, caja inicial del administrador, cierre a ciegas y valor hora.
-- Idempotente: se puede ejecutar más de una vez.

-- ---------- Stock: unidades por paquete y detalle del conteo ----------
ALTER TABLE stock_items ADD COLUMN IF NOT EXISTS units_per_pack int CHECK (units_per_pack IS NULL OR units_per_pack > 0);
ALTER TABLE stock_count_lines ADD COLUMN IF NOT EXISTS packs numeric(12,3);
ALTER TABLE stock_count_lines ADD COLUMN IF NOT EXISTS loose numeric(12,3);
ALTER TABLE stock_count_lines ADD COLUMN IF NOT EXISTS units_per_pack int;

-- Artículos del control al abrir turno (se crean solo si no existen)
INSERT INTO stock_items (name, unit, units_per_pack, count_on_shift, sort)
  SELECT 'Salchicha Paty', 'u', 18, true, 1 WHERE NOT EXISTS (SELECT 1 FROM stock_items WHERE lower(name) = 'salchicha paty');
INSERT INTO stock_items (name, unit, units_per_pack, count_on_shift, sort)
  SELECT 'Salchicha Alemana', 'u', 4, true, 2 WHERE NOT EXISTS (SELECT 1 FROM stock_items WHERE lower(name) = 'salchicha alemana');
INSERT INTO stock_items (name, unit, units_per_pack, count_on_shift, sort)
  SELECT 'Pan de pancho', 'u', NULL, true, 3 WHERE NOT EXISTS (SELECT 1 FROM stock_items WHERE lower(name) = 'pan de pancho');
-- Solo esos tres se cuentan al abrir el turno (el administrador lo puede cambiar)
UPDATE stock_items SET count_on_shift = (lower(name) IN ('salchicha paty', 'salchicha alemana', 'pan de pancho'));

-- ---------- Turnos: caja inicial del administrador y cierre a ciegas ----------
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS opening_pending boolean NOT NULL DEFAULT false;   -- el admin todavía no cargó la caja inicial
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS opening_confirmed boolean;                        -- el empleado confirmó el monto
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS opening_note text;                                -- observación del empleado al abrir
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS declared jsonb;                                   -- lo que declaró el empleado por medio de pago
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS expected jsonb;                                   -- lo que debería haber por medio de pago
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS declared_total numeric(12,2);
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS expected_total numeric(12,2);

-- ---------- Horas: valor hora ----------
ALTER TABLE users ADD COLUMN IF NOT EXISTS hourly_rate numeric(12,2) CHECK (hourly_rate IS NULL OR hourly_rate >= 0);
ALTER TABLE time_entries ADD COLUMN IF NOT EXISTS hourly_rate numeric(12,2);                  -- valor vigente al fichar

-- ---------- Horario de turnos y avisos ----------
-- HOT DOG 369 · Horario de cada turno, aviso de apertura tarde y aviso de turno sin abrir.
-- Idempotente: se puede ejecutar más de una vez.

-- Horario de inicio y días en que se abre cada turno (0 = domingo … 6 = sábado)
ALTER TABLE shift_types ADD COLUMN IF NOT EXISTS start_time time;
ALTER TABLE shift_types ADD COLUMN IF NOT EXISTS days text NOT NULL DEFAULT '0123456';

-- Apertura tarde: minutos de demora, hora en que dijo haber llegado y motivo
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS late_minutes int;
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS arrived_at timestamptz;
ALTER TABLE shifts ADD COLUMN IF NOT EXISTS late_reason text;

-- Avisos de "turno sin abrir" ya enviados (uno por turno y día)
CREATE TABLE IF NOT EXISTS shift_alerts (
  shift_type_id int NOT NULL REFERENCES shift_types(id) ON DELETE CASCADE,
  day           date NOT NULL,
  sent_at       timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (shift_type_id, day)
);
ALTER TABLE shift_alerts ENABLE ROW LEVEL SECURITY;

-- Configuración: tolerancia para abrir tarde, minutos para avisar y clave del control automático
INSERT INTO settings (key, value) VALUES ('late_tolerance_min', '15') ON CONFLICT (key) DO NOTHING;
INSERT INTO settings (key, value) VALUES ('unopened_alert_min', '30') ON CONFLICT (key) DO NOTHING;
INSERT INTO settings (key, value)
  VALUES ('cron_secret', to_jsonb(md5(random()::text || clock_timestamp()::text) || md5(random()::text)))
  ON CONFLICT (key) DO NOTHING;

-- ---------- Recargo por medio de pago ----------
-- HOT DOG 369 · Recargo por medio de pago (comisión de QR, débito, crédito).
-- El monto del pago (amount) es la parte del precio; el recargo se guarda aparte.
-- Idempotente: se puede ejecutar más de una vez.
ALTER TABLE payment_methods ADD COLUMN IF NOT EXISTS surcharge_pct numeric(5,2) NOT NULL DEFAULT 0
  CHECK (surcharge_pct >= 0 AND surcharge_pct < 50);
ALTER TABLE sale_payments ADD COLUMN IF NOT EXISTS surcharge numeric(12,2) NOT NULL DEFAULT 0;
ALTER TABLE sales ADD COLUMN IF NOT EXISTS surcharge_total numeric(12,2) NOT NULL DEFAULT 0;
ALTER TABLE customer_movements ADD COLUMN IF NOT EXISTS surcharge numeric(12,2) NOT NULL DEFAULT 0;

-- ---------- Tareas del turno y pendientes del local ----------
-- HOT DOG 369 · Tareas del turno (las pone el administrador) y pendientes del local (los pide el personal).
-- Idempotente: se puede ejecutar más de una vez.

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

-- ---------- Datos iniciales ----------

INSERT INTO public.branches (id, name, active, created_at) VALUES (1, 'HOT DOG 369 - Local principal', true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;

INSERT INTO public.roles (id, key, name, description, permissions, is_system, created_at) VALUES (1, 'admin', 'Administrador', 'Acceso total: edita, configura, reportes, gastos y caja.', '{ventas.crear,ventas.anular,ventas.ver_todas,ventas.editar,turnos.operar,turnos.ver_todos,fiados.gestionar,fiados.ver,caja.gestionar,gastos.gestionar,gastos.ver,dashboard.ver,reportes.ver,productos.gestionar,usuarios.gestionar,config.gestionar,auditoria.ver,stock.ver,stock.gestionar,stock.contar,horas.fichar,horas.ver,horas.gestionar,respaldo.gestionar,tareas.gestionar,pendientes.pedir,pendientes.gestionar}', true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.roles (id, key, name, description, permissions, is_system, created_at) VALUES (2, 'empleado', 'Empleado', 'Registra ventas, fiados y puede anular sus ventas indicando el motivo.', '{ventas.crear,ventas.anular,turnos.operar,fiados.gestionar,fiados.ver,stock.contar,horas.fichar,pendientes.pedir}', true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.roles (id, key, name, description, permissions, is_system, created_at) VALUES (3, 'dueno', 'Dueño (solo lectura)', 'Ve ventas, reportes y movimientos. Solo puede tildar y anotar los pendientes del local.', '{ventas.ver_todas,turnos.ver_todos,fiados.ver,gastos.ver,dashboard.ver,reportes.ver,auditoria.ver,stock.ver,horas.ver,pendientes.gestionar}', true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;

INSERT INTO public.users (id, name, username, pin_hash, role_id, branch_id, active, failed_attempts, locked_until, session_version, created_at, hourly_rate) VALUES (1, 'Administrador', 'admin', '$2b$10$wpFo.TU4obqlqfWDnkBIWeRssD0123NvsCReXOevCY.qLZPQBzOk.', 1, 1, true, 0, NULL, 1, '2026-11-25 15:52:15.551099+00', NULL) ON CONFLICT DO NOTHING;
INSERT INTO public.users (id, name, username, pin_hash, role_id, branch_id, active, failed_attempts, locked_until, session_version, created_at, hourly_rate) VALUES (2, 'Empleado de prueba', 'empleado', '$2b$10$bTJPE4fgPkGtBNh0SiSqg.UsN9mk3ZN7BEbUOkMiRRbDp9Pbnc7nC', 2, 1, true, 0, NULL, 1, '2026-11-25 15:52:15.551099+00', NULL) ON CONFLICT DO NOTHING;
INSERT INTO public.users (id, name, username, pin_hash, role_id, branch_id, active, failed_attempts, locked_until, session_version, created_at, hourly_rate) VALUES (3, 'Dueño', 'dueno', '$2b$10$DvA/3epR1pD/2D9dB0Xv6.lTZSaALyX64GBo5ket41yfijZw4b6H2', 3, 1, true, 0, NULL, 1, '2026-11-25 15:52:15.551099+00', NULL) ON CONFLICT DO NOTHING;

INSERT INTO public.shift_types (id, name, sort, active, start_time, days) VALUES (1, 'Mañana', 1, true, NULL, '0123456') ON CONFLICT DO NOTHING;
INSERT INTO public.shift_types (id, name, sort, active, start_time, days) VALUES (2, 'Tarde', 2, true, NULL, '0123456') ON CONFLICT DO NOTHING;
INSERT INTO public.shift_types (id, name, sort, active, start_time, days) VALUES (3, 'Noche', 3, true, NULL, '0123456') ON CONFLICT DO NOTHING;

INSERT INTO public.categories (id, name, color, sort, active) VALUES (1, 'Panchería', '#D71B22', 1, true) ON CONFLICT DO NOTHING;
INSERT INTO public.categories (id, name, color, sort, active) VALUES (2, 'Cafetería', '#8B5A2B', 2, true) ON CONFLICT DO NOTHING;

INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (1, 1, 'Pancho clásico', 5000.00, '#D71B22', 1, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (2, 1, 'Promo pancho + Coca 237 ml', 6800.00, '#D71B22', 2, true, true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (3, 1, 'Promo pancho + jugo chico', 6000.00, '#D71B22', 3, true, true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (4, 1, 'Pancho vegano', 8000.00, '#151A1D', 4, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (5, 1, 'Pancho alemán', 8000.00, '#D71B22', 5, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (6, 1, 'Tostado', 8000.00, '#151A1D', 6, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (7, 1, 'Postres', 4500.00, '#D71B22', 7, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (8, 1, 'Bebida 350 cc', 2100.00, '#151A1D', 8, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (9, 1, 'Coca 500 cc', 2500.00, '#D71B22', 9, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (10, 1, 'Agua 500 cc', 2500.00, '#151A1D', 10, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (11, 1, 'Latas', 2300.00, '#D71B22', 11, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (12, 1, 'Agua saborizada', 2500.00, '#151A1D', 12, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (13, 1, 'Coca 237 ml', 1800.00, '#D71B22', 13, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (14, 2, 'Café solo', 2500.00, '#8B5A2B', 1, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (15, 2, 'Café + 2 criollos', 4000.00, '#151A1D', 2, true, true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (16, 2, 'Café + medialuna', 3500.00, '#8B5A2B', 3, true, true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (17, 2, 'Café + medialuna + criollo', 4000.00, '#151A1D', 4, true, true, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (18, 2, 'Medialuna sola', 1000.00, '#8B5A2B', 5, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (19, 2, 'Criollo solo', 800.00, '#151A1D', 6, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (20, 2, 'Dulce solo', 500.00, '#8B5A2B', 7, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (21, 2, 'Manteca sola', 500.00, '#151A1D', 8, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (22, 2, 'Queso crema', 500.00, '#8B5A2B', 9, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (23, 2, 'Mermelada', 400.00, '#151A1D', 10, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (24, 2, 'Rockstar', 2500.00, '#8B5A2B', 11, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (25, 2, 'Powerade', 3000.00, '#151A1D', 12, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (26, 2, 'Monster', 4000.00, '#8B5A2B', 13, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (27, 2, 'Papas Lays', 4500.00, '#151A1D', 14, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (28, 2, 'Doritos', 4500.00, '#8B5A2B', 15, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (29, 2, 'Tostitos chicos', 4500.00, '#151A1D', 16, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (30, 2, 'Tostito grande', 6000.00, '#8B5A2B', 17, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (31, 2, 'Tortuguita de ternera', 6000.00, '#151A1D', 18, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (32, 2, 'Tortuguita de jamón y queso', 5000.00, '#8B5A2B', 19, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (33, 2, 'Alfajores premium', 3000.00, '#151A1D', 20, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (34, 2, 'Ramen', 4000.00, '#8B5A2B', 21, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;
INSERT INTO public.products (id, category_id, name, price, color, sort, active, is_combo, created_at) VALUES (35, 2, 'Pizzetas', 4500.00, '#151A1D', 22, true, false, '2026-11-25 15:52:15.551099+00') ON CONFLICT DO NOTHING;

INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (1, 'Efectivo', 'efectivo', '#16A34A', 1, true, 0.00) ON CONFLICT DO NOTHING;
INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (2, 'Transferencia', 'transferencia', '#2563EB', 2, true, 0.00) ON CONFLICT DO NOTHING;
INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (3, 'Mercado Pago / QR', 'otro', '#0EA5E9', 3, true, 0.00) ON CONFLICT DO NOTHING;
INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (4, 'Débito', 'otro', '#7C3AED', 4, true, 0.00) ON CONFLICT DO NOTHING;
INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (5, 'Crédito', 'otro', '#DB2777', 5, true, 0.00) ON CONFLICT DO NOTHING;
INSERT INTO public.payment_methods (id, name, kind, color, sort, active, surcharge_pct) VALUES (6, 'Fiado', 'fiado', '#F59E0B', 6, true, 0.00) ON CONFLICT DO NOTHING;

INSERT INTO public.expense_categories (id, name, sort, active) VALUES (1, 'Mercadería', 1, true) ON CONFLICT DO NOTHING;
INSERT INTO public.expense_categories (id, name, sort, active) VALUES (2, 'Bebidas', 2, true) ON CONFLICT DO NOTHING;
INSERT INTO public.expense_categories (id, name, sort, active) VALUES (3, 'Descartables', 3, true) ON CONFLICT DO NOTHING;
INSERT INTO public.expense_categories (id, name, sort, active) VALUES (4, 'Servicios', 4, true) ON CONFLICT DO NOTHING;
INSERT INTO public.expense_categories (id, name, sort, active) VALUES (5, 'Sueldos', 5, true) ON CONFLICT DO NOTHING;
INSERT INTO public.expense_categories (id, name, sort, active) VALUES (6, 'Otros', 6, true) ON CONFLICT DO NOTHING;

INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('personal', 'Horas del personal', 'Fichadas de entrada y salida, francos, vacaciones y faltas.', true, true, '{}', 5) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('fiados', 'Fiados / cuentas corrientes', 'Ventas a cuenta de clientes y cobro de deudas.', true, true, '{}', 1) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('gastos', 'Gastos y compras', 'Registro de compras de mercadería y otros gastos.', true, true, '{}', 2) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('caja', 'Movimientos de caja', 'Ingresos y retiros manuales de efectivo.', true, true, '{}', 3) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('sin_conexion', 'Modo sin conexión', 'Guarda las ventas si se corta internet y las sincroniza después.', true, true, '{}', 4) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('stock', 'Control de stock', 'Artículos de stock, ingresos de mercadería y descuento automático al vender.', true, true, '{}', 10) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('promos_horario', 'Promos por día y horario', 'Descuentos automáticos (ej. happy hour).', false, false, '{}', 11) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('delivery', 'Pedidos para llevar / delivery', 'Tomar pedidos con datos de entrega.', false, false, '{}', 12) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('sucursales', 'Varias sucursales', 'Administrar más de un local.', false, false, '{}', 13) ON CONFLICT DO NOTHING;
INSERT INTO public.modules (key, name, description, enabled, available, config, sort) VALUES ('impresion', 'Ticketera / facturación', 'Imprimir tickets o emitir factura electrónica.', false, false, '{}', 14) ON CONFLICT DO NOTHING;

INSERT INTO public.stock_items (id, name, unit, quantity, min_quantity, cost, count_on_shift, sort, active, created_at, units_per_pack) VALUES (1, 'Salchicha Paty', 'u', 0.000, 0.000, NULL, true, 1, true, '2026-11-25 15:52:15.451639+00', 18) ON CONFLICT DO NOTHING;
INSERT INTO public.stock_items (id, name, unit, quantity, min_quantity, cost, count_on_shift, sort, active, created_at, units_per_pack) VALUES (2, 'Salchicha Alemana', 'u', 0.000, 0.000, NULL, true, 2, true, '2026-11-25 15:52:15.451639+00', 4) ON CONFLICT DO NOTHING;
INSERT INTO public.stock_items (id, name, unit, quantity, min_quantity, cost, count_on_shift, sort, active, created_at, units_per_pack) VALUES (3, 'Pan de pancho', 'u', 0.000, 0.000, NULL, true, 3, true, '2026-11-25 15:52:15.451639+00', NULL) ON CONFLICT DO NOTHING;

INSERT INTO public.schema_migrations (name, applied_at) VALUES ('001_init.sql', '2026-11-25 15:52:15.344342+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('002_rls.sql', '2026-11-25 15:52:15.416719+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('003_stock_horas.sql', '2026-11-25 15:52:15.42228+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('004_push.sql', '2026-11-25 15:52:15.445398+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('005_caja_horas.sql', '2026-11-25 15:52:15.451639+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('006_horarios.sql', '2026-11-25 15:52:15.45533+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('007_recargos.sql', '2026-11-25 15:52:15.458997+00') ON CONFLICT DO NOTHING;
INSERT INTO public.schema_migrations (name, applied_at) VALUES ('008_tareas.sql', '2026-12-03 03:00:00+00') ON CONFLICT DO NOTHING;

INSERT INTO public.void_reasons (id, label, sort, active) VALUES (1, 'Error de carga', 1, true) ON CONFLICT DO NOTHING;
INSERT INTO public.void_reasons (id, label, sort, active) VALUES (2, 'Cliente se arrepintió', 2, true) ON CONFLICT DO NOTHING;
INSERT INTO public.void_reasons (id, label, sort, active) VALUES (3, 'Producto faltante', 3, true) ON CONFLICT DO NOTHING;
INSERT INTO public.void_reasons (id, label, sort, active) VALUES (4, 'Venta duplicada', 4, true) ON CONFLICT DO NOTHING;

SELECT pg_catalog.setval('public.audit_log_id_seq', 1, false);

SELECT pg_catalog.setval('public.branches_id_seq', 1, true);

SELECT pg_catalog.setval('public.cash_movements_id_seq', 1, false);

SELECT pg_catalog.setval('public.categories_id_seq', 2, true);

SELECT pg_catalog.setval('public.customer_movements_id_seq', 1, false);

SELECT pg_catalog.setval('public.customers_id_seq', 1, false);

SELECT pg_catalog.setval('public.expense_categories_id_seq', 6, true);

SELECT pg_catalog.setval('public.expenses_id_seq', 1, false);

SELECT pg_catalog.setval('public.payment_methods_id_seq', 6, true);

SELECT pg_catalog.setval('public.product_price_history_id_seq', 1, false);

SELECT pg_catalog.setval('public.products_id_seq', 35, true);

SELECT pg_catalog.setval('public.push_subscriptions_id_seq', 1, false);

SELECT pg_catalog.setval('public.roles_id_seq', 3, true);

SELECT pg_catalog.setval('public.sale_items_id_seq', 1, false);

SELECT pg_catalog.setval('public.sale_payments_id_seq', 1, false);

SELECT pg_catalog.setval('public.sales_number_seq', 1, false);

SELECT pg_catalog.setval('public.shift_types_id_seq', 3, true);

SELECT pg_catalog.setval('public.shifts_id_seq', 1, false);

SELECT pg_catalog.setval('public.stock_counts_id_seq', 1, false);

SELECT pg_catalog.setval('public.stock_items_id_seq', 3, true);

SELECT pg_catalog.setval('public.stock_movements_id_seq', 1, false);

SELECT pg_catalog.setval('public.time_entries_id_seq', 1, false);

SELECT pg_catalog.setval('public.time_off_id_seq', 1, false);

SELECT pg_catalog.setval('public.users_id_seq', 3, true);

SELECT pg_catalog.setval('public.void_reasons_id_seq', 4, true);


INSERT INTO public.settings (key, value) VALUES ('stock_control_on_open', '"obligatorio"') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('backup_reminder_days', '3') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('late_tolerance_min', '15') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('unopened_alert_min', '30') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('business_name', '"HOT DOG 369"') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('fiado_alert_days', '15') ON CONFLICT DO NOTHING;
INSERT INTO public.settings (key, value) VALUES ('ticket_footer', '"¡Gracias por tu compra!"') ON CONFLICT DO NOTHING;

COMMIT;
