# Las métricas de GitLab

> GitLab no es un proceso: son una docena. Cada uno expone sus métricas en su puerto, y hay que saber cuál pregunta responde cada uno antes de escribir una sola consulta.

## 🎯 Objetivos

- Ubicar qué componente expone qué métricas y en qué puerto
- Entender `monitoring_whitelist` y por qué un endpoint de métricas responde 404 en vez de 403
- Leer el `prometheus.yml` del laboratorio y saber qué raspa cada job
- Encender las métricas del runner

---

## 1. Qué problema resuelve

En la Semana 01 recorriste los procesos de la instancia con `gitlab-ctl status`: Puma, Sidekiq, Gitaly, Workhorse, PostgreSQL, Redis, Nginx… Cada uno puede estar bien mientras otro está mal. Si solo miras `/-/health`, sabes que Rails contesta; no sabes que Sidekiq lleva diez minutos sin procesar nada, ni que Gitaly tarda dos segundos en cada `git push`.

Para distinguirlos hay que raspar cada componente por separado.

---

## 2. Cómo funciona

### 2.1 Quién expone qué

| Job en `prometheus.yml` | Componente | Puerto | Qué cuenta | Métricas que usa esta semana |
|---|---|:--:|---|---|
| `gitlab-rails` | Rails (Puma) | 8888, `/-/metrics` | Peticiones a la aplicación, Puma, base de datos, caché, SLI | `gitlab_sli_rails_request_*`, `puma_*`, `job_queue_duration_seconds`, `http_request_duration_seconds` |
| `gitlab-workhorse` | Workhorse | 9229 | **Todas** las peticiones HTTP, también las que nunca llegan a Rails (`git clone`, artefactos, registry) | `gitlab_workhorse_http_requests_total`, `gitlab_workhorse_http_request_duration_seconds` |
| `gitlab-sidekiq` | Sidekiq | 8082 | Trabajos en segundo plano | `sidekiq_jobs_queue_duration_seconds`, `sidekiq_jobs_enqueued_size`, `sidekiq_running_jobs` |
| `gitaly` | Gitaly | 9236 | Operaciones de Git por RPC | `grpc_server_handled_total` |
| `gitlab-exporter` | gitlab-exporter | 9168 | Datos de la base: procesos, colas de Sidekiq vistas desde Redis | `ci_pending_builds`, `ci_stale_builds` |
| `node` | node_exporter | 9100 | La máquina: CPU, memoria, disco | `node_memory_MemAvailable_bytes` |
| `redis` / `postgres` | Sus exportadores | 9121 / 9187 | Salud de cada base | `redis_up`, `pg_up` |
| `gitlab-runner` | El runner | 9252 | Jobs, peticiones a GitLab, errores | `gitlab_runner_jobs`, `gitlab_runner_job_queue_duration_seconds` |

Todos los nombres de esta tabla se comprobaron en la instancia del laboratorio, GitLab **19.5.9** y runner **19.5.4**, con `curl -s localhost:9090/api/v1/label/__name__/values`. Son unos 1700 nombres distintos; no hace falta conocerlos, hace falta saber buscarlos (truco al final).

> [!IMPORTANT]
> Algunos histogramas no existen hasta que pasa el primer evento. `job_queue_duration_seconds` y `gitlab_runner_job_queue_duration_seconds` aparecen después del primer job: en una instancia recién arrancada, la consulta devuelve vacío y no es un error de nombre.

### 2.2 `/-/metrics` y la lista blanca

Rails sirve sus métricas en `/-/metrics`, a través de Workhorse y Nginx, en el mismo puerto que la web. Para que no las lea cualquiera, GitLab solo responde a las IP de `gitlab_rails['monitoring_whitelist']`, que por defecto es `127.0.0.0/8`. A las demás les contesta **404**, no 403: oculta que el endpoint existe.

El compose del bootcamp abre los rangos privados desde la Semana 01, porque desde tu terminal y desde el contenedor de Prometheus las peticiones llegan con IP de la red de Docker. En producción se lista **solo** la IP del servidor de monitoreo (Semana 18, teoría 06).

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8888/-/metrics
# 200 en el laboratorio; 404 desde una IP fuera de la lista
```

### 2.3 Los exportadores, en la red del compose

Los demás componentes escuchan por defecto en `localhost` **dentro** del contenedor de GitLab: el Prometheus de fuera no llega. El compose los abre a `0.0.0.0`:

```ruby
prometheus['enable'] = false
alertmanager['enable'] = false
node_exporter['enable'] = true
node_exporter['listen_address'] = '0.0.0.0:9100'
redis_exporter['listen_address'] = '0.0.0.0:9121'
postgres_exporter['listen_address'] = '0.0.0.0:9187'
gitlab_exporter['listen_address'] = '0.0.0.0'
gitlab_exporter['listen_port'] = '9168'
gitlab_workhorse['prometheus_listen_addr'] = '0.0.0.0:9229'
sidekiq['listen_address'] = '0.0.0.0'
gitaly['configuration'] = { prometheus_listen_addr: '0.0.0.0:9236' }
```

`0.0.0.0` dentro del contenedor no es lo mismo que en tu máquina: ninguno de esos puertos está en la sección `ports:` del servicio `gitlab`, así que solo se alcanzan desde la red `bc-gitlab-network`. Es lo que dice la guía oficial de *external Prometheus*, que es la fuente de cada clave. Recuerda la regla de la Semana 18: una clave mal escrita en `gitlab.rb` no da error. Por eso la práctica 01 comprueba los targets uno por uno.

### 2.4 Leer `prometheus.yml`

```yaml
global:
  scrape_interval: 30s        # cada cuánto pregunta a cada target
  evaluation_interval: 30s    # cada cuánto evalúa las reglas

rule_files:
  - /etc/prometheus/plataforma/*.yml   # tus reglas, desde infra/plataforma

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['alertmanager:9093']

scrape_configs:
  - job_name: gitlab-rails
    metrics_path: /-/metrics
    static_configs:
      - targets: ['gitlab:8888']
  # …un job por componente
```

Cada `job_name` se convierte en la etiqueta `job` de todas las series que vienen de ahí, y `up{job="…"}` vale 1 si el último raspado funcionó. Ese `up` es la primera alerta de la práctica 03.

30 segundos es a propósito. Con 15 s el disco se llena el doble de rápido y en un laboratorio no hay nada que cambie en 15 s que importe. La retención es de **7 días** (`--storage.tsdb.retention.time=7d`): por eso la ventana de los SLO de la teoría 06 es de 7 días y no de 30.

### 2.5 Las métricas del runner

El runner no expone nada hasta que se le pide, con una línea en la sección global de `config.toml`:

```toml
listen_address = ":9252"
concurrent = 1
```

> [!WARNING]
> `listen_address` **no** se recarga en caliente, aunque el runner relea `config.toml` cada pocos segundos: hace falta reiniciar el contenedor. Comprobado con el runner 19.5.4: el archivo cambiado, el log diciendo que recargó la configuración y el puerto cerrado hasta el `docker restart`.

Con esto el target `gitlab-runner` pasa a `up` y aparecen `gitlab_runner_jobs`, `gitlab_runner_concurrent` y `gitlab_runner_request_concurrency_*`. El runner también avisa en su log cuando `request_concurrency=1` provoca esperas: es el mismo problema de la teoría 01 visto desde el otro lado.

---

## 3. Cómo se configura

Con el perfil levantado (práctica 01), el estado de todos los targets:

```bash
curl -s localhost:9090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job) \(.health) \(.lastError)"'
```

En la UI: `http://localhost:9090/targets`. Un target `down` trae el error exacto: `connection refused` es que el proceso no escucha ahí (la clave de `gitlab.rb`), `404` es la lista blanca y `context deadline exceeded` es que tarda más de `scrape_timeout`.

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Raspar solo `/-/metrics` | Ves Rails y no ves el `git clone` que pasa por Workhorse ni la cola de Sidekiq | Un job por componente |
| Publicar los puertos de los exportadores en el host | `node_exporter` y `postgres_exporter` cuentan demasiado de la máquina | Dejarlos en la red interna |
| Abrir `monitoring_whitelist` a `0.0.0.0/0` | `/-/metrics` dice nombres de controladores, rutas y volúmenes de uso | Solo la IP del Prometheus |
| `scrape_interval: 5s` "para ver más detalle" | Seis veces más datos y más carga en una instancia de 4 GB | 30 s; para depurar algo puntual, la consola de Prometheus sobre la serie cruda |

---

## 5. Trucos

- Buscar una métrica por trozo del nombre: `curl -s localhost:9090/api/v1/label/__name__/values | jq -r '.data[]' | grep queue`.
- Ver las etiquetas de una métrica sin traer los valores: `curl -s 'localhost:9090/api/v1/series?match[]=job_queue_duration_seconds_count' | jq '.data[0]'`.
- Lo que publica un componente, sin pasar por Prometheus: `docker compose exec gitlab curl -s localhost:9229/metrics | head`.

---

## 📚 Recursos Adicionales

- [Using an external Prometheus server](https://docs.gitlab.com/administration/monitoring/prometheus/#using-an-external-prometheus-server)
- [GitLab Prometheus metrics](https://docs.gitlab.com/administration/monitoring/prometheus/gitlab_metrics/)
- [GitLab Runner: monitoring](https://docs.gitlab.com/runner/monitoring/)

## ✅ Checklist de Verificación

- [ ] Los once targets de tu Prometheus en `up`
- [ ] Sabes qué componente mirar si el problema es un `git push` lento, y cuál si son los correos que no salen
- [ ] Sabes por qué `/-/metrics` responde 404 desde fuera de la lista blanca
- [ ] `gitlab_runner_jobs` aparece en Prometheus
