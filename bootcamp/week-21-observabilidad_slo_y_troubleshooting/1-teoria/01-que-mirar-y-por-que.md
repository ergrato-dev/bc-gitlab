# Qué mirar y por qué

> Hasta ahora sabías que la instancia funcionaba porque nadie se quejaba. Esta semana lo sabes antes que nadie, y sabes decir cuánto puede fallar antes de que importe.

## 🎯 Objetivos

- Distinguir métricas, logs y alertas, y saber qué pregunta responde cada uno
- Elegir qué mirar de una plataforma con las cuatro señales doradas, sin medirlo todo
- Explicar por qué el laboratorio apaga el Prometheus que trae GitLab y pone uno fuera
- Saber qué parte de la observabilidad de GitLab es de pago y qué usa este bootcamp en su lugar

---

## 1. Qué problema resuelve

Un martes, a media mañana, un compañero escribe: "los pipelines tardan una eternidad". Abres GitLab y carga. Abres el último pipeline y está en verde. Para ti, todo funciona.

Pero el compañero tiene razón. Desde la Semana 19, `app` lanza cuatro escáneres en paralelo y desde la 20 añade `politicas`, `sbom` y `firmar`. El runner tiene `concurrent = 1`: los jobs no fallan, esperan su turno. `politicas` pasó **102 segundos** en cola antes de empezar a ejecutarse, y nadie lo vio porque ese tiempo no sale en ningún sitio que mires por costumbre.

Ese es el problema de esta semana. Lo que no se mide no existe, y lo que se mide sin un umbral tampoco: un número sin un "a partir de aquí está mal" es decoración.

---

## 2. Cómo funciona

### 2.1 Tres herramientas, tres preguntas

| Herramienta | Pregunta que responde | Ejemplo en tu plataforma | Coste |
|---|---|---|---|
| **Métricas** (Prometheus) | ¿Cuánto? ¿Con qué frecuencia? ¿Está empeorando? | 0,3 peticiones/s con código 200, p95 de 480 ms | Barato: números agregados cada 30 s |
| **Logs** (Loki) | ¿Qué pasó exactamente con *esta* petición? | La línea de `production_json.log` con su `correlation_id`, su usuario y su duración | Caro: una línea por evento |
| **Alertas** (Alertmanager → GitLab) | ¿Tengo que hacer algo ahora? | "El 5 % del presupuesto semanal se va en una hora" | Lo caro es equivocarse: ruido o silencio |

Las métricas te dicen **que** algo va mal. Los logs, **qué** fue. Las alertas, **cuándo** te toca mirar. Las trazas distribuidas (*tracing*) serían una cuarta herramienta; GitLab las emite con Jaeger/OpenTelemetry, pero en una sola instancia el `correlation_id` de los logs cubre casi lo mismo, y es lo que usa esta semana.

### 2.2 Las cuatro señales doradas

No hace falta medir todo. El libro de SRE de Google propone cuatro señales para cualquier servicio que atiende peticiones, y con ellas basta para empezar:

| Señal | Qué es | En GitLab |
|---|---|---|
| **Latencia** | Cuánto tarda en responder. Separando las respuestas buenas de los errores: un 500 rápido no es buena latencia | `gitlab_workhorse_http_request_duration_seconds`, el Apdex de Rails |
| **Tráfico** | Cuánta demanda hay | `gitlab_workhorse_http_requests_total`, jobs por minuto |
| **Errores** | Qué fracción falla | `gitlab_sli_rails_request_error_total`, códigos 5xx |
| **Saturación** | Cuánto le queda antes de llenarse | Hilos libres de Puma, cola de Sidekiq, jobs esperando runner |

La saturación es la que avisa *antes*. Un Puma con todos los hilos ocupados todavía responde; la siguiente petición, ya no.

### 2.3 Por qué un Prometheus fuera de GitLab

Omnibus trae su propio Prometheus, ya configurado, que raspa todos los componentes. Hasta esta semana estaba encendido en tu laboratorio y no lo mirabas. El perfil `observabilidad` lo apaga (`prometheus['enable'] = false`) y pone otro en un contenedor aparte. Tres motivos:

1. **Si GitLab cae, su Prometheus cae con él.** Justo cuando más falta hace la historia de los últimos minutos, desaparece. Un monitor que vive dentro de lo que vigila no puede avisar de su muerte.
2. **Las reglas y los paneles son tuyos y van en Git.** Los de Omnibus se configuran en `gitlab.rb`; los tuyos viven en `infra/plataforma`, con merge request, pruebas y pipeline, como todo lo demás desde la Semana 07.
3. **Un solo Prometheus para todo.** GitLab, el runner y Alertmanager: todo raspado desde el mismo sitio. La Semana 23 no lo amplía: su cluster se vigila con un script, y raspar Praefect queda como opción.

Lo que **no** se apaga son los exportadores: `node_exporter`, `gitlab-exporter`, los de Redis y PostgreSQL, y las métricas que exponen Workhorse, Sidekiq, Gitaly y Rails. El Prometheus de fuera los raspa por la red del compose (teoría 02).

> [!NOTE]
> Con `prometheus['enable'] = false`, Omnibus deja de arrancar `node_exporter` salvo que se pida explícitamente con `node_exporter['enable'] = true`. Comprobado en 19.5.9: sin esa línea, el target `node` sale `down` con `connection refused`.

### 2.4 El stack del laboratorio

![El stack de observabilidad del laboratorio](../0-assets/01-el-stack-de-observabilidad.svg)

| Servicio | Versión | Para qué | Memoria medida |
|---|---|---|--:|
| Prometheus | 3.16.0 | Raspa, guarda 7 días y evalúa las reglas | ~320 MB |
| Alertmanager | 0.35.0 | Agrupa, silencia y entrega las alertas a GitLab | ~30 MB |
| Grafana | 13.3.3 | Paneles sobre Prometheus y Loki | ~500 MB |
| Loki | 3.7.10 | Guarda los logs 24 h | ~175 MB |
| Alloy | 1.22.0 | Lee los logs de GitLab y los envía a Loki | ~150 MB |

Unos **1,2 GB** en total, medidos con `docker stats` el 12 de diciembre de 2026. Promtail, el agente que traía Loki, dejó de mantenerse en 2026 y sus imágenes ya no siguen a las de Loki: lo sustituye **Grafana Alloy**, que hace lo mismo con otra sintaxis (teoría 05).

Todos los puertos escuchan solo en `127.0.0.1`. Prometheus, Alertmanager y Loki no tienen autenticación propia, y Alertmanager 0.34.1 y anteriores tenían un aviso de lectura cruzada entre orígenes en su API (corregido en 0.34.2). Que no se pueda llegar a ellos desde la red es la primera defensa.

---

## 3. Lo que GitLab ofrece y lo que cuesta

| Feature | Tier | Qué usa este bootcamp |
|---|---|---|
| Paneles de métricas dentro de GitLab (*Metrics dashboard*) | Eliminado en GitLab 16.0 | Grafana |
| GitLab Observability: trazas, métricas y logs de **tus aplicaciones** por OpenTelemetry, vistos en la UI de GitLab | **Free** en todos los tiers mientras sea beta (desde 19.5; experimento desde 18.1). En autogestionado es una aplicación aparte: una máquina de 8 GB como mínimo y 100 GB de disco (comprobado el 12 de diciembre de 2026) | No cabe en el laboratorio de 16 GB. Este bootcamp observa **la instancia**, no las aplicaciones: Prometheus, Loki y Grafana |
| Alertas (*Alert management*) e incidencias (*Incidents*) | **Free** | Las usas en la práctica 03 |
| Integración HTTP para recibir alertas | **Free**: una por proyecto. Varias: Premium | Una, para el escaneo nocturno |
| Integración Prometheus para recibir alertas | **Free** | La de Alertmanager |
| Políticas de escalado y guardias (*Escalation policies*, *On-call schedules*) | Premium | El enrutado de Alertmanager y `docs/slo.md` |
| Métricas de la instancia en `/-/metrics` y los exportadores | **Free** | Las raspa tu Prometheus |

La alerta y la incidencia son gratis y viven en GitLab: eso permite que el autograding compruebe por API que una alerta llegó, se resolvió y abrió una incidencia.

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un panel con cuarenta gráficas "por si acaso" | Nadie sabe cuál mirar a las tres de la mañana | Empezar por las cuatro señales y los SLO; añadir una gráfica cuando responda una pregunta concreta |
| Alertar por cada métrica que se mueve | La gente silencia el canal y la alerta de verdad se pierde | Alertar por síntomas que nota el usuario (SLO), no por causas (CPU al 80 %) |
| El monitor dentro de lo monitorizado | Cae con la instancia | Prometheus fuera del contenedor de GitLab |
| Paneles hechos a clics y nunca exportados | Se pierden con el volumen de Grafana | El JSON en `infra/plataforma`, aprovisionado, sin edición desde la UI |
| Publicar los puertos de Prometheus o Loki en todas las interfaces | Cualquiera en tu red lee tus métricas y tus logs, con usuarios y rutas | `127.0.0.1:9090`, como el compose del bootcamp |

---

## 5. Trucos

- `docker compose exec gitlab gitlab-ctl status` da la foto de qué está vivo dentro de la instancia. Es el primer comando de casi cualquier incidente.
- Para la línea base de memoria que anotaste en la Semana 01, `docker stats --no-stream`. Compárala ahora: GitLab sigue en torno a 4 GB y el stack suma 1,2 GB.

---

## 📚 Recursos Adicionales

- [Site Reliability Engineering, capítulo 6: Monitoring Distributed Systems](https://sre.google/sre-book/monitoring-distributed-systems/) — de aquí salen las cuatro señales
- [GitLab: Monitoring GitLab with Prometheus](https://docs.gitlab.com/administration/monitoring/prometheus/)

## ✅ Checklist de Verificación

- [ ] Sabes qué pregunta responde cada una de las tres herramientas
- [ ] Puedes nombrar una métrica de GitLab para cada señal dorada
- [ ] Sabes por qué el Prometheus de la plataforma vive fuera del contenedor de GitLab
- [ ] Sabes qué partes de alertas e incidencias son Free y cuáles Premium
