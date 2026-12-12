# Logs con Loki y Alloy

> Las métricas dicen que el 2 % de las peticiones falla. Los logs dicen cuáles, de quién y por qué. Y el `correlation_id` deja seguir una sola petición por todos los componentes que tocó.

## 🎯 Objetivos

- Saber dónde escribe cada componente de GitLab y en qué formato
- Entender qué hace Alloy y por qué sustituye a Promtail
- Escribir consultas LogQL que filtran, parsean JSON y cuentan
- Seguir una petición de Workhorse a Rails y a Sidekiq con su `correlation_id`
- Cumplir lo que prometió la Semana 18: buscar quién cambió un ajuste de la instancia

---

## 1. Qué problema resuelve

En la Semana 18 aprendiste que `api_json.log` dice quién hizo cada `PUT` a `/application/settings`, con su usuario, su token y sus parámetros, y que esos logs rotan y desaparecen con el volumen. Buscar en ellos era `docker compose exec gitlab grep` sobre archivos que cambian de nombre. Esta semana se guardan fuera, se buscan con un lenguaje y se cruzan con las métricas en el mismo panel.

---

## 2. Cómo funciona

### 2.1 Dónde escribe GitLab

Todo está en `/var/log/gitlab/<componente>/`, que el compose monta en el volumen `bc-gitlab-logs`. Hay dos formatos:

| Archivo | Componente | Formato | Qué hay |
|---|---|---|---|
| `gitlab-rails/production_json.log` | Rails | JSON | Cada petición web: controlador, estado, duración, usuario |
| `gitlab-rails/api_json.log` | Rails | JSON | Cada petición a la API: ruta, método, parámetros, `token_id` |
| `gitlab-rails/application_json.log` | Rails | JSON | Eventos de la aplicación: altas, bajas, cambios de permisos |
| `gitlab-workhorse/current` | Workhorse | JSON (runit) | Cada petición HTTP, con su duración total |
| `sidekiq/current` | Sidekiq | JSON (runit) | Cada trabajo: clase, cola, `job_status`, duración |
| `gitaly/current` | Gitaly | JSON (runit) | Cada RPC de Git |
| `nginx/gitlab_access.log` | Nginx | Texto | El acceso clásico |

Los que gestiona **runit** se llaman `current` y rotan a nombres con fecha. Los de Rails terminan en `.log`. Un agente que solo lea `*.log` se pierde Sidekiq, Gitaly y Workhorse: el fallo que tenía la primera configuración de este laboratorio, y la razón de que Alloy lea los dos patrones.

### 2.2 Alloy en lugar de Promtail

Promtail era el agente de Loki: leía archivos, les ponía etiquetas y los enviaba. Grafana lo dio por descontinuado en 2026 y sus imágenes dejaron de publicarse al ritmo de Loki (no existe `grafana/promtail:3.7.x`). Su sustituto es **Grafana Alloy**, un agente general (logs, métricas, trazas) que se configura con componentes encadenados:

```alloy
local.file_match "gitlab" {
  path_targets = [
    {"__path__" = "/var/log/gitlab/*/*.log", "job" = "gitlab"},
    {"__path__" = "/var/log/gitlab/*/current", "job" = "gitlab"},
  ]
}

loki.source.file "gitlab" {
  targets    = local.file_match.gitlab.targets
  forward_to = [loki.process.gitlab.receiver]
}

loki.process "gitlab" {
  stage.regex {
    source     = "filename"
    expression = "/var/log/gitlab/(?P<componente>[^/]+)/"
  }
  stage.labels {
    values = {componente = ""}
  }
  stage.label_drop {
    values = ["filename"]
  }
  forward_to = [loki.write.local.receiver]
}

loki.write "local" {
  endpoint {
    url = "http://loki:3100/loki/api/v1/push"
  }
}
```

Se lee de arriba abajo: qué archivos, de dónde se leen, cómo se procesan y a dónde se envían. Cada `forward_to` apunta al siguiente. Es el archivo `monitoring/alloy/config.alloy` del bootcamp; Alloy tiene una UI de depuración en el puerto 12345 que dibuja este grafo, accesible solo desde la red del compose.

### 2.3 Pocas etiquetas, mucho JSON

Loki indexa **solo las etiquetas**; el contenido de la línea se busca por fuerza bruta en el momento de la consulta. Cada combinación distinta de etiquetas es un *stream* aparte. Si pusieras el usuario o la ruta como etiqueta, tendrías miles de *streams* pequeños y Loki se volvería lento y caro: es el error de cardinalidad.

Por eso el laboratorio solo pone dos: `job="gitlab"` y `componente`. Y descarta `filename`, que con la rotación cambia cada día. Todo lo demás se saca en la consulta con `| json`.

### 2.4 LogQL

Una consulta tiene un selector de *streams* (las etiquetas, entre llaves) y una tubería:

```logql
{componente="gitlab-rails"} | json | status >= 500
```

| Pieza | Qué hace |
|---|---|
| `{componente="sidekiq"}` | Elige los *streams*. Obligatorio |
| `|= "texto"` / `!= "texto"` | Filtra por contenido, sin parsear. Lo más barato: ponlo primero |
| `| json` | Convierte cada campo del JSON en una etiqueta temporal. `meta.caller_id` pasa a `meta_caller_id` |
| `| status >= 500`, `| method="PUT"` | Filtra por campos ya parseados |
| `count_over_time({…}[1h])` | Convierte líneas en una métrica |
| `sum by (campo) (…)` | Agrega, como en PromQL |

Tres consultas que se usan esta semana, comprobadas en el laboratorio:

```logql
# Quién cambió los ajustes de la instancia (lo que prometió la Semana 18)
{componente="gitlab-rails"} | json | method="PUT" | path="/api/v4/application/settings"

# Qué hace Sidekiq: start, done, deduplicated, rescheduled, fail
sum by (job_status) (count_over_time({componente="sidekiq"} | json | job_status!="" [1h]))

# Las cinco rutas con más peticiones de más de un segundo
topk(5, sum by (meta_caller_id) (count_over_time({componente="gitlab-rails"} | json | duration_s > 1 [1h])))
```

### 2.5 El `correlation_id`

Cada petición que entra en GitLab recibe un identificador que Workhorse devuelve en la cabecera `X-Request-Id` y que **todos** los componentes escriben en su log como `correlation_id`: Workhorse, Rails, el trabajo de Sidekiq que la petición encoló y las llamadas a Gitaly.

```bash
curl -s -D - -o /dev/null -H "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  http://localhost:8888/api/v4/projects/<id>/pipelines | grep -i x-request-id
# x-request-id: 01M9M447AEYWKJVSYMAGH0C1B0
```

```logql
{job="gitlab"} |= "01M9M447AEYWKJVSYMAGH0C1B0"
```

El resultado, en el laboratorio: una línea de `gitlab-workhorse` con `duration_ms: 94` y una de `gitlab-rails` con `duration_s: 0.036`. Los 58 ms de diferencia son lo que la petición pasó fuera de Rails: Nginx, Workhorse y la espera de un hilo de Puma. Si la diferencia crece, Puma está saturado (teoría 04) aunque Rails sea rápido.

El filtro `|= "…"` sobre `{job="gitlab"}` no necesita saber en qué componente buscar: es la forma de empezar cuando no sabes dónde está el problema.

### 2.6 Retención

Loki guarda **24 horas** (`retention_period: 24h` en `monitoring/loki-config.yml`). Prometheus, 7 días. Es a propósito: los logs pesan mucho más que las métricas, y en un portátil un fin de semana de logs con retención larga llena el disco. Lo que tenga que durar más que un día (una decisión, la causa de un incidente) va a un issue o a `docs/`, no a Loki.

---

## 3. Cómo se configura

En Grafana, **Explore** → fuente *Loki* → modo *Code* para escribir LogQL, o *Builder* para construirla con desplegables. Por API:

```bash
curl -s -G localhost:3100/loki/api/v1/query_range \
  --data-urlencode 'query={componente="gitlab-rails"} | json | status >= 500' \
  --data-urlencode limit=20 | jq -r '.data.result[].values[][1]'
```

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Etiquetar por usuario, ruta o `correlation_id` | Miles de *streams*: Loki lento y caro | Dos o tres etiquetas; el resto con `| json` |
| Leer solo `*.log` | Te pierdes Sidekiq, Gitaly y Workhorse | También `*/current` |
| `| json` antes de filtrar por texto | Parsea millones de líneas para quedarse con diez | `|= "id"` primero, `| json` después |
| Loki como archivo de auditoría | Retiene 24 h | La decisión en un issue; la auditoría con retención, en otro sitio |
| Seguir usando Promtail | Sin parches, imágenes que ya no siguen a Loki | Alloy |

---

## 5. Trucos

- En Grafana, en una línea de log, *Show context* enseña las líneas de alrededor del mismo *stream*: lo que pasó justo antes del error.
- `docker compose logs alloy | grep "start tailing"` lista qué archivos está leyendo Alloy de verdad.

---

## 📚 Recursos Adicionales

- [GitLab: log system](https://docs.gitlab.com/administration/logs/)
- [Find relevant log entries with a correlation ID](https://docs.gitlab.com/administration/logs/tracing_correlation_id/)
- [Grafana Alloy](https://grafana.com/docs/alloy/latest/)
- [LogQL](https://grafana.com/docs/loki/latest/query/)

## ✅ Checklist de Verificación

- [ ] `{componente="sidekiq"}` devuelve líneas en tu Loki
- [ ] Has encontrado el último `PUT` a `/application/settings` y quién lo hizo
- [ ] Has seguido un `correlation_id` por Workhorse y Rails
- [ ] Sabes por qué el usuario no es una etiqueta de Loki
