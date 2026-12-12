# Práctica 02 — Paneles y logs

> Preguntas a la instancia con PromQL y LogQL hasta encontrar tres cosas: cuánto aguantan Puma y Sidekiq, quién cambió la configuración de la instancia la última vez, y dónde se va el tiempo de una petición. Lo que sirve para mirarlo cada día se queda en un panel, versionado.

**Duración estimada**: 50 min
**Prerrequisitos**: Práctica 01 completada · Teoría [03](../1-teoria/03-promql-para-operar.md), [04](../1-teoria/04-puma-y-sidekiq-por-dentro.md) y [05](../1-teoria/05-logs-con-loki-y-alloy.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | Tráfico para que haya algo que medir | Un pipeline de `main` de `app` |
| 2 | Las cuatro señales de tu instancia, en números | Tus notas |
| 3 | Puma y Sidekiq medidos | La tabla de decisión de la teoría 04 rellena |
| 4 | El último cambio de la configuración de la instancia, encontrado en Loki | El `PUT` con su usuario |
| 5 | Una petición seguida de Workhorse a Rails | Las dos duraciones |
| 6 | El panel de la plataforma en `infra/plataforma` | `panel-versionado` |

---

## Paso 1: Algo que medir

**Por qué**: una instancia de laboratorio sin uso da gráficas planas y cocientes `NaN` (teoría 03, apartado 2.4). Un pipeline de `main` de `app` mueve Rails, Sidekiq, Gitaly, el registry y el runner a la vez.

**Con la UI**: `app → Build → Pipelines → New pipeline`, rama `main`.

**Con `glab`**:

```bash
cd /ruta/a/tus/clones/app
glab ci run --branch main
glab ci status --live
```

**Verifica**: el pipeline termina (verde o no: aquí da igual). Y el runner lo ha visto:

```bash
curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=sum(gitlab_runner_jobs_total)' | jq -r '.data.result[0].value[1]'
```

---

## Paso 2: Las cuatro señales

**Por qué**: antes de un SLO hace falta saber dónde estás. Cada consulta responde a una señal de la teoría 01. Ejecútalas en `http://localhost:9090/query` (pestaña *Graph*, última hora) y apunta el valor típico.

| Señal | Consulta |
|---|---|
| Tráfico | `sum by (code) (rate(gitlab_workhorse_http_requests_total[5m]))` |
| Errores | `sum(rate(gitlab_sli_rails_request_error_total[5m])) / sum(rate(gitlab_sli_rails_request_total[5m]))` |
| Latencia | `histogram_quantile(0.95, sum by (le, route) (rate(gitlab_workhorse_http_request_duration_seconds_bucket[5m])))` |
| Saturación | `histogram_quantile(0.90, sum by (le) (rate(job_queue_duration_seconds_bucket[30m])))` |

**Verifica**: tienes cuatro números. La última es el tiempo en cola del 90 % de los jobs, en segundos. En el laboratorio en que se escribió esta práctica, con `concurrent = 1`, daba **168 s**.

---

## Paso 3: Puma y Sidekiq

**Por qué**: la teoría 04 dice cuándo tocar la configuración de Puma y Sidekiq. Esta es la medida que lo decide.

```promql
sum(puma_max_threads) - sum(puma_pool_capacity)   # hilos ocupados
sum(puma_max_threads)                             # capacidad
max_over_time(sum(puma_queued_connections)[1h:]) # peor espera en la última hora
sum by (queue) (sidekiq_jobs_enqueued_size)       # colas de Sidekiq
histogram_quantile(0.95, sum by (le) (rate(sidekiq_jobs_queue_duration_seconds_bucket[1h])))
```

Lanza otro pipeline mientras miras los hilos ocupados: es lo más cerca de "carga" que tiene un laboratorio de una persona.

**Verifica**: rellena, para tu instancia, la fila de la tabla de decisión de la teoría 04 (apartado 3) que corresponde. Lo normal en el laboratorio es "nada que tocar en Puma ni en Sidekiq; la espera está en el runner". Guárdalo: va al proyecto.

---

## Paso 4: Quién cambió la instancia

**Por qué**: la Semana 18 cambió ajustes de la instancia por API y dijo que `api_json.log` guardaba quién, y que retenerlo y buscarlo era trabajo de Loki. Ahora lo es.

**Con la UI**: Grafana (`http://localhost:3000`, usuario `admin` y la contraseña de tu `.env`) → **Explore** → fuente *Loki* → modo *Code*:

```logql
{componente="gitlab-rails"} | json | method="PUT" | path="/api/v4/application/settings"
```

**Por API**:

```bash
curl -s -G localhost:3100/loki/api/v1/query_range \
  --data-urlencode 'query={componente="gitlab-rails"} | json | method="PUT" | path="/api/v4/application/settings"' \
  --data-urlencode limit=5 \
  | jq -r '.data.result[].values[][1] | fromjson | "\(.time) \(.username) token=\(.token_id) \([.params[].key] | join(","))"'
```

Si no hay ninguno en las últimas 24 h (la retención de Loki), provoca uno inofensivo, que deja el ajuste como estaba:

```bash
glab api --method PUT application/settings -f usage_ping_enabled=false > /dev/null
```

**Verifica**: una línea con tu usuario, el `token_id` del token que usaste y `usage_ping_enabled` en la lista de parámetros.

---

## Paso 5: Una petición, dos componentes

**Por qué**: el `correlation_id` deja ver dónde se va el tiempo (teoría 05, apartado 2.5). La diferencia entre la duración en Workhorse y la de Rails es lo que la petición esperó fuera de Rails.

```bash
ID=$(curl -s -D - -o /dev/null -H "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  "http://localhost:8888/api/v4/projects/$(printf '%s' "$PROYECTO" | jq -sRr @uri)/pipelines?per_page=1" \
  | awk 'tolower($1)=="x-request-id:" {print $2}' | tr -d '\r')
echo "$ID"
sleep 15
curl -s -G localhost:3100/loki/api/v1/query_range \
  --data-urlencode "query={job=\"gitlab\"} |= \"$ID\"" \
  | jq -r '.data.result[] | .stream.componente as $c | .values[][1] | fromjson
           | "\($c) \(.duration_ms // ((.duration_s // 0) * 1000))"'
```

(`$GITLAB_TOKEN` y `$PROYECTO` son los de `~/.bc-gitlab`: `source ~/.bc-gitlab` si no están en tu terminal.)

**Verifica**: una línea de `gitlab-workhorse` y al menos una de `gitlab-rails` con duración, con la de Workhorse más alta. En el laboratorio: 83 ms frente a 57 ms. Una línea de `gitlab-rails` con 0 es otra entrada del mismo `correlation_id` sin duración (un log de depuración de la API): también es parte del rastro.

---

## Paso 6: El panel de la plataforma

**Por qué**: un panel hecho a clics vive en el volumen de Grafana y se pierde con él. El de tu plataforma vive en `infra/plataforma` y Grafana lo carga desde `observabilidad/grafana/` (montado por `OBSERVABILIDAD_DIR`). Por eso el proveedor del bootcamp tiene `allowUiUpdates: false`: los cambios se hacen en el JSON y entran por merge request.

**Con la UI**, para construirlo: Grafana → **Dashboards → New → New dashboard → Add visualization**, fuente *Prometheus*. Seis paneles, uno por consulta de los pasos 2 y 3, y uno de tipo *Logs* con `{componente="gitlab-rails"} | json | status >= 500` sobre Loki. Guárdalo y expórtalo: icono **Export → Export as code**, en *Advanced options* el modelo **Classic**, **sin** activar *Share dashboard with another instance* (esa opción sustituye las fuentes por variables de importación), y **Download file**. Así lo describe la documentación de Grafana 13 (comprobado el 12 de diciembre de 2026).

Antes de versionarlo, dos cambios al JSON exportado:

```bash
cd /ruta/a/tus/clones/plataforma && git switch main && git pull --ff-only
git switch -c panel-plataforma
# Guarda el JSON exportado como observabilidad/grafana/plataforma.json y después:
jq '.uid = "plataforma-slo" | .id = null' observabilidad/grafana/plataforma.json > /tmp/p.json \
  && mv /tmp/p.json observabilidad/grafana/plataforma.json
rm -f observabilidad/grafana/.gitkeep
grep -o '"uid": *"[a-z]*"' observabilidad/grafana/plataforma.json | sort | uniq -c
```

El `uid` fijo hace que la URL del panel no cambie entre instancias. Las fuentes de datos del bootcamp tienen `uid` fijo también, `prometheus` y `loki`: el `grep` tiene que enseñar solo esos dos y el del panel. Si aparece otro, el panel apunta a una fuente que no existe en otra instancia.

Borra el panel que creaste a mano (se quedaría duplicado) y deja que lo cargue el proveedor:

```bash
git add observabilidad/grafana && git commit -m "feat(observabilidad): panel de la plataforma"
git push -u origin panel-plataforma && glab mr create --fill --target-branch main
```

**Verifica**, tras fusionar:

```bash
curl -s -u "admin:$(grep ^GRAFANA_PASSWORD /ruta/a/tu/clon/bc-gitlab/.env | cut -d= -f2)" \
  'localhost:3000/api/search?query=Plataforma' | jq -r '.[] | "\(.type) \(.title) \(.uid)"'
# dash-folder Plataforma …
# dash-db … plataforma-slo
```

En la práctica 03 le añades los paneles de presupuesto de los SLO.

---

## ✅ Resultado

- [ ] Las cuatro señales de tu instancia anotadas
- [ ] La fila de la tabla de decisión de Puma y Sidekiq que te corresponde, con sus números
- [ ] El último `PUT` a `/application/settings` encontrado en Loki, con usuario y token
- [ ] Un `correlation_id` seguido por Workhorse y Rails
- [ ] `observabilidad/grafana/plataforma.json` en `main`, cargado por el proveedor

```bash
./scripts/verificar-semana.sh 21
```

Pasa `panel-versionado`.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `job_queue_duration_seconds` sin datos | Ningún job desde que arrancó GitLab: el histograma nace con el primer job | Paso 1 |
| Las consultas de errores dan `NaN` | Sin tráfico en la ventana | Ventana más larga, o más tráfico |
| Loki responde `parse error` | Comillas: la consulta lleva `"` dentro de comillas de la shell | Comillas simples por fuera, como en el ejemplo |
| La búsqueda del `correlation_id` sale vacía | Alloy envía cada pocos segundos | Espera 15 s y repite |
| El panel no aparece en Grafana | `OBSERVABILIDAD_DIR` apunta a otra rama del clon: el JSON no está en el disco | `git switch main && git pull` en tu clon de `infra/plataforma` |
| Paneles con *Datasource … was not found* | El JSON se exportó con *Share dashboard with another instance* | Vuelve a exportar sin esa opción |
| No puedes guardar cambios del panel en la UI | `allowUiUpdates: false`, a propósito | Cambia el JSON y fusiona |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — Encender la observabilidad](01-encender-la-observabilidad.md) | [Práctica 03 — SLO y alertas](03-slo-y-alertas.md) |
