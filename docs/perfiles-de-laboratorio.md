# 🧪 Perfiles de Laboratorio

GitLab CE come unos 4 GB por sí solo. Añadir Kubernetes, un stack de observabilidad o seis contenedores de alta disponibilidad no cabe todo junto en 16 GB.

Por eso el laboratorio está partido en **perfiles de Docker Compose**. Cada semana declara el que necesita. Levantar el que no toca es la causa número uno de que la instancia se arrastre.

---

## Los perfiles

| Perfil | Qué levanta | Semanas | RAM aprox. | Estado |
|---|---|---|:--:|---|
| `base` | GitLab CE, GitLab Runner, cache de registry, `destino` (desde S14, 128 MB), `cache-s3` (desde S15, 256 MB) | Todas | ~5 GB | ✅ en `docker-compose.yml` |
| `observabilidad` | Prometheus, Alertmanager, Grafana, Loki, Alloy | 21 | +1,2 GB medidos | ✅ en `docker-compose.yml` |
| `sso` | Keycloak 26.8.2 (`localhost:8180`), proveedor OIDC de GitLab | 18, 26 | +0,6 GB | ✅ en `docker-compose.yml` |
| `ensayo` | Un segundo GitLab CE desechable (`gitlab-ensayo`, `localhost:8889`) en la versión de `ENSAYO_VERSION`, con su propia red | 18 (práctica 04), 22 (práctica 03) | ~4 GB, **sustituye** a `base` | ✅ en `docker-compose.yml` |
| `ha` | Praefect, 3 Gitaly, PostgreSQL primario y réplica, PgBouncer | 23 | +8 GB | ⬜ se añade al escribir la Semana 23 |

```bash
docker compose --profile base up -d
docker compose --profile observabilidad up -d     # se suma a base
docker compose --profile observabilidad down      # apaga solo ese perfil
```

> [!NOTE]
> El perfil `ha` está declarado aquí porque el presupuesto de memoria de todo el
> bootcamp depende de él, pero **todavía no existe en `docker-compose.yml`**: sus
> seis servicios se añaden en la tanda de la Semana 23, junto con el material que
> los explica. Hasta entonces, `docker compose --profile ha up -d` no levanta nada.

> [!IMPORTANT]
> **`observabilidad` y `ha` nunca se levantan a la vez.** Juntos superan los 16 GB y GitLab empieza a devolver 502 sin decirte por qué.

### Kubernetes no es un perfil

Desde la Semana 16, **k3d** crea un clúster fuera de Docker Compose que ejecuta los jobs de `app`; la 25 despliega en él. No hay perfil que lo cubra. Antes de levantarlo, apaga observabilidad:

```bash
docker compose --profile observabilidad down
k3d cluster create bootcamp --servers 1 --agents 1 --image rancher/k3s:v1.35.10-k3s1 \
  --network bc-gitlab-network --k3s-arg "--disable=traefik@server:*" \
  --kubeconfig-update-default=false --kubeconfig-switch-context=false
```

El comando completo, con el espejo de Docker Hub, está en la [práctica 01 de la Semana 16](../bootcamp/week-16-runners_en_kubernetes_y_finops/2-practicas/01-el-cluster.md). `--network bc-gitlab-network` es lo que deja a los pods llegar a `gitlab`, `cache-s3` y `registry-cache`. Si `k3d` no termina de arrancar y el log del server dice `inotify_init: too many open files`, sube `fs.inotify.max_user_instances` a 512.

---

## Presupuesto de memoria por semana

Las semanas que aprietan de verdad son cuatro, más los ensayos de la 18 y la 22. Estas son las cuentas y qué apagar en cada una.

### Semana 16 — Runners en Kubernetes (~11-12 GB)

`base` + k3d (1 server + 1 agent, ~1,5 GB medidos) + el gestor del runner (~50 MB) + un pod por job mientras dura.

Antes de empezar, baja el consumo de GitLab en `.env` y reconfigura:

```ruby
puma['worker_processes'] = 2
sidekiq['concurrency'] = 8
prometheus_monitoring['enable'] = false
```

Y crea el clúster pequeño, como arriba. Entre sesiones, `k3d cluster stop bootcamp` devuelve la memoria sin borrar nada.

### Semana 18 — Administración y actualizaciones

`base` + `sso` + k3d: unos 7 GB, cómodo. Keycloak tiene `mem_limit: 768m` y usa ~530 MB en marcha.

La práctica 04 levanta `ensayo`, un GitLab entero, y **no cabe junto al laboratorio**: se para todo antes y se vuelve a levantar después.

```bash
docker compose --profile base --profile sso stop && k3d cluster stop bootcamp
docker compose --profile ensayo up -d gitlab-ensayo
# ... el ensayo ...
docker compose --profile ensayo rm -sf gitlab-ensayo
docker volume rm bc-gitlab-ensayo-config bc-gitlab-ensayo-logs bc-gitlab-ensayo-data
docker compose --profile base --profile sso up -d && k3d cluster start bootcamp
```

> [!WARNING]
> El ensayo se borra **por nombre**. `docker compose down -v` borra los volúmenes de todos los servicios del compose, también los del laboratorio principal.

### Semana 21 — Observabilidad (~10 GB)

`base` + `observabilidad`. Es la combinación cómoda: cabe sin tocar nada, **con el clúster k3d parado**. Desde la Semana 16, los jobs de `app` corren en él: esta semana, antes de levantar observabilidad, haz la vuelta atrás de la práctica 03 de la Semana 16 (`docker-app` con `paused=false`, `k8s-app` con `paused=true`) y `k3d cluster stop bootcamp`. Al terminar, el relevo otra vez.

La retención de Loki está en 24 h y el scrape de Prometheus en 30 s a propósito. Subirlos llena el disco en un fin de semana.

Medido en diciembre de 2026 con GitLab `19.5.9`: los cinco contenedores del perfil suman unos 1,2 GB, casi la mitad Grafana. Las reglas, la configuración de Alertmanager y los paneles no viven en este repo sino en `observabilidad/` de `infra/plataforma`, montada con `OBSERVABILIDAD_DIR` (ver `.env.example`).

### Semana 22 — Backup y recuperación

`base`, con observabilidad y k3d parados cuando toca restaurar. La práctica 03 levanta `ensayo` con `ENSAYO_VERSION` en la versión del respaldo y `ENSAYO_REGISTRY=true`, y como en la 18 **sustituye** a `base`. Medido: 3,4 GB en marcha.

Aquí aprieta el disco, no la memoria: la práctica 04 copia los volúmenes antes de borrarlos. Ten unos 25 GB libres.

### Semana 23 — Alta disponibilidad (~13-14 GB, sin margen)

**La semana más ajustada del bootcamp.** `base` + `ha` son seis contenedores nuevos. El clúster k3d **no cabe**: como en la Semana 21, `docker-app` en servicio, `k8s-app` en pausa y `k3d cluster stop bootcamp`.

Obligatorio antes de empezar:

1. `docker compose --profile observabilidad down` — el stack de la S21 no puede estar levantado.
2. Apagar registry, Pages y el Prometheus interno de GitLab en la configuración de Omnibus.
3. Gitaly a 512 MB cada uno y `postgresql['shared_buffers'] = '128MB'`.
4. Repositorios de laboratorio **por debajo de 50 MB**. Si tu `app/` pesa más, la reconciliación de Praefect tarda de más.

Si tu máquina tiene exactamente 16 GB y algo más abierto (navegador con muchas pestañas, un IDE pesado), cierra antes. Aquí no hay holgura.

### Semana 25 — GitOps (~11 GB)

`base` + k3d + el agente + la app desplegada.

**Reutiliza el clúster de la Semana 16** en vez de crear uno nuevo, y ten observabilidad apagada.

---

## Comprobar dónde estás

```bash
docker compose ps                    # qué está levantado
docker stats --no-stream             # cuánta memoria come cada contenedor
docker compose exec gitlab /opt/lab/lab-health
```

Si GitLab devuelve 502 o el navegador se queda colgando, casi siempre es memoria. Mira `docker stats` antes de tocar nada más.

---

## Empezar de cero

Si la instancia queda inservible y prefieres reconstruirla:

```bash
docker compose --profile base --profile observabilidad down -v
docker compose --profile base up -d
```

> [!WARNING]
> `down -v` borra los volúmenes: **se pierde tu proyecto entero**, con su historia de issues, merge requests y pipelines. Ese histórico es el entregable del bootcamp. Haz backup primero (`/opt/lab/lab-backup`, y copia también `gitlab-secrets.json`) o asume que empiezas de nuevo desde la Semana 01.

---

[← Volver a docs](README.md)
