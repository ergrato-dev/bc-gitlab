# Práctica 04 — El escaneo nocturno

> La Semana 19 escanea cuando hay un pipeline y la 20 guarda los SBOM firmados. Esta práctica cierra el hueco entre las dos: cada noche, `infra/plataforma` pasa el SBOM de la imagen de `app` por la base de CVE del día. Si aparece algo que nadie ha aceptado, GitLab abre una alerta; cuando se arregla, la cierra. Y ensayas el día en que caducan las excepciones de `app`.

**Duración estimada**: 45 min
**Prerrequisitos**: Práctica 03 completada · Semana 20 completada (el job `sbom` de `app` guarda `imagen.spdx.json`) · Teoría [07](../1-teoria/07-alertas-que-llegan-a-gitlab.md), apartados 2.5 y 2.6

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `infra/plataforma` puede leer `app` con su *job token* | `plataforma-lee-app` |
| 2 | La integración HTTP y su token en variables protegidas | `integraciones-de-alertas`, `token-de-alertas-protegido` |
| 3 | Los dos jobs del escaneo | El `ci lint` en verde |
| 4 | El pipeline programado | `escaneo-programado` |
| 5 | Un escaneo limpio | `ultimo-escaneo-verde` |
| 6 | El simulacro: las excepciones caducadas | `alerta-del-escaneo` |

```bash
source ~/.bc-gitlab
export G=<grupo> PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri) PA=$(printf '%s' "$PROYECTO" | jq -sRr @uri)
```

---

## Paso 1: Que `infra/plataforma` pueda leer `app`

**Por qué**: el escaneo descarga un artefacto de `app` y clona su repositorio para usar su `.trivyignore.yaml`. Lo hace con el `CI_JOB_TOKEN` de `infra/plataforma`, y `app` solo acepta *job tokens* de los proyectos de su *allowlist* (Semana 13, práctica 04). Ya tiene a `infra/entornos`.

**Con la UI**: `app → Settings → CI/CD → Job token permissions → Add group or project`, `<grupo>/infra/plataforma`.

**Con `glab`**:

```bash
ID_PP=$(glab api "projects/$PP" | jq -r .id)
glab api --method POST "projects/$PA/job_token_scope/allowlist" -f target_project_id=$ID_PP
```

**Verifica**:

```bash
glab api "projects/$PA/job_token_scope/allowlist" | jq -r '.[].path_with_namespace'
# <grupo>/app
# <grupo>/infra/entornos
# <grupo>/infra/plataforma
```

---

## Paso 2: La integración HTTP

**Por qué**: el escaneo no es Prometheus. Envía su propio JSON a la integración **HTTP** del proyecto, la única que permite Free (teoría 07, apartado 2.5). Su token es un secreto: va a una variable protegida, enmascarada y oculta, y la URL a otra protegida. Protegidas porque el pipeline programado corre sobre `main`, que lo está.

**Con la UI**: `infra/plataforma → Settings → Monitor → Alerts → Add new integration`, tipo **HTTP Endpoint**, nombre `escaneo-sbom`, *Active*, **Save integration**. *View credentials* da URL y token.

**Con `glab`**, sin que el token pase por la pantalla:

```bash
( umask 077; glab api graphql -f query='mutation { httpIntegrationCreate(input: {
  projectPath: "<grupo>/infra/plataforma", name: "escaneo-sbom", active: true }) {
  errors integration { url token } } }' > /tmp/http.json )
URL=$(jq -r '.data.httpIntegrationCreate.integration.url' /tmp/http.json | sed 's#//localhost:8888#//gitlab:8888#')
( umask 077; jq -j '.data.httpIntegrationCreate.integration.token' /tmp/http.json > /tmp/http.tok )

curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" -X POST "$GITLAB_URL/api/v4/projects/$PP/variables" \
  --data key=ALERTA_SBOM_TOKEN --data-urlencode "value@/tmp/http.tok" \
  --data protected=true --data masked_and_hidden=true --data masked=true | jq -c '{key, protected, masked, hidden}'
curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" -X POST "$GITLAB_URL/api/v4/projects/$PP/variables" \
  --data key=ALERTA_SBOM_URL --data-urlencode "value=$URL" --data protected=true | jq -c '{key, protected}'
rm /tmp/http.json /tmp/http.tok
```

`gitlab:8888` en la URL por lo mismo que en Alertmanager: el job corre en un contenedor de la red del compose y `localhost` sería él mismo. Solo laboratorio.

**Verifica**:

```bash
glab api "projects/$PP/variables" | jq -c '.[] | {key, protected, masked, hidden}'
# {"key":"ALERTA_SBOM_TOKEN","protected":true,"masked":true,"hidden":true}
# {"key":"ALERTA_SBOM_URL","protected":true,"masked":false,"hidden":false}
```

---

## Paso 3: Los dos jobs

**Por qué**: el primero convierte el SBOM a CycloneDX, porque el SPDX de Syft no declara el sistema operativo y Trivy solo vería los paquetes npm (teoría 07, apartado 2.6). El segundo escanea con las excepciones de `app` y avisa o resuelve con una huella fija.

```bash
cd /ruta/a/tus/clones/plataforma && git switch main && git pull --ff-only
git switch -c escaneo-sbom
```

Añade al final de `.gitlab-ci.yml`:

```yaml
# Escaneo nocturno del SBOM de la imagen de app (Semana 20) con la base de
# CVE de hoy, en dos jobs:
#  1. sbom-cyclonedx: el SPDX de Syft no declara el sistema operativo y Trivy
#     solo vería los paquetes npm. Convertido a CycloneDX, lo declara.
#  2. escaneo-sbom: si aparece algo HIGH o CRITICAL que .trivyignore.yaml de
#     app no acepta, abre (o mantiene) una alerta en la integración HTTP de este
#     proyecto; si sale limpio, la resuelve. La huella fija hace que GitLab no
#     duplique la alerta cada noche: suma un evento a la que ya está abierta.
.programado:
  stage: escanear
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule" && $CI_COMMIT_REF_PROTECTED == "true"
  variables:
    APP: plataforma-biblioteca/app

sbom-cyclonedx:
  extends: .programado
  image:
    name: anchore/syft:v1.57.1-debug@sha256:7ad39148c501522cec0b54eb160e3e3c26976aee0fc3eec20588d5f27d86f2b1
    entrypoint: [""]
  variables:
    GIT_STRATEGY: none
    SYFT_CHECK_FOR_APP_UPDATE: "false"
  script:
    - API_APP="$CI_API_V4_URL/projects/$(echo "$APP" | sed 's#/#%2F#g')"
    - 'wget -q --header "JOB-TOKEN: $CI_JOB_TOKEN" -O imagen.spdx.json "$API_APP/jobs/artifacts/main/raw/imagen.spdx.json?job=sbom"'
    - /syft convert imagen.spdx.json -o cyclonedx-json=imagen.cdx.json
  artifacts:
    expire_in: 7 days
    paths: [imagen.spdx.json, imagen.cdx.json]

escaneo-sbom:
  extends: .programado
  needs: [sbom-cyclonedx]
  image:
    name: aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb
    entrypoint: [""]
  variables:
    TRIVY_CACHE_DIR: .trivycache
    TRIVY_NO_PROGRESS: "true"
    GIT_DEPTH: "1"
  cache:
    key: trivy-db
    paths: [.trivycache/]
  script:
    # Por la misma URL que la API: el runner la reescribe con su clone_url.
    - SERVIDOR=$(echo "${CI_API_V4_URL%/api/v4}" | sed "s#://#://gitlab-ci-token:${CI_JOB_TOKEN}@#")
    - git clone -q --depth 1 "$SERVIDOR/$APP.git" app
    # SIN_EXCEPCIONES=true simula el día en que caducan las de .trivyignore.yaml.
    - IGNORAR=""; if [ -f app/.trivyignore.yaml ] && [ "$SIN_EXCEPCIONES" != "true" ]; then IGNORAR="--ignorefile app/.trivyignore.yaml"; fi
    - trivy sbom $IGNORAR --severity HIGH,CRITICAL --format json --output trivy.json imagen.cdx.json
    - trivy convert --format table trivy.json
    - CVES=$(trivy convert --format template --template '{{ range . }}{{ range .Vulnerabilities }}{{ .VulnerabilityID }} {{ end }}{{ end }}' trivy.json | tr -s ' ' | sed 's/ $//')
    - AHORA=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    - TITULO="SBOM de app con CVE HIGH o CRITICAL sin aceptar"
    - |
      avisar() {
        wget -q -O- --header "Authorization: Bearer $ALERTA_SBOM_TOKEN" \
          --header "Content-Type: application/json" --post-data "$1" "$ALERTA_SBOM_URL" 2>&1
      }
      if [ -n "$CVES" ]; then
        echo "CVE sin aceptar: $CVES"
        avisar "{\"title\":\"$TITULO\",\"severity\":\"high\",\"service\":\"app\",\"monitoring_tool\":\"trivy\",\"fingerprint\":\"escaneo-sbom-app\",\"start_time\":\"$AHORA\",\"description\":\"$CVES\"}"
      else
        echo "Sin CVE HIGH ni CRITICAL sin aceptar"
        # Resolver una alerta que no está abierta devuelve 400: no es un fallo.
        SALIDA=$(avisar "{\"title\":\"$TITULO\",\"fingerprint\":\"escaneo-sbom-app\",\"end_time\":\"$AHORA\"}") \
          || echo "$SALIDA" | grep -q " 400 " || { echo "$SALIDA"; exit 1; }
      fi
  artifacts:
    when: always
    expire_in: 30 days
    paths: [trivy.json]
```

Tres decisiones del job que conviene leer dos veces:

- **`$CI_API_V4_URL` y no `$CI_REPOSITORY_URL`.** Comprobado en el laboratorio: el runner reescribe la URL de la API con su `clone_url` (`gitlab:8888`), pero `CI_REPOSITORY_URL` sigue con `localhost:8888` y `git clone` falla con `Failed to connect to localhost port 8888`.
- **`SIN_EXCEPCIONES`** solo existe para el simulacro del paso 6. Sin la variable, el escaneo respeta las excepciones.
- **El 400 al resolver no es un fallo.** Si no había alerta abierta, GitLab responde 400 a un `end_time`. Cualquier otro error sí rompe el job.

**Verifica**:

```bash
glab ci lint
git add .gitlab-ci.yml && git commit -m "feat(ci): escaneo nocturno de los SBOM de app"
git push -u origin escaneo-sbom && glab mr create --fill --target-branch main
```

En la merge request no aparece ningún job del escaneo: solo corren en pipelines programados. Fusiona.

---

## Paso 4: El programa

**Por qué**: el escaneo vale porque corre aunque nadie haga nada. Una vez al día, de madrugada, sobre `main`.

**Con la UI**: `infra/plataforma → Build → Pipeline schedules → New schedule`, descripción `escaneo nocturno de los SBOM`, *Interval pattern* `0 3 * * *`, tu zona horaria, rama `main`, *Activated*.

**Con `glab`**:

```bash
glab api --method POST "projects/$PP/pipeline_schedules" \
  -f description="escaneo nocturno de los SBOM" -f ref=main \
  -f cron="0 3 * * *" -f cron_timezone="America/Bogota" -f active=true | jq -c '{id, cron, ref, active}'
```

**Verifica**:

```bash
glab api "projects/$PP/pipeline_schedules" | jq -c '.[] | {id, description, ref, active, next_run_at}'
```

`ref` sale como `refs/heads/main` en 19.5.9: la API guarda la referencia completa aunque le pases `main`.

---

## Paso 5: Un escaneo limpio

**Por qué**: no hace falta esperar a las tres de la madrugada. `play` lanza el programa ahora, con el mismo usuario y las mismas variables.

```bash
SID=$(glab api "projects/$PP/pipeline_schedules" | jq -r '.[0].id')
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10
glab ci status --live --branch main --repo <grupo>/infra/plataforma
```

**Verifica**: los dos jobs en verde. En el log de `escaneo-sbom`, Trivy detecta el sistema:

```
Detected OS	family="alpine" version="3.24.4"
…
Sin CVE HIGH ni CRITICAL sin aceptar
```

Si en tu instancia aparecen CVE, es que la base de hoy conoce algo que `.trivyignore.yaml` de `app` no acepta: el escaneo funciona, y lo que toca es el paso 6 de verdad, no de simulacro.

---

## Paso 6: El día que caducan las excepciones

**Por qué**: `.trivyignore.yaml` de `app` acepta CVE con fecha de caducidad (Semana 19). El día que caducan, nadie se acuerda. El escaneo sí. `SIN_EXCEPCIONES=true` simula ese día sin tocar `app`: la variable se añade **al programa**, no al proyecto, y se borra al terminar.

```bash
glab api --method POST "projects/$PP/pipeline_schedules/$SID/variables" -f key=SIN_EXCEPCIONES -f value=true
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10 && glab ci status --live --branch main --repo <grupo>/infra/plataforma
```

El job termina en verde (encontrar CVE no es un fallo del escaneo: es su trabajo) y en su log:

```
Total: 1 (UNKNOWN: 0, LOW: 0, MEDIUM: 0, HIGH: 1, CRITICAL: 0)
CVE sin aceptar: CVE-2026-140044
```

```bash
glab api graphql -f query='{ project(fullPath: "<grupo>/infra/plataforma") {
  alertManagementAlerts(first: 1) { nodes { iid title severity monitoringTool status description issue { iid } } } } }' \
  | jq -c '.data.project.alertManagementAlerts.nodes[0]'
```

Una alerta `HIGH`, de `trivy`, con las CVE en la descripción, y su incidencia. Lánzalo otra vez con la variable: la alerta **no** se duplica, sube su `eventCount`.

Ahora el día después. Borra la variable y vuelve a lanzar: sin CVE sin aceptar, el job envía el `end_time` y la alerta se resuelve.

```bash
glab api --method DELETE "projects/$PP/pipeline_schedules/$SID/variables/SIN_EXCEPCIONES"
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
```

**Verifica**: la alerta en `RESOLVED` y su incidencia cerrada. Escribe en la incidencia síntoma, causa y decisión, como en la práctica 03: aquí la decisión es la fecha real en que caducan las excepciones de `app` y qué harás ese día.

> [!NOTE]
> En el laboratorio en que se escribió esta práctica, las tres excepciones de `app` caducan el **26 de diciembre de 2026**. Ese día, sin simulacro, la alerta se abre sola. Es la promesa de la Semana 19 cumplida: el riesgo aceptado vuelve a la mesa sin que nadie lo recuerde.

---

## ✅ Resultado

- [ ] `infra/plataforma` en la *allowlist* del *job token* de `app`
- [ ] La integración HTTP activa y su token en una variable protegida, enmascarada y oculta
- [ ] `sbom-cyclonedx` y `escaneo-sbom` en `main`, solo en pipelines programados
- [ ] Un programa diario activo sobre `main`
- [ ] Un escaneo limpio, un simulacro que abrió alerta e incidencia, y su resolución

```bash
./scripts/verificar-semana.sh 21
```

Pasan todas menos `slo-documentado`, que es del proyecto.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `sbom-cyclonedx`: `wget: server returned error: HTTP/1.1 403 Forbidden` | `infra/plataforma` fuera de la *allowlist* de `app` | Paso 1 |
| `sbom-cyclonedx`: `404 Not Found` | No hay ningún pipeline de `main` de `app` con `sbom` en verde, o su artefacto caducó (30 días) | Lanza un pipeline de `main` en `app` |
| `Unsupported os family="none"` en Trivy | Escaneas el SPDX en lugar del CycloneDX | `trivy sbom … imagen.cdx.json` |
| `git clone`: `Failed to connect to localhost port 8888` | `CI_REPOSITORY_URL` en lugar de la URL de la API | Paso 3 |
| `escaneo-sbom` se queda sin variables | El programa corre sobre una rama no protegida | `ref=main` y `main` protegida |
| `wget: server returned error: HTTP/1.1 401` | Token mal copiado | Regenera el token en la integración y actualiza la variable |
| `HTTP/1.1 400` al abrir la alerta | El JSON roto: una comilla en la descripción | La descripción solo lleva identificadores de CVE |
| Una alerta nueva cada noche | La huella cambia | `fingerprint` fijo |
| El simulacro no encuentra nada | La base de Trivy de hoy no tiene CVE HIGH para tu imagen | Normal si `app` se reconstruyó con una base nueva; el simulacro solo enseña algo si `.trivyignore.yaml` acepta alguna |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — SLO y alertas](03-slo-y-alertas.md) | [Proyecto de la semana](../3-proyecto/README.md) |
