# Práctica 03 — SLO y alertas

> Conviertes los tres SLO de la teoría 06 en reglas de Prometheus, con pruebas que corren en el pipeline de `infra/plataforma`. Después paras Sidekiq a propósito y ves llegar la alerta a GitLab, abrirse la incidencia cuando Sidekiq vuelve y cerrarse sola cuando todo se arregla.

**Duración estimada**: 55 min
**Prerrequisitos**: Práctica 02 completada, con Alertmanager entregando a GitLab (práctica 01, pasos 8 y 9) · Teoría [06](../1-teoria/06-slo-y-presupuesto-de-error.md) y [07](../1-teoria/07-alertas-que-llegan-a-gitlab.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | Las reglas de grabación de los tres SLI | `reglas-versionadas`, `tres-sli` |
| 2 | Las alertas de quema y las de saturación | `alertas-multiventana` |
| 3 | Pruebas de las reglas y el pipeline que las ejecuta | `reglas-con-pruebas`, `pipeline-valida-reglas`, `main-de-plataforma-verde` |
| 4 | Una alerta real, su incidencia y su resolución | `alerta-de-prometheus-resuelta`, `incidencia-desde-alerta` |

---

## Paso 1: Los tres SLI, grabados

**Por qué**: las alertas y el panel usan el mismo cociente con cuatro ventanas. Una regla de grabación lo calcula una vez (teoría 03, apartado 2.5). Las ventanas son las que piden las alertas del paso 2: 5 min y 1 h para la urgente, 30 min y 6 h para la de día.

```bash
cd /ruta/a/tus/clones/plataforma && git switch main && git pull --ff-only
git switch -c slo
```

Crea `observabilidad/prometheus/slo.yml` con el grupo de grabación:

```yaml
# Los tres SLO de la plataforma (docs/slo.md). Ventana del SLO: 7 días, la
# retención del Prometheus del laboratorio. Cada SLI es la fracción de eventos
# MALOS: así el presupuesto se compara directamente con 1 - objetivo.
groups:
  - name: slo-registro
    rules:
      # SLO 1 — Disponibilidad: peticiones a Rails que terminan en error.
      - record: sli:rails_errores:ratio_rate5m
        expr: sum(rate(gitlab_sli_rails_request_error_total[5m])) / sum(rate(gitlab_sli_rails_request_total[5m]))
      - record: sli:rails_errores:ratio_rate30m
        expr: sum(rate(gitlab_sli_rails_request_error_total[30m])) / sum(rate(gitlab_sli_rails_request_total[30m]))
      - record: sli:rails_errores:ratio_rate1h
        expr: sum(rate(gitlab_sli_rails_request_error_total[1h])) / sum(rate(gitlab_sli_rails_request_total[1h]))
      - record: sli:rails_errores:ratio_rate6h
        expr: sum(rate(gitlab_sli_rails_request_error_total[6h])) / sum(rate(gitlab_sli_rails_request_total[6h]))
      # SLO 2 — Latencia: peticiones a Rails más lentas que su umbral de Apdex.
      - record: sli:rails_lentas:ratio_rate5m
        expr: 1 - sum(rate(gitlab_sli_rails_request_apdex_success_total[5m])) / sum(rate(gitlab_sli_rails_request_apdex_total[5m]))
      - record: sli:rails_lentas:ratio_rate30m
        expr: 1 - sum(rate(gitlab_sli_rails_request_apdex_success_total[30m])) / sum(rate(gitlab_sli_rails_request_apdex_total[30m]))
      - record: sli:rails_lentas:ratio_rate1h
        expr: 1 - sum(rate(gitlab_sli_rails_request_apdex_success_total[1h])) / sum(rate(gitlab_sli_rails_request_apdex_total[1h]))
      - record: sli:rails_lentas:ratio_rate6h
        expr: 1 - sum(rate(gitlab_sli_rails_request_apdex_success_total[6h])) / sum(rate(gitlab_sli_rails_request_apdex_total[6h]))
      # SLO 3 — CI: jobs que esperan más de 60 s a que un runner los recoja.
      - record: sli:jobs_en_cola:ratio_rate5m
        expr: 1 - sum(rate(job_queue_duration_seconds_bucket{le="60.0"}[5m])) / sum(rate(job_queue_duration_seconds_count[5m]))
      - record: sli:jobs_en_cola:ratio_rate30m
        expr: 1 - sum(rate(job_queue_duration_seconds_bucket{le="60.0"}[30m])) / sum(rate(job_queue_duration_seconds_count[30m]))
      - record: sli:jobs_en_cola:ratio_rate1h
        expr: 1 - sum(rate(job_queue_duration_seconds_bucket{le="60.0"}[1h])) / sum(rate(job_queue_duration_seconds_count[1h]))
      - record: sli:jobs_en_cola:ratio_rate6h
        expr: 1 - sum(rate(job_queue_duration_seconds_bucket{le="60.0"}[6h])) / sum(rate(job_queue_duration_seconds_count[6h]))
```

El SLO 3 usa el cubo `le="60.0"`. Compruébalo en tu instancia antes de dar el umbral por bueno (teoría 03, apartado 2.2):

```bash
curl -s 'localhost:9090/api/v1/series?match[]=job_queue_duration_seconds_bucket' | jq -r '[.data[].le] | unique | join(" ")'
```

**Verifica**:

```bash
docker run --rm --entrypoint promtool -v "$PWD/observabilidad/prometheus:/r:ro" \
  prom/prometheus:v3.16.0 check rules /r/slo.yml
# SUCCESS: 12 rules found
```

---

## Paso 2: Las alertas

**Por qué**: son las alertas de quema de la teoría 06: velocidad 8,4 en 1 h para la urgente, 2,8 en 6 h para la de día, cada una confirmada con su ventana corta. El umbral es `velocidad × (1 − objetivo)`.

Añade al final de `slo.yml` el grupo de alertas, con las dos de disponibilidad:

```yaml
  # Alertas por velocidad de quema (burn rate), multiventana.
  # Ventana del SLO = 7 d = 168 h.
  #   Aviso urgente: 5 % del presupuesto en 1 h  -> 0.05 * 168 / 1 = 8.4
  #   Aviso de día:  10 % del presupuesto en 6 h -> 0.10 * 168 / 6 = 2.8
  # La ventana corta (5m, 30m) confirma que sigue quemando ahora: sin ella la
  # alerta seguiría disparada una hora después de arreglarlo.
  - name: slo-alertas
    rules:
      - alert: DisponibilidadQuemaRapida
        expr: sli:rails_errores:ratio_rate1h > (8.4 * 0.005) and sli:rails_errores:ratio_rate5m > (8.4 * 0.005)
        for: 2m
        labels:
          severity: critical
          slo: disponibilidad
        annotations:
          title: "Disponibilidad: el 5 % del presupuesto semanal se va en una hora"
          runbook: "docs/slo.md#slo-1-disponibilidad"
      - alert: DisponibilidadQuemaLenta
        expr: sli:rails_errores:ratio_rate6h > (2.8 * 0.005) and sli:rails_errores:ratio_rate30m > (2.8 * 0.005)
        for: 15m
        labels:
          severity: medium
          slo: disponibilidad
        annotations:
          title: "Disponibilidad: el 10 % del presupuesto semanal se va en seis horas"
          runbook: "docs/slo.md#slo-1-disponibilidad"
```

Y escribe tú, en el mismo grupo y con la misma forma, las dos urgentes que faltan:

| Alerta | Ventanas | Umbral | `severity` | `slo` | `runbook` |
|---|---|---|---|---|---|
| `LatenciaQuemaRapida` | `sli:rails_lentas`, 1h y 5m | `8.4 * 0.05` | `high` | `latencia` | `docs/slo.md#slo-2-latencia` |
| `ColaDeJobsQuemaRapida` | `sli:jobs_en_cola`, 1h y 5m | `8.4 * 0.10` | `high` | `ci` | `docs/slo.md#slo-3-ci` |

La alerta urgente de disponibilidad no lleva `description` con `{{ $value }}` a propósito: el valor cambia en cada evaluación y las pruebas del paso 3 comparan las anotaciones completas.

A `componentes.yml` le añades las dos alertas de saturación de la teoría 04, debajo de `ComponenteCaido`:

```yaml
      - alert: SidekiqAtascado
        expr: sum(sidekiq_jobs_enqueued_size) > 100
        for: 10m
        labels:
          severity: high
        annotations:
          title: "Sidekiq acumula {{ $value }} trabajos en cola"
          runbook: "docs/slo.md#runbooks"
      - alert: PumaSaturado
        expr: sum(puma_queued_connections) > 0
        for: 10m
        labels:
          severity: medium
        annotations:
          title: "Puma deja peticiones esperando: no quedan hilos libres"
          runbook: "docs/slo.md#runbooks"
```

**Verifica**: `promtool check rules` sobre los dos archivos: 16 y 3 reglas. Y con tu instancia tal como está, `ColaDeJobsQuemaRapida` probablemente ya esté en *pending* o *firing* en `http://localhost:9090/alerts` cuando la cargues en el paso 3: con `concurrent = 1`, el SLO 3 está agotado (teoría 06, apartado 2.7). No es un error de la regla.

---

## Paso 3: Pruebas y pipeline

**Por qué**: una regla con un `>` que debía ser `<` no avisa nunca, y nadie se entera hasta el incidente. `promtool test rules` alimenta las reglas con series sintéticas y comprueba qué alerta sale (teoría 03, apartado 2.6). Tres casos: uno que tiene que avisar, uno por encima del objetivo que **no** tiene que despertar a nadie, y uno sin tráfico.

```bash
mkdir -p observabilidad/prometheus/pruebas
```

`observabilidad/prometheus/pruebas/slo_test.yml`:

```yaml
# Pruebas de las reglas: promtool test rules observabilidad/prometheus/pruebas/*.yml
# Series sintéticas de 90 minutos, un punto por minuto.
rule_files:
  - ../slo.yml
evaluation_interval: 1m

tests:
  # 10 % de errores sostenido: el presupuesto (0,5 %) se quema 20 veces más
  # rápido de lo permitido. Tiene que avisar.
  - interval: 1m
    input_series:
      - series: gitlab_sli_rails_request_total
        values: 0+100x90
      - series: gitlab_sli_rails_request_error_total
        values: 0+10x90
    alert_rule_test:
      - eval_time: 70m
        alertname: DisponibilidadQuemaRapida
        exp_alerts:
          - exp_labels:
              severity: critical
              slo: disponibilidad
            exp_annotations:
              title: "Disponibilidad: el 5 % del presupuesto semanal se va en una hora"
              runbook: "docs/slo.md#slo-1-disponibilidad"

  # 1 % de errores: está por encima del objetivo, pero quema despacio.
  # La alerta urgente no debe saltar; esto es trabajo de día, no de madrugada.
  - interval: 1m
    input_series:
      - series: gitlab_sli_rails_request_total
        values: 0+100x90
      - series: gitlab_sli_rails_request_error_total
        values: 0+1x90
    alert_rule_test:
      - eval_time: 70m
        alertname: DisponibilidadQuemaRapida
        exp_alerts: []

  # Sin tráfico no hay cociente: la alerta no salta (y eso hay que saberlo).
  - interval: 1m
    input_series:
      - series: gitlab_sli_rails_request_total
        values: 0x90
      - series: gitlab_sli_rails_request_error_total
        values: 0x90
    alert_rule_test:
      - eval_time: 70m
        alertname: DisponibilidadQuemaRapida
        exp_alerts: []
```

Las pruebas van en una subcarpeta porque Prometheus carga `*.yml` del primer nivel: un archivo de pruebas ahí lo rompería al arrancar.

```bash
docker run --rm --entrypoint promtool -v "$PWD/observabilidad/prometheus:/r:ro" -w /r/pruebas \
  prom/prometheus:v3.16.0 test rules slo_test.yml
# SUCCESS
```

Ahora el pipeline de `infra/plataforma`, que hasta hoy no tenía. Valida reglas y Alertmanager en cada merge request que los toque. Las imágenes van por digest, como en la Semana 20. `.gitlab-ci.yml`:

```yaml
# Pipeline de infra/plataforma (Semana 21).
# - En cada MR y en main: las reglas, sus pruebas y Alertmanager se validan
#   antes de que el Prometheus del laboratorio las cargue.
# - En el pipeline programado: el escaneo nocturno de los SBOM de app.
workflow:
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH && $CI_OPEN_MERGE_REQUESTS
      when: never
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH

stages: [validar, escanear]

.validar:
  stage: validar
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
      when: never
    - changes:
        paths: [observabilidad/**/*, .gitlab-ci.yml]

reglas:
  extends: .validar
  image:
    name: prom/prometheus:v3.16.0@sha256:e04987641b57704f408e31f6373ba4138ecf27cb4a165d24aabb6c38fddd0f06
    entrypoint: [""]
  script:
    - promtool check rules observabilidad/prometheus/*.yml
    - cd observabilidad/prometheus/pruebas && promtool test rules *.yml

alertmanager:
  extends: .validar
  image:
    name: prom/alertmanager:v0.35.0@sha256:e638797febd034838eca8b98cdbd46f951e9bf7f178777aa8669167406a9946c
    entrypoint: [""]
  script:
    - amtool check-config observabilidad/alertmanager/alertmanager.yml
```

El `workflow` ya admite pipelines programados: los usa la práctica 04.

**Verifica**:

```bash
glab ci lint
git add observabilidad .gitlab-ci.yml
git commit -m "feat(observabilidad): SLO, alertas de quema y sus pruebas"
git push -u origin slo && glab mr create --fill --target-branch main
glab ci status --live
```

Los jobs `reglas` y `alertmanager` en verde en la merge request. Fusiona y espera al pipeline de `main`. Prometheus las carga solo con `curl -s -X POST localhost:9090/-/reload` (tu clon tiene que estar en `main`):

```bash
git switch main && git pull --ff-only && curl -s -X POST localhost:9090/-/reload
curl -s localhost:9090/api/v1/rules | jq -r '.data.groups[] | "\(.name) \(.rules | length)"'
# componentes 3 · slo-alertas 4 · slo-registro 12
```

---

## Paso 4: Una alerta de verdad

**Por qué**: una alerta que nunca se ha visto llegar es una suposición. Paras Sidekiq: la web sigue funcionando (teoría 04, apartado 2.3), `up{job="gitlab-sidekiq"}` pasa a 0 y `ComponenteCaido` salta a los dos minutos.

> [!WARNING]
> Mientras Sidekiq está parado no se procesa nada en segundo plano: ni pipelines que cambian de estado, ni correos, ni *webhooks*. No lo hagas con un pipeline a medias. Se recupera solo al arrancarlo; no se pierde nada, se retrasa.

```bash
cd /ruta/a/tu/clon/bc-gitlab
docker compose exec gitlab gitlab-ctl stop sidekiq
date
```

Sigue la alerta por las tres paradas, cada minuto:

```bash
curl -s localhost:9090/api/v1/alerts | jq -c '.data.alerts[] | {a: .labels.alertname, j: .labels.job, s: .state}'
curl -s localhost:9093/api/v2/alerts | jq -c '.[] | {a: .labels.alertname, s: .status.state}'
glab api graphql -f query='{ project(fullPath: "<grupo>/infra/plataforma") {
  alertManagementAlerts(first: 3) { nodes { iid title status issue { iid } } } } }' | jq -c '.data.project.alertManagementAlerts.nodes'
```

Primero `pending` en Prometheus; a los dos minutos, `firing`; 30 s después, en Alertmanager; y enseguida en GitLab, `TRIGGERED`, con `issue: null`. **La incidencia no está**: la crea Sidekiq. Arráncalo:

```bash
docker compose exec gitlab gitlab-ctl start sidekiq
```

En menos de un minuto, la alerta tiene `issue`. Cuando `up` vuelve a 1, Alertmanager envía la resolución en el siguiente `group_interval` (hasta 5 min): la alerta pasa a `RESOLVED` y la incidencia, a cerrada.

```bash
glab api "projects/$(printf '%s' '<grupo>/infra/plataforma' | jq -sRr @uri)/issues?issue_type=incident" \
  | jq -r '.[] | "\(.iid) \(.state) \(.created_at) \(.closed_at) \(.title)"'
```

Y escríbele a la incidencia lo que pide la teoría 08: síntoma, causa, decisión.

```bash
glab issue note <iid> --repo <grupo>/infra/plataforma -m "Síntoma: ComponenteCaido (gitlab-sidekiq). Causa: parada manual, práctica 03 de la Semana 21. La incidencia se creó al volver Sidekiq. Decisión: ninguna; ensayo."
```

**Verifica**: la alerta en `RESOLVED`, la incidencia cerrada con su nota y, en **Monitor → Alerts**, la alerta con su enlace al runbook.

---

## ✅ Resultado

- [ ] `slo.yml` con los tres SLI y las alertas de quema, y `componentes.yml` con las de saturación
- [ ] Tres pruebas de `promtool` en verde, en el pipeline de `infra/plataforma`
- [ ] Una alerta llegada, con su incidencia, resuelta y cerrada, con síntoma, causa y decisión

```bash
./scripts/verificar-semana.sh 21
```

Pasan todas menos las del escaneo nocturno (práctica 04) y `slo-documentado` (proyecto).

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `promtool test rules`: `expected … got …` en las anotaciones | La alerta lleva `description` con `{{ $value }}` | Quitarla de esa alerta, o ponerla en `exp_annotations` con el valor exacto |
| `reglas` falla: `no such file` | `cd observabilidad/prometheus/pruebas` antes de `test rules`: `rule_files` es relativo al archivo de pruebas | El `script` del paso 3 |
| La alerta llega a Alertmanager y no a GitLab | URL con `localhost`, o el token mal | `docker compose logs alertmanager`: `401` es el token, `connection refused` es `localhost` |
| Alertmanager: `open /etc/alertmanager/credenciales/gitlab-alertas: permission denied` | El archivo con permisos 600 | `chmod 644` (práctica 01, paso 8) |
| Alerta en GitLab, pero nunca incidencia | *Create an incident* sin marcar, o Sidekiq todavía parado | Práctica 01, paso 8; `gitlab-ctl status sidekiq` |
| La alerta no se resuelve | Falta `send_resolved: true` | Práctica 01, paso 9 |
| `ComponenteCaido` no salta | Prometheus no tiene la regla: el clon no estaba en `main` al recargar | `git switch main` y `/-/reload` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — Paneles y logs](02-paneles-y-logs.md) | [Práctica 04 — El escaneo nocturno](04-el-escaneo-nocturno.md) |
