# Rúbrica de Evaluación — Semana 21

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Condición para evaluar:** la entrega incluye `USO-IA.md` completo, según la
> [política de uso de IA](../../docs/uso-de-ia.md). Si falta, se devuelve sin nota y se puede corregir una vez. Ocultar
> el uso de IA se trata como plagio. Declararlo no baja la nota.
<!-- uso-ia:fin -->

## 📊 Distribución de Evidencias

| Tipo | Peso | Instrumento | Quién juzga |
|---|:--:|---|---|
| 🧠 Conocimiento | 30% | 10 preguntas conceptuales, 10 pts cada una | Autoevaluación |
| 💪 Desempeño | 40% | Las 4 prácticas, 10 pts cada una | La API de tu instancia |
| 📦 Producto | 30% | La capa 21 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Un compañero propone alertar cuando la CPU de la máquina pase del 80 %. ¿Por qué no es un buen SLI, qué alertarías en su lugar, y para qué sí sirve la CPU? |
| 2 | Pones `prometheus['enable'] = false` en el Omnibus y `node` aparece caído en tu Prometheus externo. ¿Por qué, y por qué los exportadores escuchan en `0.0.0.0` sin quedar expuestos fuera de la máquina? |
| 3 | `histogram_quantile(0.95, …)` sobre la latencia de Workhorse da 9,6 s, y ninguna petición tardó más de 3 s. ¿Qué pasa, y por qué el SLO de CI usa el cubo `le="60.0"` en lugar de un percentil? |
| 4 | Las peticiones esperan en Puma. ¿Qué métricas lo confirman, por qué subir `workers` en tu máquina de 16 GB es la última opción, y qué mirarías antes? |
| 5 | Quieres buscar en Loki las peticiones de un usuario concreto. ¿Por qué el usuario no debe ser una etiqueta de Alloy, y cómo lo buscas entonces? |
| 6 | Tu SLO de disponibilidad es 99,5 % en 7 días. ¿Cuántos minutos de errores totales caben en el presupuesto, de dónde sale el factor 8,4 de la alerta urgente, y para qué sirve la ventana corta de 5 min? |
| 7 | Paras Sidekiq. La alerta llega a GitLab, pero la incidencia no aparece hasta que lo arrancas. ¿Por qué? ¿Qué dice eso de usar el mismo GitLab para avisar de sus propios fallos? |
| 8 | El escaneo nocturno convierte el SBOM de SPDX a CycloneDX antes de pasarlo a Trivy. ¿Qué pasa sin la conversión, y por qué es peor que un error? |
| 9 | El escaneo envía la alerta cada noche que hay CVE sin aceptar. ¿Por qué no hay una alerta nueva cada noche, qué la resuelve, y por qué un 400 al resolver no rompe el job? |
| 10 | `ColaDeJobsQuemaRapida` salta todas las horas y nadie hace nada. ¿Qué dice la política de presupuesto que toca, y por qué bajar el objetivo sin más es peor que quitar la alerta? |

<details>
<summary><strong>Respuestas</strong></summary>

**1.** La CPU es una causa posible, no un síntoma: al 90 % la instancia puede responder bien, y al 30 % puede estar dando 502 porque Gitaly no contesta. Nadie nota la CPU; nota los errores, la lentitud y los jobs que no arrancan. Por eso los SLO miden errores de Rails, latencia y espera de jobs. La CPU sirve después, para buscar la causa cuando un SLO ya se está quemando, y en los paneles de capacidad.

**2.** `prometheus_monitoring['enable']` controla los exportadores, pero `node_exporter` se activa por defecto solo cuando el Prometheus interno está encendido: al apagarlo, hay que pedirlo con `node_exporter['enable'] = true`. Escuchan en `0.0.0.0` **dentro del contenedor**, que solo publica los puertos del compose (`8888`, `2222`…). Los demás llegan a la red interna del compose, donde está Prometheus, y no al host.

**3.** `histogram_quantile` interpola dentro de los cubos: si el último cubo con datos va de 2,5 a 10 s, el resultado puede caer en cualquier punto de ese tramo. Con cubos anchos, el percentil es una estimación gruesa. Un cubo concreto (`le="60.0"`) da un cociente exacto: cuántos jobs esperaron menos de 60 s. Por eso el umbral de un SLO tiene que coincidir con un cubo que exista, y se comprueba antes con `/api/v1/series`.

**4.** `puma_queued_connections` por encima de 0 de forma sostenida, y `puma_pool_capacity` en 0: todos los hilos ocupados. Cada worker cuesta en torno a 1,1 GB medidos, y la máquina ya tiene GitLab, el runner y el perfil de observabilidad. Antes: si las peticiones lentas lo son por Gitaly o PostgreSQL (la duración en Rails está en `db_duration_s` y `gitaly_duration_s` del log), más hilos no ayudan; y si es una ruta concreta, se arregla esa ruta.

**5.** Cada combinación de etiquetas es un flujo distinto en Loki: con el usuario como etiqueta, cada usuario multiplica los flujos, los índices crecen y las consultas se vuelven lentas. Las etiquetas son para lo que tiene pocos valores (`componente`, `job`). El usuario se busca en el contenido: `{componente="gitlab-rails"} | json | username="…"`.

**6.** 7 días son 10 080 min; el 0,5 % son unos 50 min de errores totales. 8,4 es la velocidad que gasta el 5 % del presupuesto en 1 h: 0,05 × 168 h / 1 h. La ventana corta confirma que **sigue** pasando: sin ella, la alerta seguiría encendida una hora después de arreglarlo, mientras la ventana larga se vacía.

**7.** La integración recibe la alerta de forma síncrona y la guarda, pero la incidencia la crea un job de Sidekiq. Con Sidekiq parado, se encola y espera. Avisar con el mismo sistema que falla tiene un punto ciego: si cae GitLab entero, la alerta no llega a ningún sitio. Alertmanager lo ve (no puede entregar), pero no tiene a quién decírselo. En el laboratorio se acepta; en producción hace falta un segundo camino.

**8.** El SPDX de Syft no declara el sistema operativo de la imagen. Trivy no sabe que es Alpine, avisa `Unsupported os family` y solo escanea los paquetes de lenguaje. Es peor que un error porque el job termina en verde y dice "sin CVE": nadie se entera de que los paquetes del sistema no se miraron.

**9.** Cada envío lleva el mismo `fingerprint`: GitLab reconoce la alerta abierta y sube su `eventCount` en lugar de crear otra. La resuelve un envío con la misma huella y `end_time`, cuando el escaneo ya no encuentra nada. Si no había ninguna alerta abierta, GitLab responde 400; es la situación normal de cada noche limpia, y el job solo falla con cualquier otro código.

**10.** Presupuesto agotado: se para lo que no sea arreglar la causa (aquí, la capacidad de los runners) hasta que vuelva a haber presupuesto, y se decide por escrito. Bajar el objetivo sin motivo esconde el problema y deja una alerta que ya no se cree nadie. Quitar la alerta al menos es honesto. Lo correcto es decidir: más capacidad, o un objetivo nuevo con motivo y fecha de revisión.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — Encender la observabilidad](2-practicas/01-encender-la-observabilidad.md) | k3d pausado y el relevo de runners hecho; `OBSERVABILIDAD_DIR` apuntando al clon de `infra/plataforma`; los once objetivos `up`; `ComponenteCaido` por merge request; la integración Prometheus con su token en `monitoring/credenciales/` y Alertmanager entregando a GitLab | 10 |
| [02 — Paneles y logs](2-practicas/02-paneles-y-logs.md) | Las cuatro señales anotadas; la fila de Puma y Sidekiq con números; el último `PUT` a `application/settings` encontrado; un `correlation_id` seguido; el panel cargado por el proveedor con `uid` fijo | 10 |
| [03 — SLO y alertas](2-practicas/03-slo-y-alertas.md) | Doce reglas de grabación y cuatro de quema; las dos alertas escritas por ti; tres pruebas en verde en el pipeline; Sidekiq parado, alerta, incidencia al volver, resolución y nota con síntoma, causa y decisión | 10 |
| [04 — El escaneo nocturno](2-practicas/04-el-escaneo-nocturno.md) | `infra/plataforma` en la *allowlist* de `app`; la integración HTTP con el token protegido, enmascarado y oculto; el programa diario; un escaneo limpio con `Detected OS`; el simulacro con alerta, incidencia y resolución | 10 |

---

## 📦 Producto (30%)

### Verificable por API — 60 puntos

| Requisito | Comprobación | Puntos |
|---|---|:--:|
| infra/plataforma versiona las reglas de Prometheus y sus pruebas | `reglas-versionadas` | 3 |
| slo.yml graba al menos tres SLI distintos | `tres-sli` | 3 |
| Las alertas de los SLO miran una ventana larga y una corta a la vez | `alertas-multiventana` | 4 |
| Las reglas de los SLO tienen pruebas de promtool | `reglas-con-pruebas` | 4 |
| El pipeline de infra/plataforma prueba las reglas y valida Alertmanager | `pipeline-valida-reglas` | 3 |
| El ultimo pipeline de main en infra/plataforma esta en verde | `main-de-plataforma-verde` | 3 |
| El panel de Grafana esta versionado en infra/plataforma | `panel-versionado` | 3 |
| alertmanager.yml lee el token de un archivo y no lo lleva escrito | `alertmanager-sin-token` | 4 |
| infra/plataforma tiene activas la integracion Prometheus y la HTTP | `integraciones-de-alertas` | 3 |
| Una alerta de Prometheus llego a GitLab y se resolvio sola | `alerta-de-prometheus-resuelta` | 4 |
| Una alerta de Prometheus abrio una incidencia | `incidencia-desde-alerta` | 4 |
| docs/slo.md declara tres SLO y la politica de presupuesto | `slo-documentado` | 4 |
| infra/plataforma esta en la allowlist del job token de app | `plataforma-lee-app` | 3 |
| El token de la integracion HTTP esta en una variable protegida, enmascarada y oculta | `token-de-alertas-protegido` | 4 |
| infra/plataforma tiene un pipeline programado activo sobre main | `escaneo-programado` | 3 |
| El ultimo pipeline programado de infra/plataforma esta en verde | `ultimo-escaneo-verde` | 4 |
| El escaneo nocturno ha abierto una alerta en GitLab | `alerta-del-escaneo` | 4 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| Los SLO miden lo que nota alguien | Ninguno de recursos; cada uno con su porqué y un objetivo sacado de lo que la instancia consigue hoy | 10 |
| La política cambia decisiones | Cada tramo de presupuesto dice qué se hace, qué no y quién decide; la decisión sobre el SLO de CI escrita con sus números de antes y después | 12 |
| Runbooks que se pueden seguir | Uno por alerta, con primer comando, qué mirar y la consulta que lo confirma; las anotaciones `runbook` enlazan a ellos | 8 |
| Las incidencias cuentan lo que pasó | Las del ensayo de Sidekiq y del simulacro, con síntoma, causa y decisión | 10 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| El token de una integración de alertas en un repositorio, issue, merge request o log | −30 |
| `ALERTA_SBOM_TOKEN` sin proteger o sin enmascarar | −15 |
| Un puerto del perfil `observabilidad` publicado fuera de `127.0.0.1` | −15 |
| Una alerta de SLO sin ventana corta | −10 |
| Una imagen del pipeline de `infra/plataforma` sin digest, o cualquier `:latest` | −10 |
| Un panel editado en la UI y no en el JSON versionado | −5 |

---

[← Volver a la Semana 21](README.md)
