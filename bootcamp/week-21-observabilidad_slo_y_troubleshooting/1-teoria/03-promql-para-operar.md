# PromQL para operar

> No hace falta dominar PromQL. Hacen falta cinco construcciones, y entender por qué casi todas las consultas útiles empiezan por `rate` y terminan en un cociente.

## 🎯 Objetivos

- Leer y escribir las consultas que usan los paneles y las alertas de esta semana
- Saber cuándo usar `rate`, `increase`, `sum by` e `histogram_quantile`
- Convertir una consulta repetida en una regla de grabación
- Reconocer el resultado vacío o `NaN` cuando no hay tráfico, y no confundirlo con "todo bien"

---

## 1. Qué problema resuelve

`gitlab_workhorse_http_requests_total` vale, ahora mismo, unos cuantos miles. ¿Es mucho? No dice nada: es un **contador** que suma desde que arrancó Workhorse y que vuelve a cero en cada reinicio. Lo que interesa es cuánto crece por segundo, y qué parte de ese crecimiento son errores. Para eso existe PromQL.

---

## 2. Cómo funciona

### 2.1 Tipos de métrica

| Tipo | Qué es | Ejemplo | Cómo se consulta |
|---|---|---|---|
| Contador (*counter*) | Solo sube; vuelve a 0 al reiniciar | `gitlab_sli_rails_request_total` | Siempre con `rate()` o `increase()` |
| Indicador (*gauge*) | Sube y baja | `puma_pool_capacity`, `sidekiq_jobs_enqueued_size` | Directamente, o `avg_over_time()` |
| Histograma | Cuenta eventos por cubos de duración (`_bucket`, con la etiqueta `le`), más `_count` y `_sum` | `job_queue_duration_seconds` | `histogram_quantile()`, o un cubo entre `_count` |

Los nombres siguen una convención: `_total` es contador, `_seconds` y `_bytes` dicen la unidad, `_bucket` es parte de un histograma.

### 2.2 Las cinco construcciones

**1. `rate(contador[ventana])`** — crecimiento medio por segundo en la ventana. Absorbe los reinicios.

```promql
rate(gitlab_workhorse_http_requests_total[5m])
```

La ventana tiene que abarcar al menos cuatro raspados: con `scrape_interval: 30s`, `[2m]` es el mínimo razonable y `[5m]` lo cómodo.

**2. `sum by (etiqueta) (…)`** — agrega series. Sin `by`, suma todo en una sola serie.

```promql
sum by (code) (rate(gitlab_workhorse_http_requests_total[5m]))
```

**3. El cociente** — la forma de casi todo SLI: lo malo entre el total.

```promql
sum(rate(gitlab_sli_rails_request_error_total[5m]))
/
sum(rate(gitlab_sli_rails_request_total[5m]))
```

El `sum` va **antes** de dividir. Dividir serie a serie y luego promediar da el mismo peso a un *endpoint* con una petición que a uno con diez mil.

**4. `histogram_quantile(q, …)`** — el percentil a partir de los cubos.

```promql
histogram_quantile(0.95,
  sum by (le, route) (rate(gitlab_workhorse_http_request_duration_seconds_bucket[5m])))
```

El `le` tiene que sobrevivir al `sum by`: sin él no hay cubos y el resultado es `NaN`. El percentil es una **estimación** por interpolación dentro del cubo: si los cubos son 1, 3, 10, 30 y 60 segundos, un p95 de "17 s" significa "entre 10 y 30".

**5. Un cubo entre el total** — la fracción de eventos por debajo de un umbral. Más barato y más exacto que un percentil, si el umbral coincide con un cubo:

```promql
sum(rate(job_queue_duration_seconds_bucket{le="60.0"}[1h]))
/
sum(rate(job_queue_duration_seconds_count[1h]))
```

Esto es "qué fracción de los jobs empezó en menos de 60 s en la última hora". Los cubos de `job_queue_duration_seconds` en 19.5.9 son 1, 3, 10, 30, 60, 300, 900, 1800 y 3600 segundos: un SLO de "menos de 45 s" no se puede medir con este histograma, uno de 60 s sí. **El umbral del SLO lo eligen los cubos que existen**, compruébalo antes de escribirlo:

```bash
curl -s 'localhost:9090/api/v1/series?match[]=job_queue_duration_seconds_bucket' \
  | jq -r '[.data[].le] | unique | join(" ")'
```

### 2.3 `rate` frente a `increase`

`increase(x[7d])` es `rate(x[7d])` multiplicado por los segundos de la ventana: cuántos eventos en total. Úsalo para presupuestos ("cuántas peticiones fallaron esta semana"), y `rate` para velocidades y cocientes. En un cociente da igual cuál uses: los segundos se cancelan.

### 2.4 Cuando no hay tráfico

Si en la última hora no hubo ninguna petición a Rails, el cociente es `0 / 0`: Prometheus devuelve `NaN`, y una comparación con `NaN` es falsa. **La alerta no salta.** En una instancia de laboratorio, de noche, pasa a menudo. Es correcto (sin peticiones nadie sufre errores), pero hay que saberlo para no leer un panel vacío como "todo bien". Lo que cubre el caso de "no hay tráfico porque GitLab está caído" es otra alerta: `up == 0` (teoría 07).

### 2.5 Reglas de grabación

Las alertas de la teoría 06 usan el mismo cociente con cuatro ventanas distintas, evaluado cada 30 s. Calcularlo cada vez es caro y repetirlo en cada alerta y cada panel es una forma de equivocarse. Una **regla de grabación** (*recording rule*) lo calcula una vez y guarda el resultado como una serie nueva:

```yaml
groups:
  - name: slo-registro
    rules:
      - record: sli:rails_errores:ratio_rate5m
        expr: sum(rate(gitlab_sli_rails_request_error_total[5m])) / sum(rate(gitlab_sli_rails_request_total[5m]))
```

El nombre sigue la convención de Prometheus `nivel:métrica:operaciones`: `sli` es el nivel de agregación, `rails_errores` lo que mide, y `ratio_rate5m` cómo se calculó. Leyendo el nombre se sabe qué hay dentro sin abrir el archivo.

### 2.6 Probar antes de grabar

Las reglas se prueban con `promtool`, que viene dentro de la imagen de Prometheus:

```bash
promtool check rules slo.yml        # sintaxis y PromQL válido
promtool test rules slo_test.yml    # series sintéticas y la alerta que tiene que salir
```

Las pruebas son a Prometheus lo que `conftest verify` fue a las políticas en la Semana 20. La práctica 03 escribe tres: una que tiene que avisar, una que no y una sin tráfico.

---

## 3. Cómo se configura

En la UI de Prometheus (`http://localhost:9090/query`) se escribe la consulta y se ve la tabla o la gráfica. En Grafana, *Explore* hace lo mismo con autocompletado de nombres y etiquetas. Por API:

```bash
curl -s -G localhost:9090/api/v1/query \
  --data-urlencode 'query=sum by (code) (rate(gitlab_workhorse_http_requests_total[5m]))' \
  | jq -r '.data.result[] | "\(.metric.code) \(.value[1])"'
```

---

## 4. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Graficar un contador sin `rate` | Una línea que sube siempre y cae en cada reinicio | `rate(…[5m])` |
| `rate(x[30s])` con raspado de 30 s | Un solo punto en la ventana: huecos y saltos | Ventana de al menos 4 raspados |
| `avg` de percentiles | Matemáticamente no significa nada | `histogram_quantile` sobre la suma de cubos |
| `sum` que se come `le` | `NaN` en el percentil | `sum by (le, …)` |
| Un SLO con un umbral que no es un cubo | Se mide otra cosa sin saberlo | Elegir el umbral entre los cubos que existen |
| Copiar la misma expresión larga en alertas y paneles | Se corrige en un sitio y no en otro | Regla de grabación |

---

## 5. Trucos

- En la UI de Prometheus, `Explain` desglosa una consulta pieza a pieza (Prometheus 3.x).
- `count by (__name__) ({job="gitlab-sidekiq"})` lista qué métricas expone un job y cuántas series tiene cada una: la forma rápida de encontrar la que buscas y la que más cuesta.

---

## 📚 Recursos Adicionales

- [Querying Prometheus](https://prometheus.io/docs/prometheus/latest/querying/basics/)
- [Unit testing for rules](https://prometheus.io/docs/prometheus/latest/configuration/unit_testing_rules/)

## ✅ Checklist de Verificación

- [ ] Sabes por qué un contador siempre va con `rate` o `increase`
- [ ] Puedes calcular la fracción de peticiones con error en los últimos 5 minutos
- [ ] Conoces los cubos de `job_queue_duration_seconds` en tu instancia
- [ ] Sabes por qué una alerta basada en un cociente no salta sin tráfico
