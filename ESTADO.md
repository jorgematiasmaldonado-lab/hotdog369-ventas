# ESTADO · HOT DOG 369 · Sistema de ventas

> Archivo que leen Jarvis y Claude Code para saber cómo va el proyecto.
> Lo actualiza Claude Code al final de cada sesión de trabajo (ver `CLAUDE.md`).
> Primera versión armada por Claude Code a partir del código y los commits. El porcentaje es una estimación: corregilo si no coincide.

**Autor:** Maldonado Jorge Matias
**Última actualización:** 05/12/2026

## Descripción
App para controlar las ventas de la panchería y cafetería HOT DOG 369: ventas, medios de pago, turnos con arqueo de caja, gastos, stock, reportes y panel en tiempo real para el dueño.

## Avance
**85 %** · **Fase 5 — Tareas, pendientes y puesta en marcha.**

## Último trabajo hecho
- Se encontró por qué la app a veces se trababa al vender.
- Una consulta interna esperaba la misma conexión que tenía tomada la venta.
- Se corrigió en ventas, apertura y cierre de turno, fichadas y cobro de fiados.
- Si el servidor tarda más de veinte segundos, la venta se guarda o se reintenta sin duplicarse.
- El arreglo está en una rama aparte, esperando el visto bueno para publicarlo.

## Pendientes
- [ ] Ejecutar en Supabase el archivo 08_tareas_y_pendientes.sql.
- [ ] Publicar el arreglo de la app trabada (rama arreglo-ventas-trabadas).
- [ ] Probar un día completo de ventas en el local.
- [ ] Borrar los datos de prueba antes de usarlo en serio.

## Problemas conocidos
- La app se puede trabar al vender hasta que se publique el arreglo.

## Próximos pasos
- Publicar el arreglo de la app trabada.
- Ejecutar el archivo 08 y cargar las primeras tareas.
- Capacitar al personal y empezar a usarlo en el local.
