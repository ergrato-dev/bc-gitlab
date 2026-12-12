# Práctica 04 — La puerta de `infra/entornos`

> `app` ya firma. Falta que a alguien le importe. `infra/entornos` aprende a no desplegar nada que no traiga la atestación de `main`, del commit que se pide y con un inventario que cumpla su política. La primera vez que se cierra, se cierra sobre `app`, y con razón. La segunda, sobre un paquete que `revisor` sube a mano encima de uno bueno. Las dos veces, `staging` sigue sirviendo lo que tenía.

**Duración estimada**: 60 min
**Prerrequisitos**: Práctica 03 completada · Teoría [05](../1-teoria/05-politicas-con-conftest.md) y [06](../1-teoria/06-la-puerta-del-despliegue.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `politicas/` en `infra/entornos`: clave, política, pruebas, excepciones y dueño | `infra-tiene-la-clave-publica`, `politica-con-pruebas`, `politicas-con-dueno` |
| 2 | `verificar-firma` y `politica` delante de `desplegar` | `puerta-antes-de-desplegar` |
| 3 | La puerta se cierra sobre `app` | `la-puerta-ha-parado-algo` (la mitad) |
| 4 | `app` declara su licencia y pasa | `paquete-con-licencia` |
| 5 | Un paquete cambiado a mano, parado | `la-puerta-ha-parado-algo` |
| 6 | El incidente, cerrado | `ultimo-despliegue-verificado` |

---

## Paso 1: `politicas/`

**Por qué**: la clave pública con la que `infra/entornos` comprueba, la política que aplica, sus pruebas y sus excepciones, en un solo directorio con dueño (teoría 06, apartado 2.2). La política es la de la teoría 05 más una regla: el SBOM tiene que ser **del commit que se despliega** (teoría 04, apartado 2.3). `data.despliegue.app_sha` lo escribe el job con el `APP_SHA` del disparo.

```bash
cd /ruta/a/tus/clones/entornos && git switch main && git pull --ff-only
mkdir -p politicas
cp ~/bc-s20/claves/app/cosign.pub politicas/cosign.pub

cat > politicas/paquete.rego <<'EOF'
# Qué acepta infra/entornos antes de desplegar un paquete de app (Semana 20).
# La entrada es la atestación de Cosign (app.sbom.bundle); el SBOM va dentro, en base64.
package paquete

declaracion := json.unmarshal(base64.decode(input.dsseEnvelope.payload))

sbom := declaracion.predicate

# Syft describe el directorio del que sale el paquete como un paquete más: la raíz.
es_raiz(p) if startswith(p.SPDXID, "SPDXRef-DocumentRoot-")

raiz := [p | some p in sbom.packages; es_raiz(p)]

default commit_del_sbom := "ninguno"

commit_del_sbom := raiz[0].versionInfo

paquetes := [p | some p in sbom.packages; not es_raiz(p)]

exento(nombre) if {
	some e in data.excepciones
	e.paquete == nombre
	time.now_ns() < time.parse_ns("2006-01-02", e.caduca)
}

deny contains msg if {
	declaracion.predicateType != "https://spdx.dev/Document"
	msg := sprintf("la atestación no es un SBOM SPDX: %s", [declaracion.predicateType])
}

# Un paquete firmado de otro commit también tiene la firma buena.
deny contains msg if {
	commit_del_sbom != data.despliegue.app_sha
	msg := sprintf("el SBOM es del commit %s y se pide desplegar %s", [commit_del_sbom, data.despliegue.app_sha])
}

deny contains msg if {
	some p in paquetes
	p.licenseDeclared == "NOASSERTION"
	not exento(p.name)
	msg := sprintf("%s %s no declara licencia", [p.name, p.versionInfo])
}

deny contains msg if {
	some p in paquetes
	contains(p.licenseDeclared, "AGPL")
	not exento(p.name)
	msg := sprintf("%s %s es %s", [p.name, p.versionInfo, p.licenseDeclared])
}
EOF

cat > politicas/paquete_test.rego <<'EOF'
package paquete

atestacion(paquetes) := {"dsseEnvelope": {"payload": base64.encode(json.marshal({
	"predicateType": "https://spdx.dev/Document",
	"predicate": {"packages": array.concat(
		[{"SPDXID": "SPDXRef-DocumentRoot-Directory-app", "name": "app", "versionInfo": "abc"}],
		paquetes,
	)},
}))}}

test_con_licencia_pasa if {
	count(deny) == 0 with input as atestacion([{"SPDXID": "p1", "name": "app", "versionInfo": "1", "licenseDeclared": "MIT"}])
		with data.despliegue.app_sha as "abc"
		with data.excepciones as []
}

test_sin_licencia_falla if {
	count(deny) == 1 with input as atestacion([{"SPDXID": "p1", "name": "app", "versionInfo": "1", "licenseDeclared": "NOASSERTION"}])
		with data.despliegue.app_sha as "abc"
		with data.excepciones as []
}

test_otro_commit_falla if {
	count(deny) == 1 with input as atestacion([])
		with data.despliegue.app_sha as "otro"
		with data.excepciones as []
}

test_excepcion_caducada_no_vale if {
	count(deny) == 1 with input as atestacion([{"SPDXID": "p1", "name": "x", "versionInfo": "1", "licenseDeclared": "AGPL-3.0-only"}])
		with data.despliegue.app_sha as "abc"
		with data.excepciones as [{"paquete": "x", "caduca": "2020-01-01"}]
}
EOF

cat > politicas/excepciones.yaml <<'EOF'
# Excepciones a politicas/paquete.rego. Cada una con motivo, dueño y caducidad (Semana 20):
#   - paquete: <nombre en el SBOM>
#     motivo: "<por qué, y el issue que lo sigue>"
#     dueno: "@<usuario>"
#     caduca: "AAAA-MM-DD"
excepciones: []
EOF

YO=$(curl -s -H "$H" "$API/user" | jq -r .username)
printf '/politicas/ @%s\n/CODEOWNERS @%s\n' "$YO" "$YO" >> CODEOWNERS
cat CODEOWNERS
conftest() { docker run --rm -u "$(id -u)" -v "$PWD":/w -w /w --network none "$I_CONFTEST" "$@"; }
conftest verify --policy politicas
```

| Regla | Para |
|---|---|
| `predicateType` | Una atestación de otra cosa (una firma de procedencia, un informe) presentada como SBOM |
| `commit_del_sbom != data.despliegue.app_sha` | Un paquete firmado de otro commit, subido a la versión de este: la reutilización |
| `NOASSERTION` | Un paquete que no dice con qué licencia se puede usar |
| `AGPL` | Una licencia que obliga a publicar el código de un servicio |
| `es_raiz` | La raíz del SBOM es el directorio, no un paquete: no se le pide licencia |

**Verifica**: `CODEOWNERS` con tus dos líneas (y las que ya tuviera), y `4 tests, 4 passed`. Si una prueba falla, la política no se fusiona: arréglala aquí, que es lo barato.

---

## Paso 2: La puerta en el pipeline

**Por qué**: tres jobs y un solo archivo (teoría 06, apartado 2.1). `verificar-firma` descarga y verifica; `politica` evalúa; `desplegar` despliega el artefacto de `verificar-firma`. `registrar.sh` deja de descargar: si `app.tgz` no está, alguien quitó la verificación de delante. Los dos jobs nuevos llevan `tags: [deploy]`: en `infra/entornos` solo corre el runner protegido de la Semana 15, que no coge jobs sin etiqueta.

```bash
cat > /tmp/puerta.yml <<'EOF'
stages: [verificar, desplegar]

# Lo que se despliega se descarga una vez, aquí, y se verifica antes de que desplegar lo toque.
verificar-firma:
  stage: verificar
  tags: [deploy]
  image:
    name: ghcr.io/sigstore/cosign/cosign:v3.1.4-dev@sha256:8af1a2cf9fba903fdfc6bdafdc25f7b13ef34ad722095543ea787fb96f7240c1
    entrypoint: [""]
  script:
    - ': "${APP_SHA:?Este pipeline solo se lanza desde app}"'
    - BASE="$CI_API_V4_URL/projects/$APP_PROJECT_ID/packages/generic/app/$APP_SHA"
    - 'wget -q --header "JOB-TOKEN: $CI_JOB_TOKEN" -O app.tgz "$BASE/app.tgz"'
    - 'wget -q --header "JOB-TOKEN: $CI_JOB_TOKEN" -O app.sbom.bundle "$BASE/app.sbom.bundle"'
    # Sin registro de transparencia: la firma se comprueba solo contra la clave pública (teoría 03).
    - cosign verify-blob-attestation --key politicas/cosign.pub --insecure-ignore-tlog=true
      --type spdxjson --bundle app.sbom.bundle app.tgz
  artifacts:
    paths: [app.tgz, app.sbom.bundle]
    expire_in: 1 day

politica:
  stage: verificar
  tags: [deploy]
  image:
    name: openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
    entrypoint: [""]
  needs: [verificar-firma]
  script:
    - echo "despliegue:" > despliegue.yaml
    - 'echo "  app_sha: \"$APP_SHA\"" >> despliegue.yaml'
    - conftest verify --policy politicas
    - conftest test --parser json --policy politicas --namespace paquete
      --data politicas/excepciones.yaml --data despliegue.yaml app.sbom.bundle

EOF
awk 'NR == FNR { b = b $0 "\n"; next } /^desplegar:$/ && !hecho { printf "%s", b; hecho = 1 } { print }' \
  /tmp/puerta.yml .gitlab-ci.yml > /tmp/ci.yml && mv /tmp/ci.yml .gitlab-ci.yml && rm /tmp/puerta.yml
sed -i '/^desplegar:$/a\  stage: desplegar\n  needs:\n    - job: verificar-firma\n      artifacts: true\n    - job: politica\n      artifacts: false' .gitlab-ci.yml

sed -i '/^curl --fail -sS -o app.tgz/,+1c\# app.tgz llega como artefacto de verificar-firma: es el archivo cuya firma se comprobó (Semana 20).\n[ -f app.tgz ] || { echo "Falta app.tgz: desplegar solo corre detrás de verificar-firma"; exit 1; }' scripts/registrar.sh
grep -n 'app.tgz' scripts/registrar.sh

jq -n --rawfile c .gitlab-ci.yml '{content: $c}' \
  | curl -s --request POST "$API/projects/$PI/ci/lint" -H "$H" -H "Content-Type: application/json" -d @- \
  | jq -c '{valid, errors}'
git add politicas CODEOWNERS .gitlab-ci.yml scripts/registrar.sh
git commit -S -m "ci: verificar firma y política antes de desplegar"
git push origin main
```

| Línea | Por qué |
|---|---|
| `stages: [verificar, desplegar]` | Antes había un solo job, en el stage por defecto. Ahora el orden se ve en el pipeline |
| Las líneas de `wget` entre comillas simples | Llevan `: ` (`JOB-TOKEN: …`): sin comillas YAML las lee como un mapa |
| `wget` y no `curl` | La imagen de Cosign trae busybox, y busybox trae `wget` |
| `despliegue.yaml` en el job | `APP_SHA` llega como variable; Conftest solo lee datos de archivos |
| `conftest verify` antes de `test` | Si alguien rompe la política en `main`, el despliegue falla por la prueba, no por dejar pasar algo |
| `needs` de `desplegar` con `artifacts: false` en `politica` | `politica` no produce nada que desplegar; solo tiene que haber pasado |

**Verifica**: en `registrar.sh`, el `[ -f app.tgz ]` en lugar del `curl`; `{"valid":true,"errors":[]}`; y el push aceptado. Un push a `main` de `infra/entornos` no crea pipeline (Semana 11): la puerta se estrena en el paso 3.

---

## Paso 3: La puerta, cerrada

**Por qué**: no hace falta un commit nuevo en `app` para probar la puerta. Reintentar el job puente `infra` del último pipeline de `main` crea un pipeline nuevo en `infra/entornos`, **con su configuración de ahora** (teoría 06, apartado 5).

```bash
PIPE=$(curl -s -H "$H" "$API/projects/$P/pipelines?ref=main&per_page=1" | jq -r '.[0].id')
infra_otra_vez() {   # reintenta el puente infra del pipeline $PIPE de app y espera al de infra/entornos
  local B N D
  B=$(curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/bridges" | jq -r '[.[] | select(.name == "infra")] | max_by(.id) | .id')
  N=$(curl -s --request POST "$API/projects/$P/jobs/$B/retry" -H "$H" | jq -r .id)
  sleep 15
  D=$(curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/bridges" | jq -r ".[] | select(.id == $N) | .downstream_pipeline.id")
  esperar "$PI" "$D"
  curl -s -H "$H" "$API/projects/$PI/pipelines/$D/jobs" | jq -r 'sort_by(.id) | .[] | "\(.name)\t\(.status)"'
  DI=$D
}
infra_otra_vez
J=$(curl -s -H "$H" "$API/projects/$PI/pipelines/$DI/jobs" | jq -r '.[] | select(.name == "politica") | .id')
curl -s -H "$H" "$API/projects/$PI/jobs/$J/trace" | grep -a 'FAIL\|tests,'
curl -s "http://localhost:8095/staging/salud" | jq -c '{sha}'
```

**Verifica**: `failed`, con `verificar-firma` en `success`, `politica` en `failed` y `desplegar` en `skipped`. En el log:

```
4 tests, 4 passed, 0 warnings, 0 failures, 0 exceptions, 0 skipped
FAIL - app.sbom.bundle - paquete - app 0.2.0 no declara licencia
```

La firma es buena: el paquete es de `main` y nadie lo ha tocado. Pero no cumple la política. `staging` sigue en el SHA de la práctica 03: el último despliegue que pasó por el SSH, antes de que existiera la puerta.

---

## Paso 4: `app` declara su licencia

**Por qué**: el arreglo es de `app`, no de la puerta (teoría 06, apartado 2.4). `UNLICENSED` es lo que dice npm de un código privado. Tiene que llegar al lockfile, que es lo que lee Syft (teoría 02, apartado 2.3).

```bash
IID=$(curl -s --request POST "$API/projects/$P/issues" -H "$H" \
  --data-urlencode "title=app no declara licencia" \
  --data-urlencode "description=La política de infra/entornos no despliega paquetes con NOASSERTION. Ver Semana 20." | jq -r .iid)
cd /ruta/a/tus/clones/app && git switch main && git pull --ff-only
git switch -c "$IID-licencia"
npm pkg set license=UNLICENSED
npm install --package-lock-only --no-audit --no-fund
git diff --stat
jq -c '.packages[""].license' package-lock.json
git commit -S -am "chore: app declara su licencia (UNLICENSED)"
git push -u origin HEAD -o merge_request.create -o merge_request.target=main \
  -o merge_request.title="chore: app declara su licencia" -o merge_request.description="Closes #$IID"
MR=$(curl -s -H "$H" "$API/projects/$P/merge_requests?source_branch=$(git branch --show-current)&state=opened" | jq -r '.[0].iid')
sleep 10
esperar "$P" "$(curl -s -H "$H" "$API/projects/$P/merge_requests/$MR" | jq -r .head_pipeline.id)"
fusionar "$P" "$MR"
git switch main && git pull --ff-only
sleep 10   # el pipeline de la fusión tarda unos segundos en existir
PIPE=$(curl -s -H "$H" "$API/projects/$P/pipelines?ref=main&sha=$(git rev-parse HEAD)&per_page=1" | jq -r '.[0].id')
esperar "$P" "$PIPE"
DI=$(curl -s -H "$H" "$API/projects/$P/pipelines/$PIPE/bridges" | jq -r '.[0].downstream_pipeline.id')
esperar "$PI" "$DI"
curl -s "http://localhost:8095/staging/salud" | jq -c '{sha}'; git rev-parse HEAD
```

**Verifica**: `package.json` y `package-lock.json` en el `diff`, y `"UNLICENSED"`. Los dos `esperar` en `success`, y `staging` sirviendo el SHA de `HEAD`. El primer despliegue de `app` que ha pasado por la puerta.

---

## Paso 5: El paquete cambiado

**Por qué**: es el ataque de la teoría 01. `revisor` puede escribir en el registro de paquetes de `app`, y las versiones por SHA admiten duplicados (Semana 13). Sube un `app.tgz` con una línea más en `src/http.ts` a la versión que acaba de desplegarse. Si alguien relanza el despliegue (un reintento, un `infra-production`), la descarga devuelve el último archivo subido: el suyo.

```bash
SHA=$(git rev-parse HEAD)
mkdir -p ~/bc-s20/ataque && cd ~/bc-s20/ataque
curl -s -H "$H" "$API/projects/$P/packages/generic/app/$SHA/app.tgz" | tar -xz
echo 'console.log("una línea que nadie revisó")' >> package/src/http.ts
tar -czf app.tgz package
curl -s --request PUT -H "$HR" --upload-file app.tgz "$API/projects/$P/packages/generic/app/$SHA/app.tgz" | jq -c .
cd - > /dev/null
infra_otra_vez
J=$(curl -s -H "$H" "$API/projects/$PI/pipelines/$DI/jobs" | jq -r '.[] | select(.name == "verificar-firma") | .id')
curl -s -H "$H" "$API/projects/$PI/jobs/$J/trace" | grep -a 'Error:' | head -1
curl -s "http://localhost:8095/staging/salud" | jq -c '{sha}'
```

**Verifica**: `{"message":"201 Created"}`: el registro lo acepta sin pestañear. El pipeline de `infra/entornos` en `failed`, `verificar-firma` en `failed`, `politica` y `desplegar` en `skipped`, y:

```
Error: failed to verify signature: provided artifact digests do not match digests in statement
```

`staging` sigue en el mismo SHA, con el código bueno. La puerta no sabe quién subió el archivo ni le importa: el digest no es el que firmó `main`.

---

## Paso 6: Cerrar el incidente

**Por qué**: la puerta para el despliegue, pero el archivo falso sigue en el registro. Encontrarlo y quitarlo es tuyo (teoría 06, apartado 2.4). La lista de archivos de la versión dice cuándo llegó cada uno y con qué digest.

```bash
PK=$(curl -s -H "$H" "$API/projects/$P/packages?package_type=generic&package_name=app&package_version=$SHA" | jq -r '.[0].id')
curl -s -H "$H" "$API/projects/$P/packages/$PK/package_files" | jq -r '.[] | "\(.id)\t\(.file_name)\t\(.file_sha256[0:12])\t\(.created_at)"'
FALSO=$(curl -s -H "$H" "$API/projects/$P/packages/$PK/package_files" | jq -r '[.[] | select(.file_name == "app.tgz")] | max_by(.created_at) | .id')
curl -s --request DELETE "$API/projects/$P/packages/$PK/package_files/$FALSO" -H "$H" -w '%{http_code}\n'
infra_otra_vez
rm -rf ~/bc-s20/ataque
```

**Verifica**: tres archivos en la versión, dos de ellos `app.tgz` con distinto digest y el segundo con la hora del paso 5. El `DELETE` da `204`, y el reintento sale con los tres jobs en `success`. En un incidente de verdad, lo siguiente sería el token: la lista de archivos no dice quién subió cada uno, así que se revoca el token sospechoso y se crea otro. El proyecto de esta semana lo hace con el de `revisor`.

---

## ✅ Resultado

- [ ] `politicas/` en `infra/entornos` con `cosign.pub`, la política, sus cuatro pruebas, `excepciones.yaml` y dueño en `CODEOWNERS`
- [ ] `verificar-firma` y `politica` delante de `desplegar`, que usa el artefacto verificado
- [ ] La puerta parando el paquete de `app` por la licencia, y dejándolo pasar con `UNLICENSED`
- [ ] La puerta parando un `app.tgz` subido a mano, con `staging` intacto
- [ ] El archivo falso borrado y el despliegue verificado en verde

```bash
./scripts/verificar-semana.sh 20
```

Pasan todas menos `politica-de-firma` y `rotacion-ensayada`, que son del proyecto.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `verificar-firma` y `politica` se quedan en `pending` | Les falta `tags: [deploy]` | El runner protegido de la Semana 15 no coge jobs sin su etiqueta |
| `wget: server returned error: HTTP/1.1 404 Not Found` | El bundle no está en esa versión: el paquete no pasó por `firmar` | Relanza el pipeline de `main` de `app` |
| `wget: … 403 Forbidden` | `infra/entornos` no está en la *allowlist* del job token de `app` | Semana 13, práctica 04 |
| `rego_recursion_error` en `conftest verify` | Una prueba usa `with data as {…}` | Sustituye solo lo que cambia: `with data.despliegue.app_sha as "abc"` |
| `politica`: `el SBOM es del commit ninguno` | La atestación no trae paquete raíz | El `sbom` de `seguridad` usa `dir:.` con `--source-version`; `firmar` atesta `paquete.spdx.json`, no `imagen.spdx.json` |
| `desplegar`: `Falta app.tgz` | `needs` sin `artifacts: true` en `verificar-firma` | Paso 2 |
| `npm install` responde `ERR_PNPM…` | Usas pnpm | Esta práctica usa `npm`, como la Semana 09 |
| El paquete del paso 5 pasa la verificación | Has subido el mismo archivo, sin cambiar nada | Comprueba el `echo >>` y que `tar` empaquete `package/` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — `app` firmada](03-app-firmada.md) | [Proyecto de la semana](../3-proyecto/README.md) |
