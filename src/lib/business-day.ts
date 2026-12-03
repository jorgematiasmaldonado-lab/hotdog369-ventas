import "server-only";
import { sql, TZ } from "./db";
import { resolveRange, hhmmToMin } from "./dates";

/**
 * Cierre del día del negocio: las ventas hasta esa hora (por defecto 06:00) cuentan para el día anterior.
 * Así un turno noche de 18 a 04 queda entero en el mismo día en el Panel y los Reportes.
 * El arqueo de caja sigue siendo por turno.
 */
export const DEFAULT_CUTOFF = "06:00";
export const validCutoff = (s: unknown): s is string => typeof s === "string" && /^0\d:[0-5]\d$|^10:00$/.test(s);

/** Minutos después de medianoche en que termina el día del negocio */
export async function dayCutoff(): Promise<number> {
  const [r] = await sql`SELECT value #>> '{}' AS v FROM settings WHERE key = 'day_cutoff'`;
  return hhmmToMin(validCutoff(r?.v) ? r.v : DEFAULT_CUTOFF);
}

/** Rango de fechas pedido, tomando "hoy" como el día del negocio */
export async function bizRange(params: URLSearchParams, fallback: string) {
  const cut = await dayCutoff();
  return { ...resolveRange(params.get("range") ?? fallback, params.get("from"), params.get("to"), cut), cutoff: cut };
}

/** Día del negocio de una columna de fecha y hora (SQL) */
export const bizDay = (col: ReturnType<typeof sql>, cutoffMin: number) =>
  sql`((${col} AT TIME ZONE ${TZ}) - make_interval(mins => ${cutoffMin}::int))::date`;
