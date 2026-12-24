# Práctica 02 — El respaldo automático

> Un script en `cron` respalda la instancia y sus secretos. Un job en GitLab comprueba que lo ha hecho. Después provocas el fallo para ver que alguien se entera.

**Duración estimada**: 60 min
**Prerrequisitos**: Práctica 01 completada · Teoría [04](../1-teoria/04-el-respaldo-automatico.md) · `gpg` y `cron` en tu máquina

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `respaldar.sh` en `infra/plataforma` | `respaldo-versionado`, `respaldo-exige-registry` |
| 2 | La clave del sobre | — |
| 3 | El *deploy token* mínimo | `token-de-respaldo-minimo` |
| 4 | El primer respaldo completo, y `cron` | `manifiestos-publicados`, `respaldo-reciente` |
| 5 | La vigilancia en el pipeline | `vigilancia-en-el-pipeline`, `main-de-plataforma-verde` |
| 6 | El simulacro | `alerta-del-respaldo-resuelta`, `ultima-vigilancia-verde` |

```bash
source ~/.bc-gitlab
export G=<grupo> PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri)
cd /ruta/a/tus/clones/plataforma && git switch respaldo
```

---

## Paso 1: El script

**Por qué**: va versionado con el resto de la plataforma, sin ningún secreto dentro. Las rutas y las claves las lee de un archivo que se queda en tu máquina.

Crea `respaldo/respaldar.sh`:

```bash
#!/usr/bin/env bash
# Respaldo completo de la instancia. Corre en la máquina, no en un pipeline:
# si GitLab está caído, un pipeline de GitLab no puede respaldarlo.
set -euo pipefail
umask 077

CONF="${RESPALDO_CONF:-$HOME/.config/bc-respaldo/respaldo.env}"
# shellcheck source=/dev/null
source "$CONF"
: "${RESPALDO_DIR:?}" "${RESPALDO_CLAVE:?}" "${REPO_LAB:?}"
GITLAB="${GITLAB_CONTENEDOR:-gitlab}"
RUNNER="${RUNNER_CONTENEDOR:-gitlab-runner}"
DESTINO="${DESTINO_CONTENEDOR:-destino}"
CONSERVAR="${RESPALDO_CONSERVAR:-7}"

exec 9> "$RESPALDO_DIR/.cerrojo"
flock -n 9 || { echo "Ya hay un respaldo en marcha" >&2; exit 1; }

inicio=$(date +%s)
tmp=$(mktemp -d "$RESPALDO_DIR/.en-curso.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

# 1. Los datos
docker exec "$GITLAB" gitlab-backup create STRATEGY=copy CRON=1
archivo=$(docker exec "$GITLAB" sh -c 'ls -t /var/opt/gitlab/backups/*_gitlab_backup.tar | head -n 1')
id=$(basename "$archivo" _gitlab_backup.tar)
docker cp -q "$GITLAB:$archivo" "$tmp/datos.tar"
tar -tf "$tmp/datos.tar" > "$tmp/indice"
for pieza in db/database.sql.gz db/registry_database.sql.gz repositories/ registry.tar.gz; do
  grep -q "^$pieza" "$tmp/indice" || { echo "Falta $pieza en el respaldo" >&2; exit 1; }
done
rm "$tmp/indice"

# 2. El sobre: lo que gitlab-backup no guarda, cifrado
mkdir "$tmp/sobre"
docker cp -q "$GITLAB:/etc/gitlab" - > "$tmp/sobre/etc-gitlab.tar"
docker cp -q "$RUNNER:/etc/gitlab-runner" - > "$tmp/sobre/etc-gitlab-runner.tar"
docker cp -q "$DESTINO:/etc/ssh/claves" - > "$tmp/sobre/destino-claves.tar"
docker cp -q "$DESTINO:/home/deploy/.ssh" - > "$tmp/sobre/destino-ssh.tar"
cp "$REPO_LAB/.env" "$tmp/sobre/env"
cp -r "$REPO_LAB/monitoring/credenciales" "$tmp/sobre/credenciales"
tar -C "$tmp/sobre" -cf - . | gpg --batch --yes --quiet --pinentry-mode loopback \
  --symmetric --cipher-algo AES256 --passphrase-file "$RESPALDO_CLAVE" -o "$tmp/sobre.tar.gpg"
rm -rf "$tmp/sobre"

# 3. Sumas y manifiesto
( cd "$tmp" && sha256sum datos.tar sobre.tar.gpg > SHA256SUMS )
fin=$(date +%s)
jq -n --arg id "$id" --arg creado "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg version "$(docker exec "$GITLAB" cat /opt/gitlab/embedded/service/gitlab-rails/VERSION)" \
  --argjson segundos "$((fin - inicio))" \
  --argjson bytes "$(stat -c %s "$tmp/datos.tar")" \
  --arg datos "$(sed -n 1p "$tmp/SHA256SUMS" | cut -d' ' -f1)" \
  --arg sobre "$(sed -n 2p "$tmp/SHA256SUMS" | cut -d' ' -f1)" \
  '{id:$id, creado:$creado, version:$version, segundos:$segundos, bytes:$bytes, sha256:{datos:$datos, sobre:$sobre}}' \
  > "$tmp/manifiesto.json"
mv "$tmp" "$RESPALDO_DIR/$id"
trap - EXIT

# 4. Rotación: los más nuevos se quedan
find "$RESPALDO_DIR" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' | sort -r | tail -n "+$((CONSERVAR + 1))" | xargs -r -d '\n' rm -rf --

# 5. El manifiesto, a GitLab: es lo que vigila el pipeline
curl -sS --fail-with-body --retry 3 -o /dev/null -H @"$RESPALDO_CABECERA" \
  --upload-file "$RESPALDO_DIR/$id/manifiesto.json" \
  "$GITLAB_API/projects/$RESPALDO_PROYECTO/packages/generic/respaldo/$(date -u +%Y.%-m.%-d%H%M)/manifiesto.json"
echo "Respaldo $id en $RESPALDO_DIR, $((fin - inicio)) s"
```

Cuatro decisiones que conviene leer dos veces:

- **`umask 077`** al principio: todo lo que crea nace legible solo por ti.
- **Trabaja en `.en-curso.*` y renombra al final.** Un respaldo a medias nunca tiene nombre de respaldo.
- **Comprueba las cuatro piezas**, incluida `registry_database.sql.gz`. Es la lección del paso 3 de la práctica 01 hecha código.
- **Publica al final.** Si GitLab no responde, el script falla, pero la copia ya está en disco.

**Verifica**:

```bash
chmod +x respaldo/respaldar.sh && bash -n respaldo/respaldar.sh && echo "sintaxis correcta"
```

---

## Paso 2: La clave del sobre

**Por qué**: el sobre lleva `gitlab-secrets.json`. Sin cifrar, quien copie el directorio tiene las llaves de todo.

```bash
mkdir -p ~/.config/bc-respaldo && chmod 700 ~/.config/bc-respaldo
( umask 077; openssl rand -base64 32 > ~/.config/bc-respaldo/clave )
```

Guárdala **ahora** en tu gestor de contraseñas. En la práctica 04 la vas a necesitar con la instancia perdida.

**Verifica**: `stat -c '%a' ~/.config/bc-respaldo/clave` responde `600`, y la clave está en el gestor.

---

## Paso 3: Un token que solo publica paquetes

**Por qué**: un `cron` con tu token personal podría borrar proyectos. Este solo puede leer y subir paquetes de `infra/plataforma`.

**Con la UI**: `infra/plataforma → Settings → Repository → Deploy tokens → Add token`, nombre `respaldo`, fecha de caducidad y los *scopes* `read_package_registry` y `write_package_registry`.

**Con la API**, sin que el token pase por la pantalla:

```bash
( umask 077
  curl -sS --fail-with-body -H "PRIVATE-TOKEN: $GITLAB_TOKEN" -X POST "$GITLAB_URL/api/v4/projects/$PP/deploy_tokens" \
    --data name=respaldo --data "expires_at=$(date -d '+180 days' +%F)" \
    --data 'scopes[]=read_package_registry' --data 'scopes[]=write_package_registry' \
    | jq -r '"Deploy-Token: " + .token' > ~/.config/bc-respaldo/cabecera

  cat > ~/.config/bc-respaldo/respaldo.env <<FIN
RESPALDO_DIR=$HOME/bc-respaldo
RESPALDO_CLAVE=$HOME/.config/bc-respaldo/clave
RESPALDO_CABECERA=$HOME/.config/bc-respaldo/cabecera
REPO_LAB=/ruta/al/repositorio/bc-gitlab
GITLAB_API=$GITLAB_URL/api/v4
RESPALDO_PROYECTO=$(glab api "projects/$PP" | jq -r .id)
FIN
)
```

Cambia `REPO_LAB` por la ruta real. Anota la caducidad del token en `docs/secretos.md` (Semana 10).

**Verifica**:

```bash
glab api "projects/$PP/deploy_tokens" | jq -c '.[] | {name, scopes, expires_at}'
grep -v CLAVE ~/.config/bc-respaldo/respaldo.env
```

---

## Paso 4: El primer respaldo completo, y `cron`

**Por qué**: primero a mano, para ver los errores. Después instalas una **copia** del script fuera del clon, porque el clon cambia de rama y `cron` no debe depender de en cuál estés.

```bash
mkdir -p ~/.local/bin
install -m 700 respaldo/respaldar.sh ~/.local/bin/bc-respaldar
~/.local/bin/bc-respaldar
# Respaldo 1798082607_2026_12_24_19.5.9 en /home/…/bc-respaldo, 44 s
```

```bash
R=$(ls -d ~/bc-respaldo/[0-9]* | tail -n 1); ls -lh "$R"; jq . "$R/manifiesto.json"
( cd "$R" && sha256sum -c SHA256SUMS )
~/bc-respaldo/recuento.sh gitlab > "$R/recuento.txt"
gpg --batch --quiet --pinentry-mode loopback --passphrase-file ~/.config/bc-respaldo/clave \
  -d "$R/sobre.tar.gpg" | tar -tf - | head
```

La última orden abre el sobre sin escribir nada en disco: demuestra que la clave sirve.

Ahora `cron`. Elige una hora a la que tu máquina **esté encendida**; el ejemplo usa las 12:00.

```bash
systemctl is-active cron
( crontab -l 2>/dev/null; echo '0 12 * * * $HOME/.local/bin/bc-respaldar >> $HOME/bc-respaldo/respaldo.log 2>&1' ) | crontab -
crontab -l
```

Espera al minuto siguiente y lanza un segundo respaldo a mano, para tener dos manifiestos.

**Verifica**:

```bash
glab api "projects/$PP/packages?package_type=generic&package_name=respaldo" | jq -r '.[] | "\(.version)  \(.created_at)"'
```

---

## Paso 5: La vigilancia

**Por qué**: si `cron` deja de ejecutarse, no hay ningún error en ningún sitio. Hace falta algo que eche en falta el manifiesto.

Crea `respaldo/vigilar.mjs`:

```javascript
// Vigila el respaldo desde el pipeline programado de infra/plataforma.
// Lee los manifiestos que publica respaldar.sh y falla si el último es viejo
// o pesa mucho menos que el anterior. Avisa por la integración HTTP (Semana 21).
const { CI_API_V4_URL, CI_PROJECT_ID, CI_JOB_TOKEN, ALERTA_SBOM_URL, ALERTA_SBOM_TOKEN } = process.env;
const MAX_HORAS = Number(process.env.RESPALDO_MAX_HORAS ?? 24);
const api = `${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/packages`;
const cabecera = { headers: { "JOB-TOKEN": CI_JOB_TOKEN } };

async function pedir(url, opciones) {
  const r = await fetch(url, opciones);
  if (!r.ok) throw new Error(`${r.status} en ${url}`);
  return r.json();
}

const paquetes = await pedir(
  `${api}?package_type=generic&package_name=respaldo&order_by=created_at&sort=desc&per_page=2`, cabecera);
const [ultimo, anterior] = await Promise.all(paquetes.map((p) =>
  pedir(`${api}/generic/respaldo/${p.version}/manifiesto.json`, cabecera)));

const problemas = [];
if (!ultimo) {
  problemas.push("no hay ningún manifiesto de respaldo");
} else {
  const horas = (Date.now() - Date.parse(ultimo.creado)) / 3_600_000;
  console.log(`Último respaldo: ${ultimo.id}, hace ${horas.toFixed(1)} h, ${(ultimo.bytes / 1e6).toFixed(0)} MB`);
  if (!(horas <= MAX_HORAS)) problemas.push(`el último respaldo tiene ${horas.toFixed(1)} h (máximo ${MAX_HORAS})`);
  if (anterior && ultimo.bytes < anterior.bytes / 2) problemas.push("el último respaldo pesa menos de la mitad que el anterior");
}

const aviso = {
  title: "Respaldo de la instancia sin garantías",
  fingerprint: "respaldo-instancia",
  monitoring_tool: "respaldo",
  service: "gitlab",
  severity: "critical",
};
if (problemas.length) {
  aviso.description = problemas.join("; ");
  aviso.start_time = new Date().toISOString();
} else {
  aviso.end_time = new Date().toISOString();
}
const r = await fetch(ALERTA_SBOM_URL, {
  method: "POST",
  headers: { Authorization: `Bearer ${ALERTA_SBOM_TOKEN}`, "Content-Type": "application/json" },
  body: JSON.stringify(aviso),
});
// Resolver una alerta que no está abierta devuelve 400: no es un fallo.
if (!r.ok && !(r.status === 400 && !problemas.length)) throw new Error(`La alerta no entró: ${r.status}`);

if (problemas.length) {
  console.error(`FALLO: ${aviso.description}`);
  process.exit(1);
}
console.log("Respaldo al día");
```

En `.gitlab-ci.yml`, añade `respaldo/**/*` a `changes` en `.validar`, para que el cambio pase por el pipeline:

```yaml
    - changes:
        paths: [observabilidad/**/*, respaldo/**/*, .gitlab-ci.yml]
```

Y al final del archivo, el job:

```yaml
# Vigilancia del respaldo (Semana 22). respaldar.sh corre en la máquina y publica
# un manifiesto por respaldo; este job falla si el último es viejo o encogió.
vigilar-respaldo:
  stage: escanear
  image: node:22.23.4-alpine3.24@sha256:0e1754758c2df4cfa3e68d59e2e1b7374bb7fd9ea6328eaaacf15cc934af8202
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule" && $CI_COMMIT_REF_PROTECTED == "true"
  needs: []
  script:
    - node respaldo/vigilar.mjs
```

Usa `ALERTA_SBOM_URL` y `ALERTA_SBOM_TOKEN` de la Semana 21: Free permite una integración HTTP por proyecto, así que la comparten. La huella `respaldo-instancia` mantiene las alertas separadas.

```bash
glab ci lint
git add docs/recuperacion.md respaldo .gitlab-ci.yml
git commit -m "feat(respaldo): respaldo diario de la instancia y su vigilancia"
git push -u origin respaldo && glab mr create --fill --target-branch main
```

Fusiona cuando el pipeline esté en verde. Después, mueve el programa de la Semana 21 a una hora después de tu respaldo:

```bash
SID=$(glab api "projects/$PP/pipeline_schedules" | jq -r '.[0].id')
glab api --method PUT "projects/$PP/pipeline_schedules/$SID" -f cron="0 13 * * *" | jq -c '{cron, next_run_at}'
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10 && glab ci status --live --branch main --repo <grupo>/infra/plataforma
```

**Verifica**: en el log de `vigilar-respaldo`:

```
Último respaldo: 1798081077_2026_12_24_19.5.9, hace 0.0 h, 391 MB
Respaldo al día
```

---

## Paso 6: El simulacro

**Por qué**: una alarma que nunca ha sonado no se sabe si suena. `RESPALDO_MAX_HORAS=0` hace que cualquier respaldo sea viejo. La variable va **en el programa**, y se borra al terminar.

```bash
glab api --method POST "projects/$PP/pipeline_schedules/$SID/variables" -f key=RESPALDO_MAX_HORAS -f value=0
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10; glab ci status --live --branch main --repo <grupo>/infra/plataforma
```

El job **falla**, y es lo correcto:

```
FALLO: el último respaldo tiene 0.0 h (máximo 0)
```

En `Monitor → Alerts` hay una alerta crítica con su incidencia. Ahora, la vuelta a la normalidad:

```bash
glab api --method DELETE "projects/$PP/pipeline_schedules/$SID/variables/RESPALDO_MAX_HORAS"
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
```

**Verifica**:

```bash
glab api graphql -f query='{ project(fullPath: "<grupo>/infra/plataforma") {
  alertManagementAlerts(first: 5) { nodes { title monitoringTool status issue { iid state } } } } }' \
  | jq -c '.data.project.alertManagementAlerts.nodes[] | select(.monitoringTool == "respaldo")'
# {"title":"Respaldo de la instancia sin garantías","monitoringTool":"respaldo","status":"RESOLVED","issue":{"iid":"6","state":"closed"}}
```

---

## ✅ Resultado

- [ ] `respaldar.sh` y `vigilar.mjs` en `main`, sin secretos dentro
- [ ] La clave del sobre en el gestor de contraseñas
- [ ] Un *deploy token* con dos *scopes* y fecha de caducidad
- [ ] `cron` programado y dos manifiestos publicados
- [ ] La alerta del simulacro abierta y resuelta

```bash
./scripts/verificar-semana.sh 22
```

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `Falta db/registry_database.sql.gz en el respaldo` | La base del registry no entra | Práctica 01, paso 4 |
| `Ya hay un respaldo en marcha` | Otro proceso tiene el cerrojo | Espera; si no hay ninguno, el cerrojo ya está libre |
| `curl: (22)` con `401` al publicar | Token caducado o cabecera mal escrita | Paso 3. La copia local sí se ha hecho |
| Funciona a mano y no en `cron` | La máquina estaba apagada, o `cron` parado | `~/bc-respaldo/respaldo.log` y `systemctl is-active cron` |
| `gpg: decryption failed: Bad session key` | Clave distinta a la que cifró | Usa la clave guardada con ese respaldo |
| `vigilar-respaldo`: `TypeError: Failed to parse URL` | `ALERTA_SBOM_URL` vacía: el programa no corre en una rama protegida | `ref=main` y `main` protegida |
| El pipeline programado falla por `escaneo-sbom` | Es el escaneo de la Semana 21, no el respaldo | Míralo aparte: puede que haya caducado una excepción |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — Inventario y primer respaldo](01-inventario-y-primer-respaldo.md) | [Práctica 03 — Restaurar en otra instancia](03-restaurar-en-otra-instancia.md) |
