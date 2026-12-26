# Proyecto — Semana 21: la instancia tiene métricas, logs y umbrales declarados

> Las prácticas encendieron el stack, escribieron las reglas, vieron llegar una alerta a GitLab y pusieron a vigilar los SBOM cada noche. Falta lo que convierte todo eso en una plataforma operada: un documento que diga qué se promete, cuánto puede fallar y qué se hace cuando se pasa, y un panel que lo enseñe antes de cada cambio.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 21** de tu plataforma: `docs/slo.md` en `infra/plataforma` con los tres SLO, su política de presupuesto y los runbooks de cada alerta; el panel con el presupuesto restante de los tres; y una decisión tomada sobre el SLO que tu instancia ya incumple.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| `observabilidad/` en `infra/plataforma`: reglas, pruebas, Alertmanager y panel | S22 (la vigilancia del respaldo avisa por la misma vía que estas alertas), S26 |
| La integración Prometheus y las incidencias automáticas | S22 (la incidencia del ensayo es el esqueleto del postmortem: línea de tiempo, causa y decisión) |
| `docs/slo.md` con la política de presupuesto | S22, S23 (la actualización a HA se decide mirando el presupuesto), S26 |
| El escaneo nocturno de los SBOM | S26 (la auditoría final cuenta las alertas abiertas y cuánto tardaron en cerrarse) |

Lo que esta semana deja a medias, a propósito: la retención es de 7 días en Prometheus y de 24 horas en Loki, así que la plataforma no recuerda más allá de una semana; y si la máquina que lo aloja todo cae, cae también el monitor. Los dos límites son los del laboratorio. La Semana 22 te hará perderlo todo a propósito, y ahí verás qué sobrevive y qué no.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 21` contra la API de tu instancia.

1. infra/plataforma versiona las reglas de Prometheus y sus pruebas
2. slo.yml graba al menos tres SLI distintos
3. Las alertas de los SLO miran una ventana larga y una corta a la vez
4. Las reglas de los SLO tienen pruebas de promtool
5. El pipeline de infra/plataforma prueba las reglas y valida Alertmanager
6. El ultimo pipeline de main en infra/plataforma esta en verde
7. El panel de Grafana esta versionado en infra/plataforma
8. alertmanager.yml lee el token de un archivo y no lo lleva escrito
9. infra/plataforma tiene activas la integracion Prometheus y la HTTP
10. Una alerta de Prometheus llego a GitLab y se resolvio sola
11. Una alerta de Prometheus abrio una incidencia
12. docs/slo.md declara tres SLO y la politica de presupuesto
13. infra/plataforma esta en la allowlist del job token de app
14. El token de la integracion HTTP esta en una variable protegida, enmascarada y oculta
15. infra/plataforma tiene un pipeline programado activo sobre main
16. El ultimo pipeline programado de infra/plataforma esta en verde
17. El escaneo nocturno ha abierto una alerta en GitLab

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **Los SLO miden lo que nota alguien.** Ninguno de CPU, memoria o `up`. Cada uno dice qué mide, por qué ese SLI y no otro, y de dónde sale su objetivo (lo que tu instancia consigue hoy, no un número redondo).
- **Los factores de quema están recalculados** para tu ventana, con la cuenta escrita.
- **La política cambia decisiones.** Cada tramo de presupuesto dice qué se hace y qué no, y quién decide.
- **Cada alerta tiene runbook**: primer comando, qué mirar, y la consulta de Loki o Prometheus que lo confirma.
- **El SLO que ya incumples tiene una decisión.** Con `concurrent = 1`, el de CI está agotado. `docs/slo.md` dice qué vas a hacer (subir `concurrent`, añadir runner, bajar el objetivo con un motivo) y cuándo lo vuelves a medir.
- **Las incidencias cerradas tienen síntoma, causa y decisión.** Las del ensayo de Sidekiq y del simulacro del escaneo, al menos.
- **Ningún token en Git.** Ni el de la integración Prometheus ni el de la HTTP, ni en `alertmanager.yml`, ni en un issue, ni en un log.

---

## 💡 Adaptación a tu dominio

Los SLO de la plataforma son los mismos para todos: miden GitLab, no tu aplicación. Lo que cambia es el porqué que escribes en `docs/slo.md`.

| Dominio | Qué hace que el SLO de CI importe | Qué pasa si el de disponibilidad se agota |
|---|---|---|
| 📖 Biblioteca | El arreglo de "un préstamo vencido no notifica" espera a cuatro escáneres en fila | Nadie publica la versión que corrige las multas mal calculadas |
| 🏋️ Gimnasio | Una corrección del cupo de clases tarda más en llegar que la clase | Se reservan clases llenas mientras GitLab no despliega el arreglo |
| 🎥 Cine | El parche de la doble reserva compite con otros diez pipelines el viernes de estreno | El arreglo espera a que alguien reinicie la instancia |
| 💊 Farmacia | La alerta de lotes por vencer se corrige con un cambio pequeño que espera minutos a un runner | El aviso de medicamentos caducados sigue roto un día más |

---

## 🚦 Cómo entregarlo

### Paso 1: `docs/slo.md`

En `infra/plataforma`, por merge request. Estructura mínima, con estos títulos exactos (la comprobación los busca):

```markdown
# SLO de la plataforma

Ventana, dueño, y la tabla de los tres SLO: SLI, objetivo, presupuesto.

## SLO 1: disponibilidad
## SLO 2: latencia
## SLO 3: CI

## Política de presupuesto

## Factores de quema

## Runbooks
```

Las anclas de los títulos (`#slo-1-disponibilidad`, `#slo-2-latencia`, `#slo-3-ci`, `#runbooks`) son las que usan las anotaciones `runbook` de tus alertas: GitLab enlaza a ellas desde cada alerta.

### Paso 2: El presupuesto en el panel

Añade a `observabilidad/grafana/plataforma.json` tres paneles *Stat*, uno por SLO, con el presupuesto restante en 7 días (teoría 06, apartado 2.7), unidad *Percent (0.0-1.0)* y umbrales en 0,25 y 0,5. Para el de disponibilidad:

```promql
1 - (sum(increase(gitlab_sli_rails_request_error_total[7d])) / sum(increase(gitlab_sli_rails_request_total[7d]))) / 0.005
```

Los otros dos, con su SLI y su `1 − objetivo`. Y un panel de series con la velocidad de quema en 1 h de los tres (`sli:…:ratio_rate1h / (1 − objetivo)`): 1 es gastar justo el presupuesto.

### Paso 3: La decisión sobre el SLO 3

Mira el presupuesto del SLO de CI. Si está agotado (lo normal con `concurrent = 1`), decide y escríbelo en la sección del SLO 3. Si decides subir `concurrent`, hazlo (`config.toml` del runner, Semana 15), lanza dos pipelines de `main` de `app` y compara `histogram_quantile(0.90, sum by (le) (rate(job_queue_duration_seconds_bucket[30m])))` antes y después. Pon los dos números en `docs/slo.md`.

### Paso 4: Verificar y cerrar

```bash
./scripts/verificar-semana.sh 21
```

Al terminar la semana, el relevo de vuelta: `docker compose --profile observabilidad down` (no borra nada: los volúmenes se quedan), `k3d cluster start bootcamp`, `k8s-app` con `paused=false` y `docker-app` con `paused=true`. El escaneo nocturno sigue funcionando sin el perfil: es un pipeline, no un contenedor.

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `slo-documentado` en rojo con el documento escrito | Los títulos no coinciden: `## SLO1`, `## Politica` sin tilde | Los títulos del paso 1, tal cual |
| El panel enseña "No data" en el presupuesto de CI | Sin jobs en los últimos 7 días tras recrear Prometheus | Lanza un pipeline |
| Presupuesto de disponibilidad negativo tras la práctica 03 | Los errores mientras Sidekiq estaba parado cuentan | Es real: escríbelo en la política, no lo escondas |
| La alerta de CI salta cada hora | El SLO está agotado y la alerta hace su trabajo | Decide en el paso 3; si bajas el objetivo, con motivo y fecha de revisión |
| Las incidencias del simulacro quedan sin texto | Se cerraron solas | Una nota en cada una, aunque esté cerrada |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 20](../../week-20-cadena_de_suministro_y_politicas_como_codigo/3-proyecto/README.md) | **Proyecto Semana 21** | [Proyecto Semana 22](../../week-22-backup_recuperacion_y_respuesta_a_incidentes/3-proyecto/README.md) |

[← Volver a la Semana 21](../README.md)
