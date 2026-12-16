# ESTADO · HOT DOG 369 · Sistema de ventas

> Archivo que leen Jarvis y Claude Code para saber cómo va el proyecto.
> Lo actualiza Claude Code al final de cada sesión de trabajo (ver `CLAUDE.md`).
> Primera versión armada por Claude Code a partir del código y los commits. El porcentaje es una estimación: corregilo si no coincide.

**Autor:** Maldonado Jorge Matias
**Última actualización:** 16/12/2026

## Descripción
App para controlar las ventas de la panchería y cafetería HOT DOG 369: ventas, medios de pago, turnos con arqueo de caja, gastos, stock, reportes y panel en tiempo real para el dueño.

## Avance
**85 %** · **Fase 5 — Tareas, pendientes y puesta en marcha.**

## Último trabajo hecho
- Se actualizaron las librerías con fallas conocidas, en la rama claude/actualizar-librerias.
- Next pasó a la 15.5.31 y sharp a la 0.35.6.
- Se forzó postcss 8.5.35 en todo el proyecto, también dentro de Next.
- npm audit da cero vulnerabilidades y el armado de producción termina bien.
- Falta probar la vista previa de Vercel y pasarla a la rama principal.

## Pendientes
- [x] Actualizar sharp a 0.35.6.
- [x] Forzar postcss 8.5.35 dentro de Next con "overrides".
- [ ] Probar la vista previa de Vercel de la rama claude/actualizar-librerias y pasarla a la principal.
- [ ] Ejecutar en Supabase el archivo 08_tareas_y_pendientes.sql.
- [x] Publicar el arreglo de la app trabada.
- [ ] Probar un día completo de ventas en el local.
- [ ] Borrar los datos de prueba antes de usarlo en serio.

## Problemas conocidos
- Sin problemas conocidos.

## Próximos pasos
- Probar la vista previa de Vercel: entrar, vender, cerrar un turno. Si anda, pasar la rama a la principal.
- Revisar los arqueos con faltante entre el 25/11 y el 05/12.
- Ejecutar el archivo 08 y cargar las primeras tareas.
- Capacitar al personal y empezar a usarlo en el local.
