# 📖 Glosario — Semana 21

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## A

**Alerta** (*alert*, **Free**) — En GitLab, un registro en `Monitor → Alerts` de un proyecto, creado por una integración. Pasa por `TRIGGERED`, `ACKNOWLEDGED` y `RESOLVED`. Si el proyecto lo pide, abre una incidencia.

**Alertmanager** — Recibe las alertas de Prometheus, las agrupa, calla las que dependen de otra (`inhibit_rules`) y las entrega. Esta semana, a la integración Prometheus de `infra/plataforma`.

**Alloy** — El agente de Grafana que sustituye a Promtail (*deprecated*). Lee los logs de GitLab, les pone etiquetas y los envía a Loki.

## C

**Cardinalidad** — Número de series distintas que produce una métrica o de flujos que produce una etiqueta. Una etiqueta con muchos valores (usuario, ruta con identificadores) la dispara y hunde Prometheus o Loki.

**`correlation_id`** — Identificador de una petición que GitLab propaga por Workhorse, Rails, Sidekiq y Gitaly. Llega al cliente como cabecera `X-Request-Id`.

## E

**Exportador** (*exporter*) — Proceso que publica métricas en formato Prometheus. El Omnibus trae los de nodo, Redis, PostgreSQL y GitLab, además de las métricas propias de Rails, Workhorse, Sidekiq y Gitaly.

## H

**Histograma** — Métrica que cuenta observaciones en cubos acumulados (`le`). Da cocientes exactos en los límites de los cubos y percentiles aproximados con `histogram_quantile`.

## I

**Incidencia** (*incident*, **Free**) — Un issue de tipo `incident`, con línea de tiempo y alertas enlazadas. Se crea sola desde una alerta si `Create an incident` está marcada, y se cierra sola cuando la alerta se resuelve. Las guardias (*on-call schedules*) y el escalado (*escalation policies*) son **Premium**.

**Integración de alertas** (*alert integration*) — Punto de entrada de alertas de un proyecto, con URL y token propios. **Free**: una Prometheus y una HTTP por proyecto. Varias HTTP: **Premium**.

## L

**LogQL** — Lenguaje de consulta de Loki: un selector de flujo por etiquetas y, detrás, filtros y analizadores como `| json`.

**Loki** — Almacén de logs de Grafana. Indexa solo las etiquetas, no el contenido: barato de guardar, y rápido si el selector es estrecho.

## P

**Presupuesto de error** (*error budget*) — Lo que un SLO deja fallar en su ventana: `1 − objetivo`. Con 99,5 % en 7 días, unos 50 minutos de errores totales.

**PromQL** — Lenguaje de consulta de Prometheus.

**`promtool`** — Herramienta de Prometheus para validar reglas (`check rules`) y probarlas con series sintéticas (`test rules`).

## R

**Regla de grabación** (*recording rule*) — Expresión que Prometheus evalúa cada intervalo y guarda como serie nueva. Los SLI del bootcamp se llaman `sli:<nombre>:ratio_rate<ventana>`.

**Runbook** — Lo que hace quien recibe una alerta: primer comando, qué mirar y cómo confirmar la causa. Las alertas lo enlazan en la anotación `runbook`.

## S

**SLI** (*Service Level Indicator*) — Cociente que mide algo que nota quien usa el servicio: peticiones con error entre peticiones, jobs que esperan más de 60 s entre jobs.

**SLO** (*Service Level Objective*) — Objetivo para un SLI en una ventana: "99,5 % de peticiones sin error en 7 días".

## V

**Velocidad de quema** (*burn rate*) — A qué ritmo se gasta el presupuesto. 1 es gastarlo justo al final de la ventana; 8,4 en 7 días, gastar el 5 % en una hora.

---

[← Volver a la Semana 21](../README.md)
