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
- Se corrigió un error de React en la pantalla Vender, el número 418.
- El error aparecía porque la pantalla usaba los datos guardados antes de terminar de cargar.
- Ahora los datos guardados se cargan un instante después, y sin conexión sigue funcionando igual.
- El error se detectó gracias al registro de errores del Panel JMM.

## Pendientes
- [ ] Actualizar sharp a 0.35.6: tiene 3 fallas altas. Solo se usa para generar los íconos.
- [ ] Forzar postcss 8.5.33 dentro de Next con "overrides": Next 15.5.29 trae la 8.4.31, con 4 fallas.
- [ ] Ejecutar en Supabase el archivo 08_tareas_y_pendientes.sql.
- [x] Publicar el arreglo de la app trabada.
- [ ] Probar un día completo de ventas en el local.
- [ ] Borrar los datos de prueba antes de usarlo en serio.

## Problemas conocidos
- Sin problemas conocidos.

## Próximos pasos
- Revisar los arqueos con faltante entre el 25/11 y el 05/12.
- Ejecutar el archivo 08 y cargar las primeras tareas.
- Capacitar al personal y empezar a usarlo en el local.
