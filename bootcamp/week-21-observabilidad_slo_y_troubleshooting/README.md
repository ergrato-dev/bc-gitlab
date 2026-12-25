# Semana 21 — Observabilidad, SLO y troubleshooting

> Hasta aquí, cuando algo iba lento, la respuesta era "parece lento". Esta semana la instancia dice cuánto, dónde y desde cuándo. Prometheus lee los exportadores que GitLab ya trae dentro, Loki guarda sus logs, y `infra/plataforma` declara tres promesas con su presupuesto de error. Cuando una se rompe, la alerta llega al propio GitLab y abre una incidencia; cuando se arregla, la cierra. Y cada noche, los SBOM firmados de la Semana 20 se cruzan con la base de CVE del día.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Elegir qué mirar de una instancia con las cuatro señales y distinguir síntoma de causa
- Leer las métricas de Rails, Workhorse, Sidekiq, Gitaly y el runner, y saber de qué exportador sale cada una
- Escribir PromQL para operar: tasas, cocientes, percentiles de histogramas y reglas de grabación con pruebas
- Medir Puma y Sidekiq y decidir con números si tocar su configuración
- Buscar en los logs estructurados de GitLab con LogQL y seguir una petición por su `correlation_id`
- Definir SLO con su presupuesto de error y alertar por velocidad de quema en dos ventanas
- Llevar las alertas a la gestión de alertas e incidencias de GitLab, y cerrarlas solas
- Programar un escaneo nocturno de los SBOM que abre y resuelve su propia alerta

---

## 📋 Prerrequisitos

- **Semana 20 completada**: el job `sbom` de `main` de `app` guarda `imagen.spdx.json`
- **Semana 19 completada**: `.trivyignore.yaml` de `app` con excepciones que caducan
- **Semana 17 completada**: el receptor de webhooks, al que la teoría 07 compara las integraciones de alertas
- **Semana 18 completada**: `infra/plataforma`, privado y con `main` protegida, y los ajustes de la instancia cambiados por API
- **Semana 11 completada**: los pipelines programados, que la práctica 04 usa para el escaneo nocturno
- **Semana 10 completada**: las variables protegidas, enmascaradas y ocultas
- **Semana 16 completada**: el clúster k3d, que esta semana se pausa para hacer sitio
- **Semana 15 completada**: sabes editar el `config.toml` de un runner y reiniciarlo
- **Semana 13 completada**: la *allowlist* del job token de `app`
- **Perfil `observabilidad`**: sustituye al clúster k3d en memoria. Ver [perfiles](../../docs/perfiles-de-laboratorio.md) y la práctica 01, paso 1
- Docker en tu máquina, para `promtool` y `amtool` en local

---

## 🗂️ Estructura de la Semana

```
week-21-observabilidad_slo_y_troubleshooting/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 17 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 8 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia
├── 3-proyecto/                # La capa 21 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — Qué mirar y por qué](1-teoria/01-que-mirar-y-por-que.md) | Las cuatro señales, síntoma y causa, el stack del bootcamp, qué es de pago | 15 min |
| [02 — Las métricas de GitLab](1-teoria/02-las-metricas-de-gitlab.md) | Los exportadores del Omnibus, qué publica cada componente, el runner | 15 min |
| [03 — PromQL para operar](1-teoria/03-promql-para-operar.md) | `rate`, cocientes, histogramas y cubos, reglas de grabación, `promtool test rules` | 15 min |
| [04 — Puma y Sidekiq por dentro](1-teoria/04-puma-y-sidekiq-por-dentro.md) | Workers e hilos, colas, la memoria que cuestan, cuándo tocar la configuración | 15 min |
| [05 — Logs con Loki y Alloy](1-teoria/05-logs-con-loki-y-alloy.md) | Los logs JSON de GitLab, etiquetas y su cardinalidad, LogQL, `correlation_id`, adiós a Promtail | 15 min |
| [06 — SLO y presupuesto de error](1-teoria/06-slo-y-presupuesto-de-error.md) | SLI, objetivo y ventana, presupuesto, velocidad de quema y las dos ventanas | 15 min |
| [07 — Alertas que llegan a GitLab](1-teoria/07-alertas-que-llegan-a-gitlab.md) | Alertmanager, las integraciones Prometheus y HTTP, alertas e incidencias, el escaneo nocturno | 15 min |
| [08 — Del síntoma a la causa](1-teoria/08-del-sintoma-a-la-causa.md) | Un método para el troubleshooting, runbooks, y qué escribir en la incidencia | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — Encender la observabilidad](2-practicas/01-encender-la-observabilidad.md) | Sitio en memoria, el perfil con la configuración en `infra/plataforma`, once objetivos, el runner, y Alertmanager entregando a GitLab | 65 min |
| [02 — Paneles y logs](2-practicas/02-paneles-y-logs.md) | Las cuatro señales en números, Puma y Sidekiq medidos, auditoría y `correlation_id` en Loki, el panel versionado | 50 min |
| [03 — SLO y alertas](2-practicas/03-slo-y-alertas.md) | Los tres SLI, las alertas de quema con pruebas en el pipeline, y Sidekiq parado a propósito | 55 min |
| [04 — El escaneo nocturno](2-practicas/04-el-escaneo-nocturno.md) | `infra/plataforma` lee los SBOM de `app`, la integración HTTP, el programa diario y el simulacro de excepciones caducadas | 45 min |

### Proyecto

La **capa 21** de tu plataforma: `docs/slo.md` con la política de presupuesto, el presupuesto en el panel y una decisión sobre el SLO que ya incumples. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (8 archivos) | 2 h 00 |
| Prácticas (65 + 50 + 55 + 45 min) | 3 h 35 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 45 min |
| **Total** | **8 h 00** |

> [!NOTE]
> El perfil `observabilidad` añade unos 1,2 GB medidos (Grafana es casi la mitad). En una máquina de 16 GB no cabe a la vez que el clúster k3d: la práctica 01 lo pausa y el proyecto lo vuelve a arrancar al terminar.

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 21 | Después |
|---|---|---|
| Métricas y paneles dentro de GitLab | Prometheus y Grafana propios, junto a la instancia | *GitLab Observability* (Free durante la beta desde 19.5) pide una máquina aparte de 8 GB y 100 GB de disco: fuera del laboratorio |
| Guardias y escalado de alertas | Las alertas abren incidencias; quien mira es quien opera | *On-call schedules* y *escalation policies*: Premium |
| Más de una integración HTTP por proyecto | Una sola, para el escaneo | Varias: Premium |
| Retención larga | 7 días en Prometheus, 24 h en Loki | Almacenamiento remoto (Thanos, Mimir) cuando la plataforma lo justifique |
| Que el monitor sobreviva a la máquina | Vive en la misma máquina que GitLab | La Semana 22 lo pone a prueba con la recuperación ante desastres |
| Objetivos de Praefect y PostgreSQL | Solo el exportador de PostgreSQL | La Semana 23 vigila el cluster con un script; sus métricas se pueden raspar desde aquí (teoría 08 de esa semana) |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| Qué objetivos de Prometheus están caídos | `curl -s localhost:9090/api/v1/targets \| jq -r '.data.activeTargets[] \| select(.health!="up") \| .labels.job'` |
| Recargar reglas sin reiniciar | `curl -s -X POST localhost:9090/-/reload` (y `localhost:9093/-/reload` para Alertmanager) |
| Qué cubos tiene un histograma antes de fijar un umbral | `curl -s 'localhost:9090/api/v1/series?match[]=<métrica>_bucket' \| jq -r '[.data[].le] \| unique'` |
| Probar reglas sin Prometheus | `promtool test rules` dentro de `prom/prometheus` con `--entrypoint promtool` |
| Validar Alertmanager antes de recargar | `amtool check-config` dentro de `prom/alertmanager` con `--entrypoint amtool` |
| Quién cambió un ajuste de la instancia | LogQL `{componente="gitlab-rails"} \| json \| method="PUT" \| path="/api/v4/application/settings"` |
| Seguir una petición por todos los componentes | La cabecera `X-Request-Id` de la respuesta es el `correlation_id`: `{job="gitlab"} \|= "<id>"` en Loki |
| Lanzar ya un pipeline programado | `POST /projects/:id/pipeline_schedules/:schedule_id/play` |
| Una variable solo para una ejecución de un programa | `POST /projects/:id/pipeline_schedules/:schedule_id/variables`, y `DELETE` al terminar |
| Que una alerta HTTP no se duplique | El mismo `fingerprint` en cada envío: GitLab sube `eventCount`; `end_time` la resuelve |

---

## 📌 Entregables

1. `observabilidad/` en `infra/plataforma`: `componentes.yml`, `slo.yml` con los tres SLI y las alertas de quema, sus pruebas y la configuración de Alertmanager
2. El pipeline de `infra/plataforma` validando reglas y Alertmanager, verde en `main`
3. El panel de la plataforma versionado en `observabilidad/grafana/`, con el presupuesto de los tres SLO
4. Las integraciones Prometheus y HTTP activas, con el token de Alertmanager fuera de Git
5. Una alerta de Prometheus llegada, con su incidencia, resuelta y cerrada
6. El escaneo nocturno de los SBOM de `app` programado, con su token en una variable protegida, enmascarada y oculta, y una alerta del simulacro
7. `docs/slo.md` con los tres SLO, la política de presupuesto, los factores de quema y los runbooks (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 21
```

Las 17 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es que tus SLO midan algo que note una persona, que la política de presupuesto cambie decisiones de verdad, ni que las incidencias cerradas digan síntoma, causa y decisión. Lo evalúa la rúbrica.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 20 — Cadena de suministro y políticas como código](../week-20-cadena_de_suministro_y_politicas_como_codigo/README.md) | **Semana 21** | [Semana 22 — Backup, recuperación y respuesta a incidentes](../week-22-backup_recuperacion_y_respuesta_a_incidentes/README.md) |

[← Volver al inicio del bootcamp](../README.md)
