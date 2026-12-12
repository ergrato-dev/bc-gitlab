# Práctica 02 — `seguridad` firma

> El componente `seguridad` de la Semana 19 escanea y para. Desde esta práctica, además, revisa el `Dockerfile` con Conftest, genera los dos SBOM con Syft y, solo en `main` o en un tag protegido, firma la imagen y atesta imagen y paquete con Cosign. Lo pruebas en `ci/componentes`, que tiene su propia clave y su propia imagen de prueba, y lo publicas como `1.4.0`. La primera víctima de la política nueva es tu propia imagen de prueba.

**Duración estimada**: 60 min
**Prerrequisitos**: Práctica 01 completada · Teoría [02](../1-teoria/02-el-sbom-con-syft.md) a [05](../1-teoria/05-politicas-con-conftest.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `imagen` deja `imagen.ref` | `imagen-deja-referencia` |
| 2 | `seguridad` con `politicas`, `sbom` y `firmar` | `herramientas-por-digest`, `firma-sin-sigstore-publico`, `politica-del-dockerfile-probada` |
| 3 | `ci/componentes` pasa los inputs nuevos | — |
| 4 | La merge request, parada por la política | — |
| 5 | La imagen de prueba por digest, `main` firmada y verificada desde fuera | `componentes-firma-en-main` |
| 6 | `1.4.0` publicada | `cadena-publicada` |

Si has cerrado la terminal, repite el paso 0 de la práctica 01 (bloque y funciones).

---

## Paso 1: `imagen` dice qué subió

**Por qué**: `firmar` tiene que firmar el digest exacto que acaba de subir kaniko, no una etiqueta (teoría 03, apartado 2.1). kaniko ya escribe `imagen.digest`; lo que falta es dejarlo como artefacto junto con el registro y la ruta, que es lo que `firmar` necesita para pedir el token del registry.

```bash
IIDC=$(curl -s --request POST "$API/projects/$PC/issues" -H "$H" \
  --data-urlencode "title=seguridad firma: SBOM, Cosign y Conftest" \
  --data-urlencode "description=politicas (Dockerfile por digest), sbom (imagen y paquete) y firmar (solo refs protegidas). Ver Semana 20." \
  | jq -r .iid)
cd /ruta/a/tus/clones/componentes && git switch main && git pull --ff-only
git switch -c "$IIDC-seguridad-firma"
sed -i 's/^    paths: \[imagen.tar\]$/    paths: [imagen.tar, imagen.ref]/' templates/imagen.yml
sed -i 's|^    - echo "Subida \$CI_REGISTRY/\$RUTA@\$(cat imagen.digest)"$|    - echo "$REGISTRO/$RUTA@$(cat imagen.digest)" > imagen.ref\n&|' templates/imagen.yml
git diff --stat templates/imagen.yml
grep -n 'imagen.ref' templates/imagen.yml
```

**Verifica**: `1 file changed, 2 insertions(+), 1 deletion(-)` y dos líneas con `imagen.ref`: la de `paths` y el `echo … > imagen.ref`, justo encima del `echo "Subida …"`. En merge requests `imagen` sale antes de subir nada, así que `imagen.ref` solo existe en `main` y en tags, que es donde se firma.

---

## Paso 2: `templates/seguridad.yml`

**Por qué**: tres inputs y tres jobs. Las políticas van **dentro** de la plantilla, como las reglas de Semgrep (Semana 19): quien consume el componente no puede cambiarlas, solo pedir una excepción. El heredoc se llama `REGO` y no `REGLAS` para que el job `reglas-semgrep` de `ci/componentes`, que extrae los bloques `<<'REGLAS'`, no se lleve también el Rego.

Los inputs, delante del `---`:

```bash
cat > /tmp/inputs-s20.yml <<'EOF'
    dockerfile:
      description: Dockerfile que revisa la política de Conftest, relativo a la raíz del repositorio
      default: Dockerfile
    paquete:
      description: Job que deja un .tgz como artefacto. Si existe en el pipeline, se atesta con su SBOM
      default: package
    inseguro:
      description: Registry por HTTP, sin TLS. Solo laboratorio
      type: boolean
      default: false
EOF
awk 'NR == FNR { b = b $0 "\n"; next } /^---$/ && !hecho { printf "%s", b; hecho = 1 } { print }' \
  /tmp/inputs-s20.yml templates/seguridad.yml > /tmp/seguridad.yml && mv /tmp/seguridad.yml templates/seguridad.yml
rm /tmp/inputs-s20.yml
sed -n '/^    dockerfile:/,/^---$/p' templates/seguridad.yml | tail -3
```

**Verifica**: `      type: boolean`, `      default: false` y `---`.

Los jobs, al final:

```bash
cat >> templates/seguridad.yml <<'EOF'

politicas:
  extends: .componente-seguridad
  image:
    name: openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
    entrypoint: [""]
  variables:
    DOCKERFILE: $[[ inputs.dockerfile ]]
  script:
    - |
      mkdir -p /plataforma/politicas && cat > /plataforma/politicas/dockerfile.rego <<'REGO'
      package dockerfile

      # Nombres de las etapas (FROM … AS nombre): un FROM que apunta a una etapa no es una imagen.
      etapas contains lower(i.Value[2]) if {
      	some i in input
      	i.Cmd == "from"
      	count(i.Value) == 3
      }

      deny contains msg if {
      	some i in input
      	i.Cmd == "from"
      	imagen := i.Value[0]
      	not lower(imagen) in etapas
      	imagen != "scratch"
      	not contains(imagen, "@sha256:")
      	msg := sprintf("FROM %s no va fijada por digest", [imagen])
      }

      warn contains "la imagen final corre como root: falta USER" if {
      	not usuario_final
      }

      usuario_final if {
      	some i in input
      	i.Cmd == "user"
      	not i.Value[0] in {"root", "0"}
      }
      REGO
      cat > /plataforma/politicas/dockerfile_test.rego <<'REGO'
      package dockerfile

      test_etiqueta_falla if {
      	count(deny) == 1 with input as [{"Cmd": "from", "Value": ["node:22"]}]
      }

      test_digest_y_etapa_pasan if {
      	count(deny) == 0 with input as [
      		{"Cmd": "from", "Value": ["node:22@sha256:0", "AS", "build"]},
      		{"Cmd": "from", "Value": ["build"]},
      	]
      }
      REGO
    - conftest verify --policy /plataforma/politicas
    - conftest test --parser dockerfile --policy /plataforma/politicas --namespace dockerfile --output junit "$DOCKERFILE" > politicas.junit.xml || true
    - conftest test --parser dockerfile --policy /plataforma/politicas --namespace dockerfile "$DOCKERFILE"
  artifacts:
    when: always
    expire_in: 30 days
    reports:
      junit: politicas.junit.xml

sbom:
  extends: .componente-seguridad
  needs:
    - job: $[[ inputs.imagen ]]
      artifacts: true
  rules:
    - !reference [trivy, rules]
  image:
    name: anchore/syft:v1.57.1-debug@sha256:7ad39148c501522cec0b54eb160e3e3c26976aee0fc3eec20588d5f27d86f2b1
    entrypoint: [""]
  variables:
    SYFT_CHECK_FOR_APP_UPDATE: "false"
  script:
    - /syft docker-archive:imagen.tar --source-name "$CI_PROJECT_PATH" --source-version "$CI_COMMIT_SHA"
      -o spdx-json=imagen.spdx.json -o syft-table
    - /syft dir:. --exclude ./imagen.tar --source-name "$CI_PROJECT_PATH" --source-version "$CI_COMMIT_SHA"
      -o spdx-json=paquete.spdx.json -o syft-table
  artifacts:
    when: on_success
    expire_in: 30 days
    paths: [imagen.spdx.json, paquete.spdx.json]

firmar:
  extends: .componente-seguridad
  needs:
    - job: $[[ inputs.imagen ]]
      artifacts: true
    - job: sbom
      artifacts: true
    - job: $[[ inputs.paquete ]]
      artifacts: true
      optional: true
    - job: semgrep
      artifacts: false
    - job: gitleaks
      artifacts: false
    - job: osv-scanner
      artifacts: false
    - job: trivy
      artifacts: false
    - job: politicas
      artifacts: false
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
      when: never
    - if: $CI_COMMIT_REF_PROTECTED != "true"
      when: never
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
    - if: $CI_COMMIT_TAG
  image:
    name: ghcr.io/sigstore/cosign/cosign:v3.1.4-dev@sha256:8af1a2cf9fba903fdfc6bdafdc25f7b13ef34ad722095543ea787fb96f7240c1
    entrypoint: [""]
  script:
    - ': "${COSIGN_PRIVATE_KEY:?La clave no ha llegado: firmar solo corre en ramas y tags protegidos}"'
    - ': "${COSIGN_PASSWORD:?Falta COSIGN_PASSWORD}"'
    # Sin Sigstore público: ni configuración por TUF ni registro de transparencia (teoría 03).
    - FIRMA="--key $COSIGN_PRIVATE_KEY --use-signing-config=false --tlog-upload=false -y"
    - HTTP=""; if [ "$[[ inputs.inseguro ]]" = true ]; then HTTP="--allow-http-registry"; fi
    # imagen.ref lo deja el componente imagen: registro/ruta@sha256:…, lo que se subió de verdad.
    - IMAGEN=$(cat imagen.ref); REGISTRO=${IMAGEN%%/*}; RUTA=${IMAGEN#*/}; RUTA=${RUTA%@*}
    - >-
      TOKEN=$(wget -qO- --header "Authorization: Basic $(printf 'gitlab-ci-token:%s' "$CI_JOB_TOKEN" | base64 | tr -d '\n')"
      "$CI_SERVER_URL/jwt/auth?service=container_registry&scope=repository:$RUTA:push,pull"
      | sed -E 's/.*"token":"([^"]+)".*/\1/')
    - '[ -n "$TOKEN" ] || { echo "El registry no ha dado token para $RUTA"; exit 1; }'
    - export DOCKER_CONFIG="$(mktemp -d)"
    - printf '{"auths":{"%s":{"registrytoken":"%s"}}}' "$REGISTRO" "$TOKEN" > "$DOCKER_CONFIG/config.json"
    - cosign sign $FIRMA $HTTP "$IMAGEN"
    - cosign attest $FIRMA $HTTP --type spdxjson --predicate imagen.spdx.json "$IMAGEN"
    - |
      for f in *.tgz; do
        [ -f "$f" ] || continue
        cosign attest-blob $FIRMA --type spdxjson --predicate paquete.spdx.json --bundle paquete.sbom.bundle "$f"
      done
    - echo "Firmada $IMAGEN"
  artifacts:
    expire_in: 1 week
    paths: [paquete.sbom.bundle]
EOF
```

| Job | Corre | Por qué así |
|---|---|---|
| `politicas` | Como los escáneres: merge requests, `main` y tags | `conftest verify` primero: si alguien rompe la regla, falla su prueba antes que el `Dockerfile` de nadie |
| `politicas`, regla `etapas` | — | `FROM build` en un `Dockerfile` multietapa apunta a una etapa, no a una imagen: no lleva digest |
| `politicas`, `warn` de `USER` | — | Aviso, no fallo (teoría 05, apartado 2.1): la imagen de prueba de `ci/componentes` corre como root |
| `sbom` | Con las mismas reglas que `trivy` | Necesita `imagen.tar`, que solo existe si `imagen` corrió |
| `sbom`, `dir:.` | — | El SBOM del paquete sale del commit, con el SHA como versión de la raíz (teoría 04, apartado 2.3) |
| `firmar`, `needs` | Detrás de los cinco controles | Se firma lo que pasó todo. `artifacts: false` en los controles: solo espera a que terminen |
| `firmar`, `optional: true` en `paquete` | — | En un proyecto sin `package` (como `ci/componentes`), `firmar` firma solo la imagen |
| `firmar`, `rules` | Solo refs protegidas, `main` o tags | Lo mismo que la variable protegida, dicho otra vez por si alguien la desprotege (teoría 03, apartado 3) |
| `firmar`, el token | — | La trampa del *realm* de la Semana 13, resuelta igual que en `imagen` |

```bash
for i in anchore/syft ghcr.io/sigstore/cosign/cosign openpolicyagent/conftest; do grep -c "$i:[^ @]*@sha256:" templates/seguridad.yml; done
grep -c -- '--tlog-upload=false' templates/seguridad.yml
```

**Verifica**: `1`, `1`, `1` y `1`.

---

## Paso 3: `ci/componentes` se prueba con los inputs nuevos

**Por qué**: el `Dockerfile` de prueba no está en la raíz, y el registry del laboratorio es HTTP. Sin `dockerfile`, `politicas` falla con `open Dockerfile: no such file or directory`; sin `inseguro`, `firmar` falla en `main` con `http: server gave HTTP response to HTTPS client`.

```bash
sed -i '/^      lockfile: tests\/npm\/package-lock.json$/a\      dockerfile: tests/imagen/Dockerfile\n      inseguro: true             # solo laboratorio: HTTP' .gitlab-ci.yml
sed -n '/seguridad@/,/rutas_imagen:/p' .gitlab-ci.yml
```

**Verifica**: el `include` de `seguridad` con `stage`, `lockfile`, `dockerfile`, `inseguro` y `rutas_imagen`. El pipeline de la merge request lo valida de verdad, con el componente de la rama.

---

## Paso 4: La merge request

**Por qué**: el pipeline de la merge request es la primera ejecución de `politicas` y `sbom`. `firmar` no aparece: la rama no está protegida.

```bash
cat >> README.md <<'EOF'

## seguridad: política, SBOM y firma (1.4.0)

- `politicas`: Conftest sobre el `Dockerfile` (input `dockerfile`). Cada `FROM` por digest; `USER` distinto de root, como aviso. JUnit al widget de tests.
- `sbom`: Syft. `imagen.spdx.json` desde `imagen.tar` y `paquete.spdx.json` desde el código del commit.
- `firmar`: solo en `main` y en tags protegidos. Firma y atesta la imagen (`imagen.ref`) y atesta el `.tgz` del job `paquete` si existe (`paquete.sbom.bundle`). Necesita `COSIGN_PRIVATE_KEY` (archivo, protegida) y `COSIGN_PASSWORD` (protegida, enmascarada) en el proyecto. Sin Sigstore público.
- `inseguro: true` solo en un laboratorio con registry HTTP.

## imagen: `imagen.ref`

Desde `1.4.0`, en `main` y en tags, `imagen` deja `imagen.ref` (`registro/ruta@sha256:…`) junto a `imagen.tar`.
EOF
git add templates/ .gitlab-ci.yml README.md
git commit -S -m "feat: seguridad revisa el Dockerfile, genera el SBOM y firma"
git push -u origin HEAD -o merge_request.create -o merge_request.target=main \
  -o merge_request.title="feat: seguridad firma" -o merge_request.description="Closes #$IIDC"
MRC=$(curl -s -H "$H" "$API/projects/$PC/merge_requests?source_branch=$(git branch --show-current)&state=opened" | jq -r '.[0].iid')
sleep 10
PIPE=$(curl -s -H "$H" "$API/projects/$PC/merge_requests/$MRC" | jq -r .head_pipeline.id)
esperar "$PC" "$PIPE"
curl -s -H "$H" "$API/projects/$PC/pipelines/$PIPE/test_report" \
  | jq -r '.test_suites[] | select(.failed_count > 0) | .name as $s | .test_cases[] | select(.status=="failed") | "\($s)\t\(.name)"'
```

**Verifica**: `failed`, y dos líneas:

```
politicas	tests/imagen/Dockerfile - la imagen final corre como root: falta USER
politicas	tests/imagen/Dockerfile - FROM alpine:3.24.3 no va fijada por digest
```

En el JUnit de Conftest, un `warn` también sale como caso fallido: la merge request lo enseña. Pero el job lo decide la segunda pasada, la de texto, y ahí un `warn` no cambia el código de salida. Lo que tumba `politicas` es el `deny` del digest. La imagen de prueba sigue corriendo como root a propósito: es una imagen de prueba que nadie despliega, y el aviso se queda visible.

Los cuatro escáneres y `sbom` en `success`. El componente acaba de encontrar la misma deuda que la práctica 01 encontró en `app`, en su propia casa.

---

## Paso 5: La imagen de prueba, por digest

**Por qué**: el digest que se fija es el del **índice** multiplataforma, el que devuelve `docker pull` por etiqueta. Así la línea sigue valiendo en una máquina `arm64`. La etiqueta se queda delante del `@` para que una persona sepa qué versión es; el que manda es el digest.

```bash
docker pull -q alpine:3.24.3 > /dev/null
D=$(docker inspect --format '{{index .RepoDigests 0}}' alpine:3.24.3); echo "$D"
sed -i "s|^FROM alpine:3.24.3\$|FROM alpine:3.24.3@${D#*@}|" tests/imagen/Dockerfile
grep FROM tests/imagen/Dockerfile
git commit -S -am "fix: imagen de prueba fijada por digest"
git push
sleep 10
PIPE=$(curl -s -H "$H" "$API/projects/$PC/merge_requests/$MRC" | jq -r .head_pipeline.id)
esperar "$PC" "$PIPE"
fusionar "$PC" "$MRC"
git switch main && git pull --ff-only
sleep 10   # el pipeline de la fusión tarda unos segundos en existir
PIPE=$(curl -s -H "$H" "$API/projects/$PC/pipelines?ref=main&sha=$(git rev-parse HEAD)&per_page=1" | jq -r '.[0].id')
esperar "$PC" "$PIPE"
JOB=$(curl -s -H "$H" "$API/projects/$PC/pipelines/$PIPE/jobs" | jq -r '.[] | select(.name == "firmar") | .id')
curl -s -H "$H" "$API/projects/$PC/jobs/$JOB/trace" | grep -ao 'Firmada [^[:space:]]*' | tail -1
```

**Verifica**: `alpine@sha256:be2656061b53…` y la línea `FROM` con él. La merge request en verde, `state: merged`, el pipeline de `main` en `success`, y en el log de `firmar`:

```
Firmada gitlab:5050/plataforma-<tu-dominio>/ci/componentes/prueba@sha256:…
```

En el mismo log verás dos avisos de Cosign sobre `--use-signing-config` y `--tlog-upload` *deprecated* (teoría 03, apartado 2.4), y `ERROR: No files to upload` en la subida de artefactos: `ci/componentes` no tiene `.tgz`, así que no hay `paquete.sbom.bundle`. El job termina en `success`.

Ahora, desde fuera. Lo que importa de una firma es que la compruebe alguien que no la hizo:

```bash
REF=$(curl -s -H "$H" "$API/projects/$PC/jobs/$JOB/trace" | grep -ao 'Firmada [^[:space:]]*' | tail -1 \
  | sed 's/^Firmada gitlab:5050/localhost:5050/'); echo "$REF"
mkdir -p ~/bc-s20/docker && ( umask 077
  printf '{"auths":{"localhost:5050":{"auth":"%s"}}}' "$(printf '%s:%s' "$(curl -s -H "$H" "$API/user" | jq -r .username)" "$GITLAB_TOKEN" | base64 -w0)" \
    > ~/bc-s20/docker/config.json )
cosign verify --key claves/componentes/cosign.pub --insecure-ignore-tlog=true --allow-http-registry "$REF" 2>/dev/null \
  | jq -c '.[0].critical.image'
cosign verify-attestation --key claves/componentes/cosign.pub --insecure-ignore-tlog=true --allow-http-registry \
  --type spdxjson "$REF" 2>/dev/null | head -1 | jq -r .payload | base64 -d | jq '.predicate.packages | length'
cosign verify --key claves/app/cosign.pub --insecure-ignore-tlog=true --allow-http-registry "$REF" 2>&1 | tail -1
curl -s -H "$H" "$API/projects/$PC/registry/repositories?tags=true" | jq -r '.[].tags[].name' | grep '^sha256-'
```

**Verifica**: `{"docker-manifest-digest":"sha256:…"}` con el mismo digest de `$REF`; un número de paquetes (los de Alpine más `prueba.txt`); con la clave de `app`, `accepted signatures do not match threshold`; y una etiqueta `sha256-<digest>` en el registry: es la firma (teoría 03, apartado 2.2). `~/bc-s20/docker/config.json` lleva tu token: no lo copies a ningún sitio, y se borra al final del proyecto.

Protege esas etiquetas para que un Developer no pueda escribir encima ni borrarlas:

```bash
curl -s --request POST "$API/projects/$PC/registry/protection/tag/rules" -H "$H" \
  --data-urlencode 'tag_name_pattern=sha256-.*' \
  --data minimum_access_level_for_push=maintainer --data minimum_access_level_for_delete=maintainer \
  | jq -c '{tag_name_pattern, minimum_access_level_for_push, minimum_access_level_for_delete}'
```

**Verifica**: `{"tag_name_pattern":"sha256-.*","minimum_access_level_for_push":"maintainer","minimum_access_level_for_delete":"maintainer"}`.

---

## Paso 6: `1.4.0`

**Por qué**: tres jobs nuevos y tres inputs con valor por defecto: *minor*. Pero ojo, porque esta *minor* **sí cambia** a quien la recibe. `app` consume `@1`, y su próxima merge request tendrá `politicas`, que falla mientras su `Dockerfile` siga por etiqueta. Es lo que quieres, y por eso la práctica 03 va justo detrás.

```bash
git tag -s 1.4.0 -m "1.4.0: política del Dockerfile, SBOM y firma en seguridad; imagen.ref en imagen"
git push origin 1.4.0
sleep 10
PIPE=$(curl -s -H "$H" "$API/projects/$PC/pipelines?ref=1.4.0&per_page=1" | jq -r '.[0].id')
esperar "$PC" "$PIPE"
jq -n '{query: "{ ciCatalogResources(search: \"componentes\") { nodes { fullPath versions(first: 1) { nodes { name } } } } }"}' \
  | curl -s "$GITLAB_URL/api/graphql" -H "$H" -H "Content-Type: application/json" -d @- \
  | jq -c '.data.ciCatalogResources.nodes[] | select(.fullPath | endswith("/ci/componentes")) | .versions.nodes[0].name'
```

**Verifica**: `success` (el pipeline del tag también firma, con la misma clave: el tag es una ref protegida) y `"1.4.0"`.

---

## ✅ Resultado

- [ ] `imagen` deja `imagen.ref` en `main` y en tags
- [ ] `seguridad` con `politicas`, `sbom` y `firmar`, sus tres imágenes por digest y sin Sigstore público
- [ ] La imagen de prueba por digest, encontrada por el propio componente
- [ ] La imagen de prueba firmada y atestada, verificada desde tu terminal con `componentes/cosign.pub`
- [ ] Las etiquetas `sha256-*` de `ci/componentes` protegidas
- [ ] `1.4.0` publicada

```bash
./scripts/verificar-semana.sh 20
```

Pasan además `imagen-deja-referencia`, `herramientas-por-digest`, `firma-sin-sigstore-publico`, `politica-del-dockerfile-probada`, `componentes-firma-en-main` y `cadena-publicada`.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `reglas-semgrep` falla con `invalid rule` y líneas de Rego | El heredoc de la política se llama `REGLAS` | Debe ser `<<'REGO'` (paso 2) |
| `politicas`: `open Dockerfile: no such file or directory` | Falta el input `dockerfile` en `ci/componentes` | Paso 3 |
| `politicas`: `rego_parse_error` | La indentación del heredoc se rompió al pegar | Las líneas de Rego empiezan con seis espacios en el YAML; el tabulador de dentro es de Rego |
| `firmar`: `La clave no ha llegado` | `COSIGN_PRIVATE_KEY` no está, o no es protegida, o `main` no está protegida | Práctica 01, paso 2 |
| `firmar`: `cat: can't open 'imagen.ref'` | `imagen` no tiene el cambio del paso 1, o es de una versión anterior | El `include` de `imagen` en `ci/componentes` va por `$CI_COMMIT_SHA`: revisa el paso 1 |
| `firmar`: `http: server gave HTTP response to HTTPS client` | Falta `inseguro: true` | Paso 3 |
| `firmar`: `UNAUTHORIZED` al subir la firma | El token del registry no tiene `push` para esa ruta | La ruta sale de `imagen.ref`: comprueba que es `gitlab:5050/<grupo>/ci/componentes/prueba` |
| `cosign verify`: `no signatures found` | Verificas una etiqueta o un digest distinto del firmado | Usa el `$REF` que sale del log de `firmar` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — Firmar a mano](01-firmar-a-mano.md) | [Práctica 03 — `app` firmada](03-app-firmada.md) |
