# Práctica 03 — `app` firmada

> `app` consume `seguridad@1`, así que `1.4.0` ya está en su próximo pipeline: sin cambiar nada, su próxima merge request tendrá `politicas` y `sbom`, y su `main`, `firmar`. Faltan tres cosas: decirle que el registry es HTTP, que `publicar-paquete` espere a la firma y suba la atestación, y pagar la deuda de la base por etiqueta, que `politicas` no deja pasar.

**Duración estimada**: 45 min
**Prerrequisitos**: Práctica 02 completada · Teoría [03](../1-teoria/03-firmar-con-cosign.md) y [04](../1-teoria/04-atestaciones-y-procedencia.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `inseguro` y `publicar-paquete` con la atestación | — |
| 2 | La merge request, parada por `politicas` | `app-firma` |
| 3 | La base de `app` por digest | `base-por-digest` |
| 4 | `main` firmada, y el paquete con su atestación en el registro | `main-firmada` |
| 5 | Imagen y paquete verificados desde fuera, y las firmas protegidas | — |

`infra/entornos` todavía no comprueba nada: el despliegue de esta práctica pasa igual que en la Semana 19. La puerta llega en la práctica 04.

---

## Paso 1: El pipeline de `app`

**Por qué**: `firmar` atesta el `.tgz` del job `package` (el input `paquete` tiene ese nombre por defecto) y lo deja en `paquete.sbom.bundle`. Quien sube el paquete al registro tiene que esperar a que exista y subirlo al lado. `publicar-paquete` pasa al stage `deploy` porque `firmar` está en `seguridad`, que va detrás de `package`. Un job no puede necesitar a otro de un stage posterior.

```bash
IID=$(curl -s --request POST "$API/projects/$P/issues" -H "$H" \
  --data-urlencode "title=app firmada: imagen y paquete con su SBOM" \
  --data-urlencode "description=seguridad 1.4.0 firma en main. publicar-paquete sube la atestación. La base de la imagen por digest. Ver Semana 20." \
  | jq -r .iid)
cd /ruta/a/tus/clones/app && git switch main && git pull --ff-only
git switch -c "$IID-app-firmada"

sed -i '/^      rutas_imagen: \*rutas-imagen$/a\      inseguro: true             # solo laboratorio: HTTP' .gitlab-ci.yml
awk '/^publicar-paquete:$/ { fuera = 1 } fuera && /^$/ { fuera = 0; next } !fuera' .gitlab-ci.yml > /tmp/ci.yml \
  && mv /tmp/ci.yml .gitlab-ci.yml
cat >> .gitlab-ci.yml <<'EOF'

publicar-paquete:
  stage: deploy
  image: ${CI_DEPENDENCY_PROXY_GROUP_IMAGE_PREFIX}/alpine:3.24.2@sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6
  needs:
    - package
    - job: firmar
      optional: true   # en release/* no se firma: el paquete se publica, pero infra/entornos no lo desplegará
  rules:
    - !reference [package, rules]
  variables:
    GIT_STRATEGY: none
  before_script:
    - apk add --no-cache curl
  script:
    - VERSION=${CI_COMMIT_TAG#v}
    - VERSION=${VERSION:-$CI_COMMIT_SHA}
    - BASE="$CI_API_V4_URL/projects/$CI_PROJECT_ID/packages/generic/app/$VERSION"
    - 'curl --fail-with-body -sS -H "JOB-TOKEN: $CI_JOB_TOKEN" --upload-file *.tgz "$BASE/app.tgz"'
    - |
      if [ -f paquete.sbom.bundle ]; then
        curl --fail-with-body -sS -H "JOB-TOKEN: $CI_JOB_TOKEN" --upload-file paquete.sbom.bundle "$BASE/app.sbom.bundle"
      fi
EOF
git diff --stat
```

| Cambio | Por qué |
|---|---|
| `inseguro: true` en el `include` de `seguridad` | `firmar` habla con el registry por HTTP, como `imagen` |
| `stage: deploy` | `firmar` va en `seguridad`, después de `package` |
| `alpine:3.24.2@sha256:…` | La imagen que sube el paquete firmado, por digest, como la base de `app` del paso 3. El dependency proxy sirve el digest igual que la etiqueta |
| `optional: true` en `firmar` | En `release/*`, `firmar` no existe (sus reglas son `main` y tags) y, sin `optional`, el pipeline ni se crearía |
| El `if` del bundle | Sin firma no hay bundle. Se publica el paquete igual, y la puerta de `infra/entornos` lo rechazará: un paquete sin firmar no desaparece por no subir su bundle |

**Verifica**: `1 file changed`. Con `git diff` ves `publicar-paquete` borrado de su sitio y añadido al final, con `stage: deploy`. Si tu `publicar-paquete` de la Semana 13 tenía otra imagen o más líneas, compáralas en el `diff` y conserva las tuyas.

---

## Paso 2: La merge request

**Por qué**: es la primera vez que `politicas` lee el `Dockerfile` de `app`. Ya sabes qué va a decir (práctica 01, paso 4); lo que ves ahora es cómo lo dice en el sitio donde se decide la fusión.

```bash
git commit -S -am "ci: publicar-paquete espera a la firma y sube la atestación"
git push -u origin HEAD -o merge_request.create -o merge_request.target=main \
  -o merge_request.title="ci: app firmada" -o merge_request.description="Closes #$IID"
MR=$(curl -s -H "$H" "$API/projects/$P/merge_requests?source_branch=$(git branch --show-current)&state=opened" | jq -r '.[0].iid')
sleep 10
PIPE=$(curl -s -H "$H" "$API/projects/$P/merge_requests/$MR" | jq -r .head_pipeline.id)
esperar "$P" "$PIPE"
curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/test_report_summary" \
  | jq -c '[.test_suites[] | select(.name | IN("politicas", "trivy")) | {name, total_count, failed_count}]'
curl -s -H "$H" "$API/projects/$P/merge_requests/$MR" | jq -r .detailed_merge_status
```

**Verifica**: `failed`; `politicas` con `total_count: 2` y `failed_count: 1` (la regla de digest falla y la de `USER` pasa: la imagen de `app` ya corre como `node`); `trivy` sin fallos; y `ci_must_pass`. En la pestaña de tests de la merge request, `politicas` con `Dockerfile - FROM node:22.23.4-alpine3.24 no va fijada por digest`.

---

## Paso 3: La base, por digest

**Por qué**: es lo que la Semana 19 dejó escrito como pendiente. Con el digest, la base ya no cambia sin un commit, aunque alguien vuelva a publicar la misma etiqueta. Y cuando quieras otra versión, la cambias tú, en una merge request que pasa por Trivy.

```bash
docker pull -q node:22.23.4-alpine3.24 > /dev/null
D=$(docker inspect --format '{{index .RepoDigests 0}}' node:22.23.4-alpine3.24); echo "$D"
sed -i "s|^FROM node:22.23.4-alpine3.24\$|FROM node:22.23.4-alpine3.24@${D#*@}|" Dockerfile
grep '^FROM' Dockerfile
git commit -S -am "fix: base de la imagen fijada por digest"
git push
sleep 10
PIPE=$(curl -s -H "$H" "$API/projects/$P/merge_requests/$MR" | jq -r .head_pipeline.id)
esperar "$P" "$PIPE"
fusionar "$P" "$MR"
```

**Verifica**: `node@sha256:0e1754758c2d…`, la línea `FROM node:22.23.4-alpine3.24@sha256:0e17…`, el pipeline en `success` y `state: merged`. El cambio de base no reconstruye nada distinto: el digest es el de la misma etiqueta que ya usabas. Trivy da el mismo resultado que antes.

---

## Paso 4: `main`, firmada

**Por qué**: el pipeline de `main` es el único que tiene la clave. Es la primera firma de verdad de `app`.

```bash
git switch main && git pull --ff-only
SHA=$(git rev-parse HEAD)
sleep 10   # el pipeline de la fusión tarda unos segundos en existir
PIPE=$(curl -s -H "$H" "$API/projects/$P/pipelines?ref=main&sha=$(git rev-parse HEAD)&per_page=1" | jq -r '.[0].id')
esperar "$P" "$PIPE"
curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/jobs" | jq -r 'sort_by(.id) | .[] | "\(.stage)\t\(.name)\t\(.status)"'
PK=$(curl -s -H "$H" "$API/projects/$P/packages?package_type=generic&package_name=app&package_version=$SHA" | jq -r '.[0].id')
curl -s -H "$H" "$API/projects/$P/packages/$PK/package_files" | jq -r '.[] | "\(.file_name)\t\(.size)"'
```

**Verifica**: `success`. En `seguridad`, `politicas`, `sbom` y `firmar` en `success`; en `deploy`, `publicar-paquete` y el disparo a `infra/entornos`, también en verde: todavía despliega sin mirar. En el registro, dos archivos en la versión del SHA:

```
app.tgz          7205
app.sbom.bundle  4263
```

Los tamaños pueden variar unos bytes.

---

## Paso 5: Comprobarlo desde fuera

**Por qué**: la imagen y el paquete se verifican con `claves/app/cosign.pub`, la que acabará en `infra/entornos`. Y la atestación del paquete se abre para ver lo que leerá la política: de qué commit es y qué licencias declara.

```bash
JOB=$(curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/jobs" | jq -r '.[] | select(.name == "firmar") | .id')
REF=$(curl -s -H "$H" "$API/projects/$P/jobs/$JOB/trace" | grep -ao 'Firmada [^[:space:]]*' | tail -1 \
  | sed 's/^Firmada gitlab:5050/localhost:5050/'); echo "$REF"
cosign verify --key claves/app/cosign.pub --insecure-ignore-tlog=true --allow-http-registry "$REF" 2>/dev/null \
  | jq -c '.[0].critical.image'

curl -s -H "$H" -o ~/bc-s20/app.tgz         "$API/projects/$P/packages/generic/app/$SHA/app.tgz"
curl -s -H "$H" -o ~/bc-s20/app.sbom.bundle "$API/projects/$P/packages/generic/app/$SHA/app.sbom.bundle"
cosign verify-blob-attestation --key claves/app/cosign.pub --insecure-ignore-tlog=true --type spdxjson \
  --bundle app.sbom.bundle app.tgz 2>&1 | tail -1
jq -r .dsseEnvelope.payload ~/bc-s20/app.sbom.bundle | base64 -d \
  | jq -r '.predicate.packages[] | "\(.name)\t\(.versionInfo)\t\(.licenseDeclared)"'

curl -s --request POST "$API/projects/$P/registry/protection/tag/rules" -H "$H" \
  --data-urlencode 'tag_name_pattern=sha256-.*' \
  --data minimum_access_level_for_push=maintainer --data minimum_access_level_for_delete=maintainer \
  | jq -c '{tag_name_pattern, minimum_access_level_for_push}'
```

**Verifica**: el digest de la imagen; `Verified OK` para el paquete; y el SBOM de dentro de la atestación:

```
app                      0.2.0     NOASSERTION
plataforma-…/app         <SHA>     NOASSERTION
```

El SHA de la segunda línea es `$SHA`. Y la regla de las etiquetas `sha256-.*` creada. Ya tienes todo lo que necesita la puerta. La primera línea no la va a dejar pasar.

---

## ✅ Resultado

- [ ] `app` con `inseguro: true` en `seguridad`, y `publicar-paquete` en `deploy`, esperando a `firmar`
- [ ] La merge request parada por `politicas` y desbloqueada con la base por digest
- [ ] `main` con `politicas`, `sbom` y `firmar` en verde
- [ ] `app.tgz` y `app.sbom.bundle` en la versión del SHA, verificados desde tu terminal
- [ ] Las etiquetas `sha256-*` de `app` protegidas

```bash
./scripts/verificar-semana.sh 20
```

Pasan además `app-firma`, `base-por-digest` y `main-firmada`.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| El pipeline no se crea: `publicar-paquete job: need firmar is not defined in current or prior stages` | `publicar-paquete` se quedó en `package` | `stage: deploy` (paso 1) |
| El pipeline de `release/*` no se crea: `'publicar-paquete' job needs 'firmar' job, but 'firmar' does not exist` | Falta `optional: true` | Paso 1 |
| `trivy` falla con CVE de la base que en la Semana 19 no estaban | La base de datos de Trivy cambia cada día; la imagen no | Si hay una base nueva con 7 días o más que las arregle, cámbiala (con su digest). Si no, excepción con fecha en `.trivyignore.yaml` (Semana 19, teoría 07), aprobada por `revisor` |
| `firmar` no aparece en `main` | `main` no está protegida, o la regla `CI_COMMIT_REF_PROTECTED` no se cumple | `GET /projects/:id/protected_branches` |
| `firmar`: `La clave no ha llegado` | Las variables del paso 2 de la práctica 01 no están en `app` | `GET …/variables` |
| `publicar-paquete` sube `app.tgz` pero no el bundle | `firmar` no corrió (rama sin firma) o no dejó artefacto | En `main` debe haber `paquete.sbom.bundle` en los artefactos de `firmar` |
| `publicar-paquete` no arranca: `failed to pull image "…/dependency_proxy/containers/alpine:3.24.2"` con `unexpected commit digest` | Quien lanzó el pipeline es administrador sin 2FA y pasó el margen de la Semana 18: el dependency proxy contesta al job token con una redirección a `/-/profile/two_factor_auth`, no con la imagen | Configura el 2FA de esa cuenta (Semana 18, práctica 01) y reintenta el job |
| `publicar-paquete` no arranca: `target.Size must be greater than zero` (runner `19.5.4` o posterior) | El mismo caso de la fila anterior: el runner nuevo lo dice con otro mensaje | Configura el 2FA de esa cuenta (Semana 18, práctica 01) y reintenta el job |
| `verify-blob-attestation`: `digests do not match` | Descargaste otro `app.tgz` (de otro SHA, o el registro tiene dos en esa versión) | `package_files` del paso 4: si hay dos `app.tgz`, lee la práctica 04 |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — `seguridad` firma](02-el-componente-cadena.md) | [Práctica 04 — La puerta de `infra/entornos`](04-la-puerta-de-infra.md) |
