# Práctica 01 — Encender la observabilidad

> Haces sitio en la memoria, levantas el perfil `observabilidad` con la configuración en tu propio `infra/plataforma`, compruebas que Prometheus llega a los once componentes, enciendes las métricas del runner y dejas el camino de las alertas abierto hasta GitLab: Prometheus, Alertmanager y la integración del proyecto.

**Duración estimada**: 65 min
**Prerrequisitos**: Semana 18 completada (`infra/plataforma` existe, con `main` protegida) · Teoría [01](../1-teoria/01-que-mirar-y-por-que.md), [02](../1-teoria/02-las-metricas-de-gitlab.md) y [07](../1-teoria/07-alertas-que-llegan-a-gitlab.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | El clúster k3d parado y `docker-app` en servicio | Memoria libre |
| 2 | Tu clon del bootcamp con el compose de esta semana | `docker compose config` |
| 3 | `observabilidad/` en `infra/plataforma` con el esqueleto | El árbol en `main` |
| 4 | `.env` apuntando a tu `observabilidad/` y GitLab sin su Prometheus interno | `gitlab-ctl status` |
| 5 | El perfil levantado | Diez targets en `up` |
| 6 | El runner exponiendo métricas | Once targets en `up` |
| 7 | La primera regla: `ComponenteCaido` | La regla cargada en Prometheus |
| 8 | La integración Prometheus de GitLab y la creación de incidencias | `integraciones-de-alertas` (la mitad) |
| 9 | Alertmanager entregando a GitLab | `alertmanager-sin-token` |

---

## Paso 1: Hacer sitio

**Por qué**: el perfil `observabilidad` suma unos 1,2 GB y cabe con `base`, pero **no** con el clúster k3d de la Semana 16 encendido (ver [perfiles](../../../docs/perfiles-de-laboratorio.md)). Antes de pararlo, los jobs de `app` tienen que volver a `docker-app`: es la vuelta atrás de la práctica 03 de la Semana 16. Al terminar la semana se hace el relevo al revés.

**Con la UI**: `Admin → CI/CD → Runners`. En `docker-app`, *Resume*; en `k8s-app`, *Pause*.

**Con `glab`**:

```bash
cd /ruta/a/tu/clon/bc-gitlab
glab api "runners/all?per_page=100" | jq -r '.[] | "\(.id) \(.description) paused=\(.paused)"'
glab api --method PUT "runners/<id-de-docker-app>" -f paused=false
glab api --method PUT "runners/<id-de-k8s-app>" -f paused=true
k3d cluster stop bootcamp
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}'
```

**Verifica**: `docker-app` con `paused=false`, `k8s-app` con `paused=true`, y ningún contenedor `k3d-bootcamp-*` en `docker stats`. Anota la memoria del contenedor de GitLab junto a la línea base de la Semana 01.

---

## Paso 2: El compose de esta semana

**Por qué**: el perfil `observabilidad` cambia esta semana. Prometheus 3.16, Alertmanager nuevo, Alloy en lugar de Promtail, los puertos solo en `127.0.0.1`, y la configuración de GitLab que apaga su Prometheus interno y abre los exportadores a la red del compose (teoría 02, apartado 2.3).

```bash
cd /ruta/a/tu/clon/bc-gitlab
git pull --ff-only
diff .env.example .env
```

Añade a tu `.env` lo que falte de la sección de observabilidad de `.env.example`, y cambia `GRAFANA_PASSWORD`:

```bash
openssl rand -hex 24
# pega el resultado en GRAFANA_PASSWORD= de .env
```

**Verifica**:

```bash
docker compose --profile observabilidad config --services
# prometheus, alertmanager, grafana, loki, alloy (y los de base)
```

---

## Paso 3: `observabilidad/` en `infra/plataforma`

**Por qué**: las reglas, la configuración de Alertmanager y los paneles son de tu plataforma, no del bootcamp. Viven en `infra/plataforma` con su merge request y su pipeline, igual que las políticas de `infra/entornos` en la Semana 20. El compose los monta desde tu clon. Empiezas copiando el esqueleto vacío del bootcamp.

```bash
cd /ruta/a/tus/clones/plataforma && git switch main && git pull --ff-only
git switch -c observabilidad
cp -r /ruta/a/tu/clon/bc-gitlab/monitoring/plataforma observabilidad
rm observabilidad/README.md
find observabilidad -type f
```

`observabilidad/alertmanager/alertmanager.yml` del esqueleto recibe las alertas y no las manda a ningún sitio. La práctica 03 lo cambia.

**Verifica**: `find` lista `prometheus/.gitkeep`, `grafana/.gitkeep` y `alertmanager/alertmanager.yml`.

---

## Paso 4: Apuntar el laboratorio a tu clon

**Por qué**: `OBSERVABILIDAD_DIR` es la ruta que el compose monta en Prometheus, Alertmanager y Grafana. Tiene que ser **absoluta**: el compose resuelve las relativas desde su propia carpeta, no desde la tuya.

```bash
cd /ruta/a/tu/clon/bc-gitlab
sed -i "s#^OBSERVABILIDAD_DIR=.*#OBSERVABILIDAD_DIR=/ruta/a/tus/clones/plataforma/observabilidad#" .env
grep OBSERVABILIDAD_DIR .env
```

Y GitLab, con su nueva configuración. **Recrear el contenedor no borra datos** (están en los volúmenes), pero reinicia la instancia: unos 3 minutos.

```bash
docker compose up -d gitlab
docker compose exec gitlab gitlab-ctl status | cut -d: -f1-2
```

**Verifica**: `node-exporter`, `gitlab-exporter`, `redis-exporter` y `postgres-exporter` en `run`; **ni** `prometheus` **ni** `alertmanager` en la lista. Si siguen, el contenedor no se recreó: `docker compose up -d --force-recreate gitlab`.

---

## Paso 5: Levantar el perfil

**Por qué**: con todo en su sitio, el perfil arranca. Prometheus empieza a raspar en el primer intervalo; Alloy, a leer logs.

```bash
docker compose --profile observabilidad up -d
sleep 60
curl -s localhost:9090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job) \(.health) \(.lastError)"'
```

**Con la UI**: `http://localhost:9090/targets`.

**Verifica**: diez targets en `up` y uno, `gitlab-runner`, en `down` con `connection refused`: el runner aún no expone nada. Y Loki recibiendo:

```bash
curl -s -G localhost:3100/loki/api/v1/label/componente/values | jq -c .data
# ["alertmanager","gitaly",…,"gitlab-rails","gitlab-workhorse",…,"sidekiq",…]
```

Si falta `sidekiq`, Alloy no está leyendo `*/current`: tu clon del bootcamp no tiene el `config.alloy` de esta semana.

---

## Paso 6: Las métricas del runner

**Por qué**: el runner es la mitad de la experiencia de CI y hasta ahora solo lo veías por la API. `listen_address` en la sección global de `config.toml` abre el puerto 9252 dentro de la red del compose.

```bash
docker compose exec gitlab-runner sh -c \
  'grep -q "^listen_address" /etc/gitlab-runner/config.toml || sed -i "1i listen_address = \":9252\"" /etc/gitlab-runner/config.toml; head -3 /etc/gitlab-runner/config.toml'
docker compose restart gitlab-runner
```

> [!WARNING]
> El runner relee `config.toml` cada pocos segundos, pero `listen_address` no se aplica sin reiniciar. Sin el `restart`, el target sigue en `down` aunque el archivo esté bien.

**Verifica**:

```bash
sleep 45
curl -s localhost:9090/api/v1/targets | jq -r '.data.activeTargets[] | select(.labels.job=="gitlab-runner") | .health'
# up
curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=gitlab_runner_concurrent' | jq -r '.data.result[0].value[1]'
```

Anota el `concurrent`. Lo vas a necesitar en la práctica 03.

---

## Paso 7: La primera regla

**Por qué**: antes de los SLO, lo mínimo: saber cuándo un componente deja de responder. `up == 0` durante dos minutos es la alerta que sigue funcionando cuando todo lo demás falla, incluso sin tráfico.

```bash
cd /ruta/a/tus/clones/plataforma
cat > observabilidad/prometheus/componentes.yml <<'EOF'
# Lo que tiene que estar vivo para que los SLO signifiquen algo.
groups:
  - name: componentes
    rules:
      - alert: ComponenteCaido
        expr: up == 0
        for: 2m
        labels:
          severity: critical
        annotations:
          title: "{{ $labels.job }} no responde"
          description: "Prometheus no puede raspar {{ $labels.instance }} desde hace 2 minutos."
          runbook: "docs/slo.md#runbooks"
EOF
rm observabilidad/prometheus/.gitkeep
docker run --rm --entrypoint promtool -v "$PWD/observabilidad/prometheus:/r:ro" \
  prom/prometheus:v3.16.0 check rules /r/componentes.yml
curl -s -X POST localhost:9090/-/reload
```

`/-/reload` funciona porque el compose arranca Prometheus con `--web.enable-lifecycle`; es la forma de cargar reglas sin reiniciar.

**Verifica**:

```bash
curl -s localhost:9090/api/v1/rules | jq -r '.data.groups[] | "\(.name) \(.rules | length)"'
# componentes 1
```

Sube la rama y abre la merge request. Todavía no hay pipeline que la valide: llega en la práctica 03.

```bash
git add observabilidad
git commit -m "feat(observabilidad): esqueleto y alerta de componente caído"
git push -u origin observabilidad
glab mr create --fill --target-branch main
```

`main` de `infra/plataforma` está protegida desde la Semana 18: todo entra por merge request. Fusiónala (`glab mr merge`).

---

## Paso 8: La integración de GitLab

**Por qué**: GitLab recibe las alertas de Alertmanager en la integración *Prometheus* del proyecto. Es Free; una segunda integración del mismo tipo sería Premium (teoría 07, apartado 2.7).

**Con la UI**: `infra/plataforma → Settings → Monitor → Alerts → Add new integration`, tipo **Prometheus**, *Active*, **Save integration**. En la pestaña *View credentials* están la URL y el token.

**Con `glab`** (el token va directo a un archivo, sin pasar por la pantalla):

```bash
cd /ruta/a/tu/clon/bc-gitlab
( umask 077; glab api graphql -f query='mutation { prometheusIntegrationCreate(input: {
  projectPath: "<grupo>/infra/plataforma", active: true }) { errors integration { url token } } }' \
  > /tmp/integracion.json )
jq -r '.data.prometheusIntegrationCreate.integration.url' /tmp/integracion.json
( umask 077; jq -j '.data.prometheusIntegrationCreate.integration.token' /tmp/integracion.json \
  > monitoring/credenciales/gitlab-alertas )
chmod 644 monitoring/credenciales/gitlab-alertas
rm /tmp/integracion.json
git status --short monitoring/
```

`monitoring/credenciales/` lleva su propio `.gitignore` que lo excluye todo: `git status` no enseña el archivo. El `chmod 644` es porque Alertmanager corre con otro usuario dentro de su contenedor y tiene que poder leerlo; la carpeta es tuya y no sale de tu máquina.

Y que cada alerta abra una incidencia: `Settings → Monitor → Alerts → Alert settings`, marca **Create an incident** y deja marcada **Automatically close associated incident**. **Save changes**. Esta opción no tiene API: es de las pocas cosas de la semana que solo se hacen en la UI.

**Verifica**:

```bash
glab api graphql -f query='{ project(fullPath: "<grupo>/infra/plataforma") {
  alertManagementIntegrations { nodes { name type active } } } }' | jq -c '.data.project.alertManagementIntegrations.nodes'
# [{"name":"Prometheus","type":"PROMETHEUS","active":true}]
```

---

## Paso 9: Alertmanager

**Por qué**: el esqueleto de Alertmanager recibe y no envía. Con la URL del paso 8 entrega a GitLab, agrupa por alerta y SLO, y calla las alertas de SLO cuando Rails está caído (teoría 07, apartado 2.2).

```bash
cd /ruta/a/tus/clones/plataforma && git switch -c alertmanager-gitlab
```

`observabilidad/alertmanager/alertmanager.yml`, con la URL del paso 8 cambiando `localhost:8888` por `gitlab:8888` (Alertmanager llega a GitLab por la red del compose):

```yaml
# Alertmanager de la plataforma (Semana 21). Entrega todo a la integración
# Prometheus de infra/plataforma, que abre la alerta (y la incidencia) en GitLab.
# El token NO va aquí: está en monitoring/credenciales/ del laboratorio.
route:
  receiver: gitlab
  group_by: [alertname, slo]
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h

receivers:
  - name: gitlab
    webhook_configs:
      - url: http://gitlab:8888/<grupo>/infra/plataforma/alerts/notify/prometheus/<id>.json
        send_resolved: true
        http_config:
          authorization:
            type: Bearer
            credentials_file: /etc/alertmanager/credenciales/gitlab-alertas

# Mientras la plataforma entera está caída, avisar de cada SLO es ruido.
inhibit_rules:
  - source_matchers: [alertname = ComponenteCaido, job = "gitlab-rails"]
    target_matchers: [slo =~ ".+"]
```

```bash
docker run --rm --entrypoint amtool -v "$PWD/observabilidad/alertmanager:/a:ro" \
  prom/alertmanager:v0.35.0 check-config /a/alertmanager.yml
git add observabilidad/alertmanager && git commit -m "feat(observabilidad): Alertmanager entrega a GitLab"
git push -u origin alertmanager-gitlab && glab mr create --fill --target-branch main
```

Tras fusionar, con tu clon en `main`:

```bash
git switch main && git pull --ff-only
curl -s -X POST localhost:9093/-/reload
curl -s localhost:9093/api/v2/status | jq -r '.config.original' | grep -A3 webhook_configs
```

**Verifica**: la URL de tu integración en la configuración que enseña Alertmanager, y `credentials_file` en lugar de un token. La primera alerta de verdad llega en la práctica 03, cuando pares Sidekiq.

---

## ✅ Resultado

- [ ] El clúster k3d parado y los jobs de `app` en `docker-app`
- [ ] GitLab sin Prometheus ni Alertmanager internos, con los exportadores en marcha
- [ ] Once targets en `up` en tu Prometheus
- [ ] Loki recibiendo de Rails, Workhorse, Sidekiq y Gitaly
- [ ] `observabilidad/` en `main` de `infra/plataforma` con `ComponenteCaido`
- [ ] La integración Prometheus activa, *Create an incident* marcada y Alertmanager entregando a GitLab con el token fuera de Git

```bash
./scripts/verificar-semana.sh 21
```

Pasa `alertmanager-sin-token`. `integraciones-de-alertas` espera también a la integración HTTP de la práctica 04.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| Prometheus no arranca: `error loading config` | `OBSERVABILIDAD_DIR` relativa o mal escrita: Docker creó una carpeta vacía | Ruta absoluta; `docker compose --profile observabilidad up -d --force-recreate` |
| `node` en `down`, `connection refused` | Falta `node_exporter['enable'] = true`: sin el Prometheus interno no arranca solo | El compose de esta semana; recrear `gitlab` |
| Todos los targets de `gitlab` en `down` | GitLab arrancando todavía | Esperar a `healthy` en `docker compose ps` |
| `gitlab-rails` en `down` con `404` | La IP de Prometheus fuera de `monitoring_whitelist` | Los rangos privados del compose (teoría 02) |
| Grafana no arranca: `Datasource provisioning error: data source not found` | Un volumen `bc-gitlab-grafana` de una prueba anterior con otros `uid` | Borrar el volumen pierde los usuarios, preferencias y paneles hechos a mano en la UI: exporta antes lo que no esté en Git. Después, `docker compose --profile observabilidad rm -sf grafana && docker volume rm bc-gitlab-grafana` y volver a levantar: los paneles están en Git |
| GitLab responde 502 al levantar el perfil | Falta memoria: k3d sigue encendido | Paso 1 |
| `gitlab-runner` sigue en `down` | Falta el reinicio | `docker compose restart gitlab-runner` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 08 — Del síntoma a la causa](../1-teoria/08-del-sintoma-a-la-causa.md) | [Práctica 02 — Paneles y logs](02-paneles-y-logs.md) |
