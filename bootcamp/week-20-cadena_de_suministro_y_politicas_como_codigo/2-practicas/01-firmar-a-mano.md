# Práctica 01 — Firmar a mano

> Antes de que un job firme por ti, firmas tú: un SBOM de lo que hay hoy en `main`, una firma que se rompe al cambiar un byte, una atestación que sabe de qué commit es, y una política que ya dice que la imagen de `app` no pasaría. Todo en tu terminal, con las mismas imágenes y los mismos digests que usará el componente. Y las dos claves de verdad, la de `app` y la de `ci/componentes`, subidas a sus variables con los atributos que `gitlab://` no pone.

**Duración estimada**: 50 min
**Prerrequisitos**: Semana 19 completada (`~/.bc-gitlab-s19`) · Docker en tu máquina · Teoría [01](../1-teoria/01-la-cadena-de-suministro.md) a [03](../1-teoria/03-firmar-con-cosign.md) leídas

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 0 | Variables, el token de `revisor` y las tres imágenes | — |
| 1 | El SBOM de la imagen y del paquete de `main`, en tu máquina | — |
| 2 | Un par de claves para `app` y otro para `ci/componentes`, en sus variables | `clave-de-app-protegida`, `clave-de-componentes-protegida` |
| 3 | Una firma y una atestación hechas a mano, y rotas a propósito | — |
| 4 | La política del `Dockerfile`, contra el de `app` | — |

Lo único que esta práctica cambia en tu instancia son las variables del paso 2. Lo demás se queda en `~/bc-s20`.

---

## Paso 0: Preparar el terreno

**Por qué**: las variables de siempre, más `PI` para `infra/entornos`, que esta semana también cambia. Un token nuevo de `revisor` para aprobar las merge requests, como en la Semana 19. Y las tres imágenes con su digest: Syft y Cosign en sus variantes con shell (`-debug`, `-dev`), que son las que puede usar un job.

```bash
source ~/.bc-gitlab
source ~/.bc-gitlab-s19
export H="PRIVATE-TOKEN: $GITLAB_TOKEN"
export API="$GITLAB_URL/api/v4"
export PI=$(printf '%s' "$G/infra/entornos" | jq -sRr @uri)
for ID in $(curl -s -H "$H" "$API/personal_access_tokens?user_id=$UID_REV&state=active&search=flujo-s20" | jq -r '.[].id'); do
  curl -s --request DELETE "$API/personal_access_tokens/$ID" -H "$H" -o /dev/null
done
T_REV=$(curl -s --request POST "$API/users/$UID_REV/personal_access_tokens" -H "$H" \
  --data-urlencode "name=flujo-s20" --data-urlencode "scopes[]=api" \
  --data-urlencode "expires_at=$(date -d '+7 days' +%F)" | jq -r '.token')
[ -n "$T_REV" ] && [ "$T_REV" != null ] || { echo "No se creó el token: revisa el scope admin_mode y NO sigas"; return 1 2>/dev/null || exit 1; }
export HR="PRIVATE-TOKEN: $T_REV"

cat > ~/.bc-gitlab-s20 <<EOF
export G=$G P=$P PC=$PC PI=$PI REV=$REV UID_REV=$UID_REV
export I_SYFT=anchore/syft:v1.57.1-debug@sha256:7ad39148c501522cec0b54eb160e3e3c26976aee0fc3eec20588d5f27d86f2b1
export I_COSIGN=ghcr.io/sigstore/cosign/cosign:v3.1.4-dev@sha256:8af1a2cf9fba903fdfc6bdafdc25f7b13ef34ad722095543ea787fb96f7240c1
export I_CONFTEST=openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
EOF
chmod 600 ~/.bc-gitlab-s20
source ~/.bc-gitlab-s20
mkdir -p ~/bc-s20 && chmod 700 ~/bc-s20
for i in "$I_SYFT" "$I_COSIGN" "$I_CONFTEST"; do docker pull -q "$i"; done
```

Tres funciones cortas para no repetir el `docker run` en cada paso. Montan `~/bc-s20` como directorio de trabajo, corren con tu usuario y, salvo Cosign cuando habla con el registry, sin red:

```bash
syft()     { docker run --rm -u "$(id -u)" -e SYFT_CHECK_FOR_APP_UPDATE=false -v ~/bc-s20:/w -w /w --network none "$I_SYFT" "$@"; }
cosign()   { docker run --rm -u "$(id -u)" -e HOME=/w -e COSIGN_PASSWORD -e DOCKER_CONFIG=/w/docker \
               -v ~/bc-s20:/w -w /w --network host "$I_COSIGN" "$@"; }
conftest() { docker run --rm -u "$(id -u)" -v ~/bc-s20:/w -w /w --network none "$I_CONFTEST" "$@"; }
```

Copia `esperar` y `fusionar` del [paso 0 de la práctica 01 de la Semana 13](../../week-13-registry_de_contenedores_y_paquetes/2-practicas/01-el-registry-y-el-dockerfile.md#paso-0-preparar-el-terreno). `T_REV`, `HR` y las funciones no se guardan en ningún archivo: si cierras la terminal, repite este bloque.

**Verifica**:

```bash
curl -s -H "$HR" "$API/user" | jq -r .username       # revisor-<tu-dominio>
type syft cosign conftest esperar fusionar | grep -c function   # 5
syft version | grep -m1 '^Version'                   # 1.57.1
```

---

## Paso 1: El inventario de lo que hay

**Por qué**: el primer SBOM se genera de lo que ya está en `main`, para leerlo antes de firmarlo. La imagen se baja del registry y se guarda como tarball, igual que el `imagen.tar` del pipeline. El paquete se describe desde el código del commit, que es lo que hará el job `sbom` (teoría 02, apartado 2.3).

```bash
SHA=$(curl -s -H "$H" "$API/projects/$P/repository/branches/main" | jq -r .commit.id)
docker login localhost:5050 -u "$(curl -s -H "$H" "$API/user" | jq -r .username)" --password-stdin <<< "$GITLAB_TOKEN"
docker pull -q "localhost:5050/$PROYECTO:${SHA:0:8}"
docker save -o ~/bc-s20/imagen.tar "localhost:5050/$PROYECTO:${SHA:0:8}"
docker logout localhost:5050

syft docker-archive:imagen.tar --source-name "$PROYECTO" --source-version "$SHA" -o spdx-json=imagen.spdx.json -q
jq '.packages | length' ~/bc-s20/imagen.spdx.json
jq -r '.packages[].licenseDeclared' ~/bc-s20/imagen.spdx.json | sort | uniq -c | sort -rn | head -5

mkdir -p ~/bc-s20/fuente && git -C /ruta/a/tus/clones/app archive "$SHA" | tar -x -C ~/bc-s20/fuente
syft dir:fuente --source-name "$PROYECTO" --source-version "$SHA" -o spdx-json=paquete.spdx.json -q
jq -r '.packages[] | "\(.SPDXID)  \(.name)  \(.versionInfo)  \(.licenseDeclared)"' ~/bc-s20/paquete.spdx.json
```

**Verifica**: unos 22 paquetes en la imagen. La licencia más repetida es `GPL-2.0-only` (busybox y los paquetes base de Alpine), y hay varios `NOASSERTION`. En el paquete, **dos** líneas:

```
SPDXRef-Package-npm-app-…               app                    0.2.0      NOASSERTION
SPDXRef-DocumentRoot-Directory-…        plataforma-…/app       <SHA>      NOASSERTION
```

La primera es `app`, leída del `package-lock.json`, sin licencia declarada. La segunda es la **raíz**: el directorio descrito, con tu SHA como versión. Las dos son la base de la política de la práctica 04. Si `docker pull` responde `manifest unknown`, el último pipeline de `main` no construyó imagen (sus reglas de `changes`): usa el SHA corto de la última etiqueta de `GET …/registry/repositories?tags=true`.

---

## Paso 2: Las dos claves

**Por qué**: cada proyecto que firma tiene su par (teoría 03, antipatrones). Se generan aquí, con `umask 077` para que ningún otro usuario de tu máquina pueda leerlas. Se suben con la API, con los atributos que `cosign generate-key-pair gitlab://` no pone. La contraseña va sin salto de línea al final: una variable enmascarada no lo admite (`value is invalid`).

```bash
for PR in app componentes; do
  ( umask 077
    mkdir -p ~/bc-s20/claves/$PR
    openssl rand -hex 24 | tr -d '\n' > ~/bc-s20/claves/$PR/contrasena
    export COSIGN_PASSWORD="$(cat ~/bc-s20/claves/$PR/contrasena)"   # -e sin valor: no aparece en ps
    docker run --rm -u "$(id -u)" -e HOME=/w -e COSIGN_PASSWORD \
      -v ~/bc-s20/claves/$PR:/w -w /w --network none "$I_COSIGN" generate-key-pair > /dev/null )
done
ls -l ~/bc-s20/claves/*/

subir_clave() {   # $1 = proyecto (codificado), $2 = carpeta de la clave
  curl -s --request POST "$API/projects/$1/variables" -H "$H" \
    --form key=COSIGN_PRIVATE_KEY --form variable_type=file --form protected=true \
    --form "value=<$2/cosign.key" | jq -c '{key, variable_type, protected}'
  curl -s --request POST "$API/projects/$1/variables" -H "$H" \
    --form key=COSIGN_PASSWORD --form protected=true --form masked_and_hidden=true --form raw=true \
    --form "value=<$2/contrasena" | jq -c '{key, protected, masked, hidden}'
}
subir_clave "$P"  ~/bc-s20/claves/app
subir_clave "$PC" ~/bc-s20/claves/componentes
```

| Atributo | Por qué |
|---|---|
| `variable_type=file` en la clave | Es multilínea. El job recibe la ruta de un archivo, que es lo que espera `--key` |
| `--form "value=<archivo"` | Sube el archivo tal cual, con su salto de línea final. Sin él, la clave llega cortada |
| `protected=true` en las dos | Solo llegan a ramas y tags protegidos: una rama de feature no puede firmar |
| `masked_and_hidden=true` en la contraseña | No sale en ningún log, y ni siquiera tú puedes leerla después en `Settings → CI/CD` |
| `raw=true` | Que GitLab no intente expandir un `$` que tuviera dentro |

**Verifica**: en `ls -l`, `cosign.key` y `contrasena` con `-rw-------`, y `cosign.pub` también, por el `umask`. La API devuelve cuatro líneas:

```
{"key":"COSIGN_PRIVATE_KEY","variable_type":"file","protected":true}
{"key":"COSIGN_PASSWORD","protected":true,"masked":true,"hidden":true}
```

dos veces. Las dos públicas no son secretas: la de `app` acabará en `infra/entornos` (práctica 04). Las privadas no salen de `~/bc-s20/claves`, ni a una copia de seguridad ni a otro repositorio. Si se pierden, se genera otro par y se rota (teoría 06).

---

## Paso 3: Firmar, romper, atestar

**Por qué**: con un par de **usar y tirar**, para no gastar la clave de verdad en tu portátil: firmar a mano con la clave de `app` sería exactamente lo que la variable protegida quiere impedir. Aquí ves lo que comprobará la puerta, y cómo falla.

```bash
export COSIGN_PASSWORD=prueba-de-usar-y-tirar
cosign generate-key-pair --output-key-prefix prueba > /dev/null
curl -s -H "$H" -o ~/bc-s20/app.tgz "$API/projects/$P/packages/generic/app/$SHA/app.tgz"
SIN_RED="--use-signing-config=false --tlog-upload=false -y"

cosign sign-blob --key prueba.key $SIN_RED --bundle app.tgz.bundle app.tgz 2>/dev/null
cosign verify-blob --key prueba.pub --insecure-ignore-tlog=true --bundle app.tgz.bundle app.tgz 2>&1 | tail -1

cp ~/bc-s20/app.tgz ~/bc-s20/app.tgz.bueno && echo x >> ~/bc-s20/app.tgz
cosign verify-blob --key prueba.pub --insecure-ignore-tlog=true --bundle app.tgz.bundle app.tgz 2>&1 | tail -1
mv ~/bc-s20/app.tgz.bueno ~/bc-s20/app.tgz

cosign attest-blob --key prueba.key $SIN_RED --type spdxjson --predicate paquete.spdx.json \
  --bundle app.sbom.bundle app.tgz 2>/dev/null
cosign verify-blob-attestation --key prueba.pub --insecure-ignore-tlog=true --type spdxjson \
  --bundle app.sbom.bundle app.tgz 2>&1 | tail -1
jq -r .dsseEnvelope.payload ~/bc-s20/app.sbom.bundle | base64 -d | jq -c '{predicateType, subject}'

cosign verify-blob-attestation --key claves/app/cosign.pub --insecure-ignore-tlog=true --type spdxjson \
  --bundle app.sbom.bundle app.tgz 2>&1 | tail -1
unset COSIGN_PASSWORD
```

**Verifica**, en orden:

1. `Verified OK`: la firma vale.
2. `invalid signature when validating ASN.1 encoded signature`: un byte más y deja de valer.
3. `Verified OK`: la atestación vale para `app.tgz` sin tocar.
4. `{"predicateType":"https://spdx.dev/Document","subject":[{"name":"app.tgz","digest":{"sha256":"…"}}]}`: de qué habla.
5. `accepted signatures do not match threshold, Found: 0, Expected 1`: con la clave de `app` no vale, porque no la firmó `app`.

Si en lugar de `Verified OK` sale `error getting signing config from TUF` o `tuf-repo-cdn.sigstore.dev`, falta un flag de `$SIN_RED` o `--insecure-ignore-tlog=true` (teoría 03, apartado 2.4).

---

## Paso 4: La política, antes que el job

**Por qué**: la regla del `Dockerfile` que el componente aplicará en la práctica 02, contra el `Dockerfile` de `app` de hoy. Así sabes qué va a fallar antes de que falle en una merge request.

```bash
mkdir -p ~/bc-s20/politicas
cat > ~/bc-s20/politicas/dockerfile.rego <<'EOF'
package dockerfile

deny contains msg if {
	some i in input
	i.Cmd == "from"
	imagen := i.Value[0]
	not contains(imagen, "@sha256:")
	msg := sprintf("FROM %s no va fijada por digest", [imagen])
}
EOF
cat > ~/bc-s20/politicas/dockerfile_test.rego <<'EOF'
package dockerfile

test_etiqueta_falla if {
	count(deny) == 1 with input as [{"Cmd": "from", "Value": ["node:22"]}]
}
EOF
cp /ruta/a/tus/clones/app/Dockerfile ~/bc-s20/Dockerfile
conftest verify --policy politicas
conftest parse Dockerfile | jq -c '.[0][] | select(.Cmd == "from")'
conftest test --parser dockerfile --policy politicas --namespace dockerfile Dockerfile; echo "salida: $?"
```

**Verifica**: `1 test, 1 passed` en `verify`. `parse` enseña la instrucción como la ve la regla: `{"Cmd":"from",…,"Value":["node:22.23.4-alpine3.24"]}`. Y `test` da:

```
FAIL - Dockerfile - dockerfile - FROM node:22.23.4-alpine3.24 no va fijada por digest
salida: 1
```

Es la deuda que dejó la Semana 19. La práctica 03 la paga.

---

## ✅ Resultado

- [ ] `~/.bc-gitlab-s20` con `PI` y las tres imágenes por digest
- [ ] El SBOM de la imagen y el del paquete de `main`, leídos: sabes por qué el del paquete tiene dos entradas
- [ ] `COSIGN_PRIVATE_KEY` (archivo, protegida) y `COSIGN_PASSWORD` (protegida, enmascarada, oculta) en `app` y en `ci/componentes`
- [ ] Una firma y una atestación verificadas, y rotas al cambiar un byte o la clave
- [ ] La política del `Dockerfile` probada, y fallando contra el de `app`

```bash
./scripts/verificar-semana.sh 20
```

Pasan `clave-de-app-protegida` y `clave-de-componentes-protegida`.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `{"message":{"value":["is invalid"]}}` al subir `COSIGN_PASSWORD` | La contraseña lleva salto de línea, o menos de 8 caracteres | `tr -d '\n'` al generarla, como en el paso 2 |
| `{"message":{"key":["(COSIGN_PRIVATE_KEY) has already been taken"]}}` | Repetiste el paso 2 | `PUT …/variables/COSIGN_PRIVATE_KEY` con los mismos `--form`, o `DELETE` y vuelve a subir |
| `docker pull`: `unauthorized` | El `docker login` no se hizo, o con otro usuario | Repite las líneas del paso 1 |
| `syft`: `unable to get filesystem cache … permission denied` | Aviso: corre con tu usuario y sin `HOME` | Inofensivo; el SBOM se escribe igual |
| `cosign`: `open cosign.pub: permission denied` | La carpeta no es tuya (la creó Docker como root) | `sudo chown -R "$(id -u)" ~/bc-s20` |
| `conftest` no encuentra parser para el archivo | El archivo no se llama `Dockerfile` (`Dockerfile.prod`, `imagen/Dockerfile.test`) | `--parser dockerfile`: Conftest elige el parser por el nombre o la extensión |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [README de la semana](../README.md) | [Práctica 02 — `seguridad` firma](02-el-componente-cadena.md) |
