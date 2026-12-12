# Del síntoma a la causa

> Troubleshooting no es saber muchos comandos. Es un orden: del síntoma que alguien nota al componente que lo causa, descartando a cada paso con datos y no con intuiciones.

## 🎯 Objetivos

- Seguir un método para pasar de una queja a una causa
- Resolver con el stack de esta semana los cuatro problemas más frecuentes de una instancia
- Saber qué dejar escrito para que el próximo no empiece de cero

---

## 1. Qué problema resuelve

"GitLab va lento" es un síntoma. Puede ser Puma saturado, una consulta lenta en PostgreSQL, Gitaly esperando al disco, un runner sin hueco o la red de quien se queja. Probar arreglos a ciegas (reiniciar, subir hilos, ampliar memoria) a veces funciona, y cuando funciona no se sabe por qué, así que la próxima vez se vuelve a probar a ciegas.

---

## 2. El método

1. **Concreta el síntoma.** ¿Qué, desde cuándo, a quién? "Los pipelines de `app` tardan desde el lunes" es investigable; "todo va mal", no.
2. **¿Lo ven los SLO?** El panel de la plataforma responde en diez segundos si es general o es de una persona. Si el presupuesto está intacto, el problema es local o el SLO no mide lo que debería (y eso también es un hallazgo).
3. **Localiza el componente.** Las cuatro señales por componente: ¿qué está lento, qué falla, qué está saturado?
4. **Baja a una petición concreta.** Un `correlation_id` en Loki dice por dónde pasó y cuánto tardó en cada sitio.
5. **Formula una causa y compruébala.** Una hipótesis se confirma cambiando una sola cosa y viendo moverse la métrica que predijo.
6. **Escríbelo.** La causa, la evidencia y la decisión: en la incidencia, y si cambia algo de la plataforma, en `docs/`.

![Qué componente mirar en cada paso](../0-assets/01-el-stack-de-observabilidad.svg)

---

## 3. Cuatro casos

### 3.1 `502` en el navegador

| Paso | Dónde mirar | Qué buscas |
|---|---|---|
| ¿Está vivo? | `up{job="gitlab-rails"}`, `gitlab-ctl status` | Puma en `down` o reiniciándose |
| ¿Por qué cayó? | `{componente="puma"}` en Loki | Mensajes de arranque o de memoria |
| ¿Memoria? | `docker stats`, `node_memory_MemAvailable_bytes` | La máquina sin memoria: el núcleo mata procesos |

En este laboratorio, un 502 es memoria casi siempre: otro perfil levantado, el clúster k3d encendido junto a observabilidad. La tabla de [perfiles](../../../docs/perfiles-de-laboratorio.md) es el primer sitio que mirar.

### 3.2 "Va lento"

| Paso | Dónde mirar | Qué buscas |
|---|---|---|
| ¿Lo ve el SLO 2? | Panel, latencia | Presupuesto bajando |
| ¿Qué ruta? | Latencia p95 por ruta (Workhorse) | Una ruta concreta o todas |
| ¿Todas? | Hilos de Puma ocupados, `puma_queued_connections` | Saturación: teoría 04 |
| ¿Una ruta? | `{componente="gitlab-rails"} \| json \| duration_s > 2` | `db_duration_s` alto: base de datos; `gitaly_duration_s` alto: Git |
| ¿Dentro o fuera de Rails? | Mismo `correlation_id` en Workhorse y Rails | Workhorse mucho más lento que Rails: cola en Puma |

### 3.3 Los jobs no empiezan

| Paso | Dónde mirar | Qué buscas |
|---|---|---|
| ¿Lo ve el SLO 3? | Panel, jobs en cola | Presupuesto bajando |
| ¿Hay runner libre? | `gitlab_runner_jobs` frente a `gitlab_runner_concurrent` | Todos los huecos ocupados |
| ¿El runner pide trabajo? | `gitlab_runner_api_request_statuses_total` | Errores al pedir jobs: el token, la red |
| ¿Etiquetas? | El job en la UI: *This job is stuck* | Ningún runner con sus `tags` (Semana 15) |
| ¿Runner pausado? | `GET /runners/all` | El relevo de la Semana 16 a medias |

El caso del laboratorio: `concurrent = 1` y diez jobs por pipeline. No hay ningún error en ningún sitio, solo espera.

### 3.4 Algo no pasa: correos, incidencias, *webhooks*

| Paso | Dónde mirar | Qué buscas |
|---|---|---|
| ¿Sidekiq vivo? | `up{job="gitlab-sidekiq"}` | `0` |
| ¿Procesa? | `sum(sidekiq_jobs_enqueued_size)` creciendo | Cola atascada |
| ¿Qué falla? | `{componente="sidekiq"} \| json \| job_status="fail"` | La clase del trabajo y su error |
| ¿Es el destino? | El registro de entregas del *webhook* (Semana 17) | El receptor no contesta |

Es el fallo silencioso de la teoría 04: la web funciona y nadie se queja hasta que alguien echa algo en falta.

---

## 4. Lo que se deja escrito

Cada incidencia de esta semana se cierra con tres cosas en su descripción o en un comentario:

- **Síntoma**: qué notó quién, o qué alerta saltó.
- **Causa**: con la consulta o el log que la demuestra, copiados, no resumidos.
- **Decisión**: qué se cambió, o por qué no se cambia nada. Si cambia la plataforma, el enlace al commit.

Es la materia prima del postmortem de la Semana 22. Una incidencia cerrada sola por la resolución de la alerta, sin una línea escrita, no enseña nada al siguiente.

---

## 5. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Reiniciar primero | Borra la evidencia: memoria, colas, el estado del proceso | Mirar, copiar lo que se ve, y después reiniciar si hace falta |
| Cambiar dos cosas a la vez | No se sabe cuál arregló | Una cada vez |
| "Me va bien a mí" | Tu petición no es la de los demás | El SLO y el panel |
| Cerrar la incidencia sin causa | La próxima vez se empieza de cero | Síntoma, causa y decisión |

---

## 6. Trucos

- El `correlation_id` también aparece en la página de error 500 de GitLab ("Request ID"). Quien se queja te lo puede copiar.
- `gitlab-ctl tail <servicio>` dentro del contenedor sigue el log en directo mientras reproduces el fallo; Loki es para lo que ya pasó.

---

## 📚 Recursos Adicionales

- [GitLab: troubleshooting a self-managed instance](https://docs.gitlab.com/administration/troubleshooting/)
- [Site Reliability Engineering, capítulo 12: Effective Troubleshooting](https://sre.google/sre-book/effective-troubleshooting/)

## ✅ Checklist de Verificación

- [ ] Sabes por qué el primer paso no es reiniciar
- [ ] Sabes distinguir con un `correlation_id` una cola en Puma de una consulta lenta
- [ ] Sabes por qué en tu laboratorio los jobs esperan sin ningún error
- [ ] Tus incidencias cerradas tienen síntoma, causa y decisión
