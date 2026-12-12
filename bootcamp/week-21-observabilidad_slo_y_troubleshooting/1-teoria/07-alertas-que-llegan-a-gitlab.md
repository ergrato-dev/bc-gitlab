# Alertas que llegan a GitLab

> Una alerta que llega a un sitio que nadie mira es silencio con más pasos. Las de tu plataforma llegan a GitLab, abren una incidencia y se cierran solas cuando el problema desaparece.

## 🎯 Objetivos

- Entender el camino de una alerta: regla, Prometheus, Alertmanager, GitLab
- Configurar Alertmanager para agrupar, inhibir y entregar a la integración de GitLab
- Saber qué hace GitLab con una alerta: deduplicar, abrir una incidencia, resolverla
- Mandar a GitLab alertas que no vienen de Prometheus, como el escaneo nocturno
- Saber qué parte es Free y qué parte es Premium

---

## 1. Qué problema resuelve

La Semana 17 dejó un receptor de *webhooks* con su deduplicación en memoria y dijo que "la Semana 21 pone alertas sobre lo que el canal no puede ver". La Semana 19 dejó los escaneos atados a los pipelines: una CVE publicada mañana contra una imagen que nadie reconstruye no la ve nadie hasta el siguiente commit. La Semana 20 guardó los SBOM firmados y prometió un `trivy sbom` programado "con las alertas de la Semana 21".

Las tres promesas necesitan lo mismo: un sitio donde una alerta quede registrada, con fecha, estado y alguien responsable, y que se pueda consultar por API. Ese sitio es GitLab.

---

## 2. Cómo funciona

### 2.1 El camino

![Del SLO a la incidencia](../0-assets/02-del-slo-a-la-incidencia.svg)

1. **Prometheus** evalúa las reglas cada 30 s. Cuando la condición se cumple, la alerta pasa a *pending*; si se mantiene durante `for`, a *firing*, y se la envía a Alertmanager.
2. **Alertmanager** agrupa las alertas parecidas, espera un poco por si llegan más (`group_wait`), aplica las inhibiciones y la entrega al receptor de la ruta. Cuando la alerta deja de cumplirse, envía la resolución (`send_resolved: true`).
3. **GitLab** la recibe en la integración Prometheus de `infra/plataforma`, la guarda en **Monitor → Alerts** y, si está configurado, abre una **incidencia**. Con la resolución, la alerta pasa a `RESOLVED` y la incidencia se cierra.

### 2.2 Alertmanager

```yaml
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

inhibit_rules:
  - source_matchers: [alertname = ComponenteCaido, job = "gitlab-rails"]
    target_matchers: [slo =~ ".+"]
```

| Clave | Qué hace |
|---|---|
| `group_by` | Diez alertas con el mismo `alertname` y `slo` llegan como una sola notificación |
| `group_wait` | Cuánto espera antes de la primera notificación de un grupo nuevo |
| `repeat_interval` | Cada cuánto repite una alerta que sigue activa |
| `credentials_file` | El token se lee de un archivo **fuera del repositorio**. `alertmanager.yml` va en Git; el token, no |
| `inhibit_rules` | Si Rails está caído, las alertas de SLO sobran: todo el mundo sabe ya por qué fallan las peticiones |

La URL usa `gitlab:8888`, el nombre del servicio en la red del compose: Alertmanager corre en otro contenedor y `localhost` sería él mismo. Es la misma excepción de laboratorio que el `registro: gitlab:5050` de la Semana 13.

`amtool check-config alertmanager.yml` valida el archivo; la práctica 03 lo pone en el pipeline de `infra/plataforma`.

### 2.3 La integración Prometheus de GitLab

Se crea en **Settings → Monitor → Alerts → Add new integration**, tipo *Prometheus*, o por GraphQL:

```bash
glab api graphql -f query='mutation { prometheusIntegrationCreate(input: {
  projectPath: "<grupo>/infra/plataforma", active: true }) {
  errors integration { id url token } } }'
```

Devuelve una URL con la forma `/<proyecto>/alerts/notify/prometheus/<id>.json` y un token. GitLab lee del cuerpo que envía Alertmanager:

| De la alerta | En GitLab |
|---|---|
| `annotations.title` (o `summary`, o el nombre) | Título |
| `labels.severity`: `critical`, `high`, `medium`, `low`, `info` | Severidad |
| `annotations.description` | Descripción |
| `annotations.runbook` | Enlace al runbook |
| `startsAt` / `endsAt` | Inicio y fin |

Las alertas que llegan con la misma huella mientras hay una abierta **no se duplican**: suben su `eventCount`. La resolución de Alertmanager pone la alerta en `RESOLVED`.

### 2.4 De alerta a incidencia

Por defecto, GitLab solo registra la alerta. Para que abra una incidencia: **Settings → Monitor → Alerts → Alert settings → Create an incident**. Y con *Automatically close associated incident* (activada por defecto), la incidencia se cierra cuando la alerta se resuelve.

Comprobado en 19.5.9 parando Sidekiq: la alerta entra en GitLab al instante, porque el *endpoint* la guarda dentro de la petición. La incidencia aparece **cuando Sidekiq vuelve**, porque la crea un trabajo en segundo plano (teoría 04). Si el componente caído es Sidekiq, la incidencia llega tarde. Por eso la alerta sale también por Alertmanager con su historial, y no solo como incidencia.

La incidencia es un issue de tipo `incident` y se consulta por la API de siempre:

```bash
glab api "projects/:id/issues?issue_type=incident" | jq '.[] | {iid, title, state}'
```

La Semana 22 la usa para el postmortem y la línea de tiempo.

### 2.5 Alertas que no vienen de Prometheus

La integración **HTTP** recibe un JSON con campos fijos de cualquier sistema:

```json
{"title": "SBOM de app con CVE HIGH o CRITICAL sin aceptar",
 "severity": "high", "service": "app", "monitoring_tool": "trivy",
 "fingerprint": "escaneo-sbom-app", "start_time": "2026-12-12T03:00:00Z",
 "description": "CVE-2026-140044"}
```

`fingerprint` es la clave: con la misma huella cada noche, GitLab no abre una alerta nueva, suma un evento a la abierta. Para resolverla se envía la misma huella con `end_time`. Comprobado en 19.5.9: `end_time` sobre una huella **sin** alerta abierta devuelve `400 Bad Request`; sobre una abierta, `200` y la resuelve. El job del escaneo nocturno (práctica 04) trata ese 400 como "no había nada que resolver".

### 2.6 El escaneo nocturno de los SBOM

Un pipeline programado en `infra/plataforma` descarga el SBOM de la imagen del último `main` verde de `app` (el artefacto del job `sbom` de la Semana 20, que se guarda 30 días y del que GitLab conserva siempre el último) y lo pasa por `trivy sbom` con la base de CVE de hoy. Sin reconstruir nada.

Dos detalles comprobados al escribirlo:

- **El SPDX de Syft no declara el sistema operativo.** `trivy sbom imagen.spdx.json` responde `Unsupported os family="none"` y solo revisa los paquetes npm: las CVE de Alpine, las que importan, no salen. `syft convert imagen.spdx.json -o cyclonedx-json=imagen.cdx.json` produce un CycloneDX con el componente `operating-system` (`alpine 3.24.4`), y con él Trivy las ve. Por eso el escaneo son dos jobs.
- **Las excepciones de `app` se respetan.** El job clona `app` y usa su `.trivyignore.yaml`: lo aceptado con fecha sigue aceptado. Cuando la fecha pasa (el 26 de diciembre, en el laboratorio de este bootcamp), la alerta se abre sola. Ese es el valor del escaneo: el riesgo aceptado vuelve a la mesa sin que nadie se acuerde.

`infra/plataforma` lee artefactos y código de `app` con su *job token*: tiene que estar en la *allowlist* de `app` (Semana 13).

### 2.7 Lo que es de pago

| Feature | Tier | Sustituto en este bootcamp |
|---|---|---|
| Alertas, incidencias, integración Prometheus | Free | — |
| Integración HTTP | Free: **una** por proyecto | Una sola para el escaneo; Alertmanager usa la Prometheus |
| Varias integraciones HTTP en un proyecto | Premium | Comprobado: la segunda da `Multiple integrations of a single type are not supported for this project` |
| Políticas de escalado y guardias | Premium | El `route` de Alertmanager y los dueños de `docs/slo.md` |
| Avisos por correo de alertas | Free (el laboratorio no envía correo) | La incidencia en GitLab |

---

## 3. Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| El token de la integración en `alertmanager.yml` | Queda en Git para siempre | `credentials_file` fuera del repositorio |
| Alertas sin `send_resolved` | Las incidencias no se cierran nunca | `send_resolved: true` |
| Una huella distinta cada noche | Una alerta nueva al día por el mismo problema | Huella fija por problema |
| Todo con severidad `critical` | Nada lo es | `critical` solo para lo que despierta a alguien |
| Alertas sin runbook | Quien la recibe no sabe por dónde empezar | `annotations.runbook` apuntando a `docs/slo.md` |

---

## 4. Trucos

- En Alertmanager, `http://localhost:9093/#/alerts` enseña lo que tiene ahora mismo, agrupado, y **Silence** calla una alerta durante una ventana de mantenimiento sin tocar las reglas.
- `curl -s localhost:9090/api/v1/alerts | jq '.data.alerts[] | {labels, state}'` dice qué está en *pending* antes de que llegue a GitLab.

---

## 📚 Recursos Adicionales

- [Alert integrations](https://docs.gitlab.com/operations/incident_management/integrations/)
- [Alerts](https://docs.gitlab.com/operations/incident_management/alerts/)
- [Incidents](https://docs.gitlab.com/operations/incident_management/incidents/)
- [Alertmanager configuration](https://prometheus.io/docs/alerting/latest/configuration/)

## ✅ Checklist de Verificación

- [ ] Sabes por qué el token de la integración no va en `alertmanager.yml`
- [ ] Sabes qué hace GitLab con dos alertas de la misma huella
- [ ] Sabes por qué la incidencia llega tarde si lo caído es Sidekiq
- [ ] Sabes por qué el escaneo nocturno convierte el SBOM a CycloneDX
