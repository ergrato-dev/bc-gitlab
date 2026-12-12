# SLO y presupuesto de error

> "Siempre disponible" no es un objetivo: es una promesa imposible que impide cambiar nada. Un SLO dice cuánto puede fallar la plataforma, y lo que sobra es tiempo para cambiarla.

## 🎯 Objetivos

- Distinguir SLI, SLO, SLA y presupuesto de error
- Elegir SLI que midan lo que nota quien usa la plataforma
- Declarar los tres SLO de tu plataforma, con su ventana y su objetivo
- Calcular la velocidad de quema y sus umbrales para una ventana de 7 días
- Escribir una política de presupuesto que diga qué se hace cuando se acaba

---

## 1. Qué problema resuelve

Dos conversaciones que se repiten en cualquier equipo de plataforma:

- "¿Actualizamos a 19.8 este viernes?" — "No sé, ¿cómo vamos de estabilidad?"
- "Los pipelines van lentos." — "A mí me van bien."

Las dos se resuelven con un número acordado de antemano. Si el objetivo es que el 99,5 % de las peticiones funcione y esta semana ha funcionado el 99,9 %, hay margen para actualizar. Si los jobs tienen que empezar en menos de un minuto el 90 % de las veces y solo lo hacen el 82 %, los pipelines van lentos, aunque a ti te vayan bien.

---

## 2. Cómo funciona

### 2.1 Las cuatro palabras

| Término | Qué es | En tu plataforma |
|---|---|---|
| **SLI** (*indicador*) | Una medida de la calidad del servicio, como fracción de eventos buenos (o malos) | Fracción de peticiones a Rails con error |
| **SLO** (*objetivo*) | El valor que tiene que alcanzar el SLI en una ventana | 99,5 % sin error en 7 días |
| **Presupuesto de error** | Lo que el SLO permite fallar: `1 − objetivo` | 0,5 % de las peticiones de la semana |
| **SLA** (*acuerdo*) | Un compromiso con consecuencias contractuales | No hay: tu plataforma es interna |

El SLA, cuando existe, es más laxo que el SLO: el SLO avisa antes de romper el acuerdo.

### 2.2 Buenos SLI

Un buen SLI mide lo que nota quien usa la plataforma, no lo que le pasa a la máquina:

| ❌ Causa | ✅ Síntoma |
|---|---|
| CPU al 80 % | Peticiones lentas |
| `up{job="gitlab-rails"} == 1` | Peticiones sin error |
| Memoria libre | Jobs que empiezan a tiempo |

`up` sigue siendo útil, pero como alerta de componente (teoría 07), no como SLI: un Puma vivo que devuelve 500 tiene `up == 1`.

GitLab ya calcula sus propios SLI y los expone: las métricas `gitlab_sli_*`. Son las que usa GitLab.com para sus propios SLO, y son las que usa esta semana.

### 2.3 Los tres SLO de la plataforma

| SLO | SLI (eventos malos / total) | Objetivo | Por qué este |
|---|---|:--:|---|
| 1. Disponibilidad | `gitlab_sli_rails_request_error_total` / `gitlab_sli_rails_request_total` | 99,5 % | La web, la API y los runners hablan con Rails. Un error aquí lo nota alguien |
| 2. Latencia | Peticiones fuera del umbral de Apdex / `gitlab_sli_rails_request_apdex_total` | 95 % | El umbral lo pone GitLab por *endpoint* según su urgencia: una búsqueda y un `push` no se miden igual |
| 3. CI | Jobs con más de 60 s en cola / `job_queue_duration_seconds_count` | 90 % | Es lo que nota quien espera un pipeline. Medido desde GitLab, no desde el runner: cuenta también el tiempo sin runner libre |

El 3 sustituye a lo que dejó pendiente la Semana 16: la duración media de un pipeline era la línea base de `docs/finops.md`. La duración depende del código; la espera, de la plataforma. Esta es la parte que le toca a la plataforma.

**¿Por qué 99,5 % y no 99,9 %?** Porque es un laboratorio en un portátil que se apaga por la noche y se reinicia en cada práctica de esta semana. El objetivo se elige mirando lo que ya se consigue, ligeramente por encima, y se sube cuando se cumple con holgura. Un objetivo que nunca se cumple es una alerta que nunca se apaga.

### 2.4 La ventana: 7 días

Los SLO suelen medirse en 28 o 30 días. El Prometheus del laboratorio guarda **7 días**, así que la ventana es de 7: un SLO cuyo presupuesto no se puede calcular con los datos que hay es papel. Con 7 días, el presupuesto de disponibilidad es el 0,5 % de las peticiones de la semana.

### 2.5 Velocidad de quema

La velocidad de quema (*burn rate*) es a qué ritmo se gasta el presupuesto. Una velocidad de 1 gasta exactamente el presupuesto en la ventana; 2 lo agota a mitad de semana.

```
velocidad = (fracción de eventos malos) / (1 − objetivo)
```

Un 4,2 % de errores con un objetivo de 99,5 %: `0,042 / 0,005 = 8,4`.

Alertar cuando "el SLI baja del objetivo" no sirve: o salta con cada pico de un minuto o, si se mira la semana entera, salta cuando ya no queda presupuesto. El *Site Reliability Workbook* de Google propone alertar por **cuánto presupuesto se gasta en una ventana corta**:

| Aviso | Presupuesto gastado | En | Velocidad, ventana de 7 días (168 h) |
|---|:--:|:--:|:--:|
| Urgente (*page*) | 5 % | 1 h | `0,05 × 168 / 1 = 8,4` |
| De día (*ticket*) | 10 % | 6 h | `0,10 × 168 / 6 = 2,8` |

Los famosos 14,4 y 6 del libro son para una ventana de 30 días con el 2 % y el 5 %. **No se copian: se recalculan.** Con 7 días, 14,4 avisaría cuando ya se ha ido un 8,6 % del presupuesto en una hora.

### 2.6 Dos ventanas a la vez

```yaml
- alert: DisponibilidadQuemaRapida
  expr: sli:rails_errores:ratio_rate1h > (8.4 * 0.005) and sli:rails_errores:ratio_rate5m > (8.4 * 0.005)
  for: 2m
```

La ventana larga (1 h) dice que el problema es real y no un pico. La corta (5 min) dice que **sigue pasando ahora**. Sin la corta, la alerta seguiría disparada durante una hora después del arreglo, y una alerta que no se apaga cuando arreglas el problema enseña a ignorarla.

`for: 2m` exige que la condición se mantenga dos minutos seguidos antes de avisar.

### 2.7 Política de presupuesto

El SLO solo sirve si cambia decisiones. La política dice cuáles, **antes** de que haga falta:

| Presupuesto restante | Qué se hace |
|---|---|
| Más del 50 % | Cambios con normalidad: actualizaciones, componentes nuevos |
| 25-50 % | Cambios de la instancia en horario y con alguien mirando el panel |
| Menos del 25 % | Solo cambios que arreglan la causa; las actualizaciones esperan |
| Agotado | Incidencia abierta y causa escrita antes de tocar nada más |

El presupuesto restante, en PromQL:

```promql
1 - (sum(increase(gitlab_sli_rails_request_error_total[7d]))
     / sum(increase(gitlab_sli_rails_request_total[7d]))) / 0.005
```

1 es "intacto", 0 es "gastado" y un negativo es "más que gastado". En el laboratorio, el día que se escribió esto, el SLO de CI daba **−0,82**: con `concurrent = 1`, los escáneres de la Semana 19 y los jobs de la Semana 20 esperan su turno. Es exactamente lo que la teoría 01 contaba que nadie veía.

---

## 3. Cómo se configura

Los SLO se declaran en `docs/slo.md` de `infra/plataforma` (el proyecto de esta semana) y se implementan en `observabilidad/prometheus/slo.yml`: las reglas de grabación de la teoría 03, cuatro ventanas por SLI, y las alertas de quema. El panel de Grafana enseña el presupuesto restante de los tres.

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un SLO del 100 % | Cualquier fallo es un incumplimiento; nadie se atreve a cambiar nada | Un objetivo alcanzable, con presupuesto |
| SLI de CPU o memoria | No dice si alguien sufre | Síntomas: errores, latencia, espera |
| Copiar 14,4 y 6 con una ventana de 7 días | Las alertas saltan tarde | Recalcular con la ventana que tienes |
| Ventana más larga que la retención | El presupuesto no se puede calcular | Ventana ≤ retención |
| SLO sin política | Un número que no cambia ninguna decisión | La tabla de qué hacer en cada tramo |
| Quince SLO | Nadie sabe cuál importa | Tres, bien elegidos |

---

## 5. Trucos

- El presupuesto restante como *Stat* de Grafana, con umbrales en 0,25 y 0,5, es el panel que se mira antes de cada actualización.
- Antes de declarar un objetivo, mira el SLI de la última semana con `avg_over_time(sli:rails_errores:ratio_rate1h[7d])`: el objetivo sale de ahí, no de un número redondo.

---

## 📚 Recursos Adicionales

- [The Site Reliability Workbook: Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/)
- [The Site Reliability Workbook: Implementing SLOs](https://sre.google/workbook/implementing-slos/)

## ✅ Checklist de Verificación

- [ ] Sabes calcular el presupuesto de error de un objetivo del 99,5 % en 7 días
- [ ] Sabes por qué los factores de quema del libro no valen para tu ventana
- [ ] Sabes qué aporta la ventana corta a una alerta de quema
- [ ] Tienes una política escrita de qué hacer en cada tramo del presupuesto
