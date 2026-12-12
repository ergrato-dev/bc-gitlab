# Puma y Sidekiq por dentro

> Casi todo lo que hace GitLab pasa por dos procesos: Puma atiende a quien espera una respuesta, y Sidekiq hace lo que puede esperar. Cuando la instancia "va lenta", es casi siempre uno de los dos sin sitio libre.

## 🎯 Objetivos

- Explicar el modelo de procesos e hilos de Puma y de dónde sale la saturación
- Entender las colas de Sidekiq y la diferencia entre tiempo en cola y tiempo de ejecución
- Leer las métricas de los dos y decidir con números si hay que tocar su configuración
- Medir el efecto de los límites de peticiones de la Semana 18

---

## 1. Qué problema resuelve

El compose del bootcamp lleva, desde la Semana 01, un bloque comentado como "Tuning de laboratorio (S21 lo explica y lo ajusta)":

```ruby
puma['worker_processes'] = 2
puma['min_threads'] = 1
puma['max_threads'] = 4
sidekiq['concurrency'] = 10
```

Son números que alguien eligió para que GitLab cupiera en una máquina de 16 GB. Esta semana los mides. La regla es la de la Semana 18 con los límites de peticiones: **primero se mide, después se toca**.

---

## 2. Cómo funciona

### 2.1 Puma: procesos por hilos

Puma arranca un proceso maestro y `worker_processes` *workers*. Cada *worker* es un proceso Ruby con su propia copia de la aplicación en memoria (cientos de MB) y atiende con un *pool* de hilos, entre `min_threads` y `max_threads`.

Con 2 *workers* y 4 hilos, tu instancia atiende como mucho **8 peticiones a la vez**. La novena espera en el *socket* hasta que un hilo queda libre.

| Métrica | Qué dice |
|---|---|
| `puma_max_threads` | Hilos posibles por *worker* (suma: capacidad total) |
| `puma_pool_capacity` | Hilos **libres** ahora mismo |
| `puma_queued_connections` | Peticiones esperando un hilo: la saturación |
| `puma_running_workers` | *Workers* vivos |
| `ruby_process_resident_memory_bytes` | Memoria de cada proceso Ruby |

`sum(puma_max_threads) - sum(puma_pool_capacity)` son los hilos ocupados. Si se acercan a `sum(puma_max_threads)` y `puma_queued_connections` pasa de cero de forma sostenida, Puma está saturado: es la alerta `PumaSaturado` de la práctica 03.

**Más hilos no es gratis.** Ruby tiene un bloqueo global (GVL): dos hilos del mismo proceso no ejecutan Ruby a la vez, solo se alternan mientras uno espera a la base de datos o a Gitaly. Por eso GitLab recomienda pocos hilos por *worker* y escalar con *workers*, que cuestan memoria. En el laboratorio, con 19.5.9, cada *worker* marca unos 1,1 GB de memoria residente (`ruby_process_resident_memory_bytes`, 12 de diciembre de 2026); parte es memoria compartida con el maestro, así que el coste real de uno más es menor, pero del orden de cientos de MB. Es la cuenta que cierra el presupuesto de la Semana 23.

### 2.2 Sidekiq: colas y concurrencia

Todo lo que no tiene que terminar antes de responder va a Sidekiq: crear la incidencia de una alerta, procesar un *webhook*, enviar un correo, borrar artefactos caducados, actualizar el estado de un pipeline. Rails deja el trabajo en Redis y responde; Sidekiq lo recoge con `concurrency` hilos.

| Métrica | Qué dice |
|---|---|
| `sidekiq_jobs_enqueued_size` | Trabajos esperando, por cola |
| `sidekiq_running_jobs` | Trabajos en ejecución |
| `sidekiq_jobs_queue_duration_seconds` | Cuánto esperó cada trabajo antes de empezar |
| `sidekiq_jobs_completion_seconds` | Cuánto tardó en ejecutarse |
| `sidekiq_jobs_failed_total` | Fallos |
| `gitlab_sli_sidekiq_queueing_apdex_*` | El SLI de GitLab: trabajos que empezaron a tiempo según su urgencia |

**Tiempo en cola y tiempo de ejecución son problemas distintos.** Si los trabajos esperan mucho pero se ejecutan rápido, falta concurrencia. Si esperan poco y tardan mucho, el problema está dentro del trabajo (la base de datos, Gitaly, una llamada HTTP de un *webhook*) y más hilos solo lo empeoran.

### 2.3 Lo que se ve cuando Sidekiq se para

En la práctica 03 paras Sidekiq a propósito. Rails sigue respondiendo: la web carga, la API contesta, `/-/health` da 200. Lo que deja de pasar es todo lo diferido. Dos ejemplos comprobados en 19.5.9:

- La alerta que envía Alertmanager **entra** en GitLab con Sidekiq parado: el *endpoint* de la integración la guarda dentro de la petición.
- La incidencia que esa alerta tendría que abrir **no aparece** hasta que Sidekiq vuelve: se crea en un trabajo de Sidekiq.

Desde fuera, la instancia "funciona". Es el peor tipo de fallo y la razón de que la primera alerta sea `up == 0` para cada componente, no solo para la web.

### 2.4 Los límites de peticiones, medidos

La Semana 18 dejó los *rate limits* con un aviso: "medir antes y ajustar después". La respuesta de GitLab cuando se pasa un límite es un **429**, y Workhorse lo cuenta:

```promql
sum by (route) (rate(gitlab_workhorse_http_requests_total{code="429"}[1h]))
```

Una semana de esta consulta en cero dice que los límites no molestan a nadie. Si un runner o el auditor de la Semana 17 aparecen aquí, el límite está mal puesto o el cliente está mal hecho: el log de Loki dice cuál (teoría 05).

---

## 3. Cómo se configura

Los valores viven en `GITLAB_OMNIBUS_CONFIG`, dentro del compose. Cambiarlos es editar el compose y recrear el contenedor (`docker compose up -d gitlab`), y después medir **una semana** antes de dar el cambio por bueno.

Una tabla para decidir:

| Lo que ves | Qué significa | Qué tocar |
|---|---|---|
| `puma_queued_connections` > 0 sostenido, CPU libre | Faltan hilos o *workers* | `worker_processes` +1, si cabe en memoria |
| Hilos ocupados al máximo, CPU al 100 % | La máquina no da más | Nada en Puma: más CPU, o menos carga |
| Sidekiq: cola creciendo, ejecución rápida | Falta concurrencia | `sidekiq['concurrency']` |
| Sidekiq: cola pequeña, ejecución lenta | El trabajo es lento | Buscar el trabajo en Loki; no tocar concurrencia |
| Memoria disponible bajando con cada día | Fuga o crecimiento de los *workers* | Puma reinicia *workers* que pasan su límite de memoria; mirar `ruby_process_resident_memory_bytes` |

> [!NOTE]
> `node_memory_MemAvailable_bytes` es la memoria **de la máquina** (la VM de WSL o tu Linux), no la del contenedor: `node_exporter` dentro de un contenedor lee `/proc/meminfo` del núcleo compartido. Para el contenedor, `docker stats`.

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Subir `max_threads` a 16 "para atender más" | Con el GVL, más hilos esperan más y la latencia sube | Pocos hilos, más *workers* si hay memoria |
| Subir la concurrencia de Sidekiq porque "va lento" | Si el trabajo es lento por la base de datos, la satura más | Separar cola de ejecución antes de tocar |
| Ajustar con una sola medida | Un pico de un minuto no es el patrón de la semana | Una semana de datos, y el cambio con su fecha en un issue |
| Mirar solo `/-/health` | Sidekiq parado da 200 | `up` de cada componente y la cola |

---

## 5. Trucos

- `docker compose exec gitlab gitlab-ctl status sidekiq` y `gitlab-ctl tail sidekiq` para ver si procesa en tiempo real.
- `sum by (queue) (sidekiq_jobs_enqueued_size) > 0` en Prometheus dice qué cola crece; el nombre de la cola dice qué parte de GitLab se atasca.

---

## 📚 Recursos Adicionales

- [Puma](https://docs.gitlab.com/administration/operations/puma/)
- [Sidekiq](https://docs.gitlab.com/administration/sidekiq/)

## ✅ Checklist de Verificación

- [ ] Sabes cuántas peticiones simultáneas atiende tu instancia y por qué
- [ ] Sabes distinguir en Prometheus un Sidekiq que espera de uno que tarda
- [ ] Has buscado los 429 de la última semana
- [ ] Sabes qué no ves desde fuera cuando Sidekiq se para
