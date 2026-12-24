# Práctica 04 — El desastre

> Borras tu instancia. De verdad: los volúmenes con los que llevas veintiuna semanas. Después la recuperas con el respaldo, el sobre y un reloj en marcha, y cuentas lo que ha pasado en una incidencia.

**Duración estimada**: 55 min
**Prerrequisitos**: Práctica 03 completada **con cero filas afectadas** · Teorías [06](../1-teoria/06-el-ensayo-de-desastre.md) y [07](../1-teoria/07-responder-a-un-incidente.md)

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | Un respaldo fresco, el testigo y el manual fuera de GitLab | `respaldo-reciente` |
| 2 | La red de seguridad | — |
| 3 | La pérdida | — |
| 4 | Una instancia vacía con su identidad | — |
| 5 | Los datos de vuelta | — |
| 6 | La comprobación completa, y el reloj parado | `etiquetas-en-el-registry` |
| 7 | La incidencia con su línea de tiempo | `incidencia-del-desastre` |
| 8 | La red de seguridad retirada | — |

> [!WARNING]
> Esta práctica **borra los volúmenes de tu instancia**. No la empieces si la segunda restauración de la práctica 03 no terminó con `Total: 0 row(s) affected`. No te saltes el paso 2.

---

## Paso 1: Antes

**Por qué**: el respaldo tiene que ser reciente, y el manual, legible sin GitLab. El **testigo** es un issue creado después del respaldo: representa el trabajo que se perderá.

```bash
source ~/.bc-gitlab
export PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri)
cd /ruta/al/repositorio/bc-gitlab
docker compose --profile observabilidad down
k3d cluster stop bootcamp
~/.local/bin/bc-respaldar
export R=$(ls -d ~/bc-respaldo/[0-9]* | tail -n 1); export ID=$(basename "$R")
~/bc-respaldo/recuento.sh gitlab | tee "$R/recuento.txt"
cp /ruta/a/tus/clones/plataforma/docs/recuperacion.md ~/bc-respaldo/
glab api --method POST "projects/$PP/issues" -f title="Testigo: creado después del respaldo" | jq '{iid, title}'
```

Las notas irán a un archivo local, porque la incidencia no se puede abrir en un GitLab que no existe:

```bash
anotar() { echo "$(date -u +%FT%TZ)|$1|$2" | tee -a ~/bc-respaldo/incidente.txt; }
: > ~/bc-respaldo/incidente.txt
```

Repasa la condición de aborto que escribiste en el manual. Por ejemplo: "si a los 45 minutos no hay instancia sana, vuelvo a la copia".

**Verifica**: el identificador de `$R` es de hace un momento, y el testigo existe.

---

## Paso 2: La red de seguridad

**Por qué**: si algo falla, esta copia te devuelve al punto de partida. Se hace con GitLab parado, para que PostgreSQL no esté a medio escribir.

```bash
cd /ruta/al/repositorio/bc-gitlab
export ALPINE=alpine:3.24.3@sha256:be2656061b536c1883c4034790e21d0a09c5aaaf51968b89368a3c0371ea2c9a
docker compose --profile base stop gitlab
for v in config data; do
  docker volume create "bc-gitlab-antes-$v"
  docker run --rm -v "bc-gitlab-$v:/de:ro" -v "bc-gitlab-antes-$v:/a" "$ALPINE" \
    sh -c 'find /a -mindepth 1 -delete; cp -a /de/. /a/'
done
```

Unos 50 segundos para 6 GB.

**Verifica**: los tamaños coinciden dos a dos.

```bash
for v in bc-gitlab-config bc-gitlab-antes-config bc-gitlab-data bc-gitlab-antes-data; do
  docker run --rm -v "$v:/v:ro" "$ALPINE" du -sm /v | sed "s#/v#$v#"
done
```

Si no coinciden, **para aquí** y repite la copia: el bucle vacía el destino antes de empezar.

---

## Paso 3: La pérdida

**Por qué**: es lo que hace un `down -v` en la carpeta equivocada, limitado a los tres volúmenes de GitLab. El reloj empieza ahora.

```bash
docker compose --profile base rm -sf gitlab
docker volume rm bc-gitlab-config bc-gitlab-logs bc-gitlab-data
anotar "Start time" "Volúmenes de GitLab borrados"
```

Mira qué ve el equipo:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8888/ || true
# 000
anotar "Impact detected" "GitLab no responde en localhost:8888"
```

**Verifica**: `docker volume ls | grep -E 'bc-gitlab-(config|data)$'` no devuelve nada.

Desde aquí, **trabaja con `~/bc-respaldo/recuperacion.md` abierto**. Cada vez que tengas que venir a esta página porque al manual le falta algo, apúntalo: es lo que corregirás en el proyecto.

---

## Paso 4: Una instancia vacía con su identidad

**Por qué**: primero la configuración y los secretos, después el arranque. Es el orden que la práctica 03 te enseñó por las malas.

```bash
anotar "Response initiated" "Empieza la restauración con el respaldo $ID"
( cd "$R" && sha256sum -c SHA256SUMS )
docker compose --profile base create gitlab
gpg --batch --quiet --pinentry-mode loopback --passphrase-file ~/.config/bc-respaldo/clave -d "$R/sobre.tar.gpg" \
  | tar -xOf - ./etc-gitlab.tar \
  | docker cp - "$(docker compose --profile base ps -aq gitlab)":/etc
docker compose --profile base start gitlab
until docker compose logs gitlab 2>&1 | grep -q 'gitlab Reconfigured!'; do sleep 5; done
anotar "" "Instancia vacía en marcha"
```

Unos tres minutos. Es buen momento para cambiar de papel y escribir el mensaje al equipo (teoría 07, apartado 3.1).

**Verifica**: los secretos son los del respaldo, no unos nuevos. Las dos sumas tienen que coincidir:

```bash
docker compose exec gitlab sha256sum /etc/gitlab/gitlab-secrets.json
docker run --rm -v bc-gitlab-antes-config:/c:ro "$ALPINE" sha256sum /c/gitlab-secrets.json
```

---

## Paso 5: Los datos

**Por qué**: PostgreSQL, Redis y Gitaly tienen que estar en marcha. Puma y Sidekiq, no.

```bash
docker compose cp "$R/datos.tar" "gitlab:/var/opt/gitlab/backups/${ID}_gitlab_backup.tar"
docker compose exec gitlab chown git:git "/var/opt/gitlab/backups/${ID}_gitlab_backup.tar"
docker compose exec gitlab gitlab-ctl stop puma
docker compose exec gitlab gitlab-ctl stop sidekiq
docker compose exec gitlab gitlab-backup restore BACKUP="$ID" force=yes > ~/bc-respaldo/restauracion.log 2>&1; echo "salida: $?"
docker compose exec gitlab gitlab-ctl start
until curl -sf -o /dev/null http://localhost:8888/-/readiness; do sleep 3; done
anotar "Impact mitigated" "GitLab responde con los datos restaurados"
```

**Verifica**: `salida: 0`.

---

## Paso 6: Comprobar, y solo entonces parar el reloj

**Por qué**: el tiempo de recuperación termina cuando sabes que está bien, no cuando carga la página.

```bash
diff <(~/bc-respaldo/recuento.sh gitlab) "$R/recuento.txt" && echo "recuentos iguales"
docker compose exec gitlab gitlab-rake gitlab:doctor:secrets 2>&1 | tail -n 2
glab api "projects/$PP/variables" | jq length
glab api runners/all | jq -c '.[] | {id, description, status}'
```

Y que se puede trabajar. Lanza la vigilancia del respaldo: usa un runner, el registro de paquetes y las variables cifradas a la vez.

```bash
SID=$(glab api "projects/$PP/pipeline_schedules" | jq -r '.[0].id')
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10; glab ci status --live --branch main --repo <grupo>/infra/plataforma
```

**Verifica**: recuentos iguales, `Total: 0 row(s) affected`, el runner `online` y `vigilar-respaldo` ejecutado. Es posible que falle por no encontrar el último manifiesto: se publicó **después** de crear el respaldo, así que se perdió con la instancia. Un `bc-respaldar` lo corrige, y lo harás en el paso 8.

```bash
anotar "End time" "Recuentos, secretos y runner comprobados"
glab api "projects/$PP/issues?search=Testigo" | jq length
# 0
cat ~/bc-respaldo/incidente.txt
```

El testigo no está. Ese cero es tu RPO: lo que pasó entre el respaldo y la pérdida ya no existe.

### Si se cumple la condición de aborto

```bash
docker compose --profile base rm -sf gitlab
docker volume rm bc-gitlab-config bc-gitlab-logs bc-gitlab-data
docker compose --profile base create gitlab
for v in config data; do
  docker run --rm -v "bc-gitlab-antes-$v:/de:ro" -v "bc-gitlab-$v:/a" "$ALPINE" sh -c 'find /a -mindepth 1 -delete; cp -a /de/. /a/'
done
docker compose --profile base start gitlab
```

Vuelves al momento anterior al borrado, testigo incluido. Anota en qué paso te quedaste: también es un resultado.

---

## Paso 7: La incidencia

**Por qué**: con la plataforma de vuelta, las notas pasan al sitio donde se buscan. Los eventos conservan su hora real, no la de ahora.

**Con la UI**: `Monitor → Incidents → Create incident`, etiqueta `desastre`, y en su pestaña *Timeline*, **Add new timeline event**.

**Con la API**:

```bash
glab api --method POST "projects/$PP/labels" -f name=desastre -f color="#E24329" > /dev/null
INC=$(glab api --method POST "projects/$PP/issues" -f title="GitLab no disponible: volúmenes borrados" \
  -f issue_type=incident -f labels=desastre)
IID=$(jq -r .iid <<< "$INC"); GID="gid://gitlab/Issue/$(jq -r .id <<< "$INC")"

while IFS='|' read -r hora etiqueta nota; do
  jq -n --arg id "$GID" --arg h "$hora" --arg n "$nota" --arg e "$etiqueta" '{
    query: "mutation($i: TimelineEventCreateInput!) { timelineEventCreate(input: $i) { errors } }",
    variables: {i: {incidentId: $id, occurredAt: $h, note: $n, timelineEventTagNames: (if $e == "" then [] else [$e] end)}}}' \
  | curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" -H 'Content-Type: application/json' -d @- "$GITLAB_URL/api/graphql" \
  | jq -c '.data.timelineEventCreate.errors // .errors'
done < ~/bc-respaldo/incidente.txt
```

Un `[]` por evento. Escribe en la descripción síntoma, causa y decisión, como en la Semana 21, y ciérrala:

```bash
glab api --method PUT "projects/$PP/issues/$IID" -f state_event=close | jq -c '{iid, state}'
```

**Verifica**:

```bash
jq -n --arg id "$GID" --arg p "<grupo>/infra/plataforma" '{
  query: "query($p: ID!, $id: IssueID!) { project(fullPath: $p) { incidentManagementTimelineEvents(incidentId: $id) { nodes { occurredAt note timelineEventTags { nodes { name } } } } } }",
  variables: {p: $p, id: $id}}' \
| curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" -H 'Content-Type: application/json' -d @- "$GITLAB_URL/api/graphql" \
| jq -r '.data.project.incidentManagementTimelineEvents.nodes[] | "\(.occurredAt)  \([.timelineEventTags.nodes[].name] | join(","))  \(.note)"'
```

De `Start time` a `End time` está tu tiempo de recuperación. Los minutos de máquina rondan los seis; lo demás eres tú leyendo, y es lo que un manual mejor acorta.

---

## Paso 8: Retirar la red

**Por qué**: `bc-gitlab-antes-*` contiene todos tus secretos sin cifrar. Se conserva hasta que estés seguro, no para siempre.

Primero, un respaldo nuevo de la instancia recuperada, la vigilancia otra vez y el clúster de vuelta:

```bash
~/.local/bin/bc-respaldar
glab api --method POST "projects/$PP/pipeline_schedules/$SID/play"
sleep 10; glab ci status --live --branch main --repo <grupo>/infra/plataforma
k3d cluster start bootcamp
```

Con el manifiesto nuevo publicado, `vigilar-respaldo` termina en verde.

Trabaja con ella al menos hasta terminar el proyecto. Cuando hayas hecho un `git push`, un pipeline de `app` y un `docker pull` sin sorpresas:

```bash
docker volume rm bc-gitlab-antes-config bc-gitlab-antes-data
```

**Verifica**: `docker volume ls | grep antes` no devuelve nada.

---

## ✅ Resultado

- [ ] La instancia borrada y recuperada, con recuentos iguales y cero filas afectadas
- [ ] El tiempo de recuperación medido de la pérdida a la comprobación
- [ ] El testigo perdido, y entendido por qué
- [ ] La incidencia `desastre` cerrada, con su línea de tiempo
- [ ] Un respaldo posterior, `vigilar-respaldo` en verde y la red de seguridad retirada

```bash
./scripts/verificar-semana.sh 22
```

Quedan en rojo las del proyecto: `plan-de-recuperacion`, `ensayos-registrados`, `postmortem-escrito` y `acciones-del-postmortem`.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `volume is in use` al borrar | Otro contenedor lo monta (Alloy lee los logs) | `docker compose --profile observabilidad down` y repite |
| Las sumas de `gitlab-secrets.json` no coinciden | La instancia arrancó antes de recibir el archivo | Borra los tres volúmenes y repite el paso 4 |
| `tar: ./etc-gitlab.tar: Not found in archive` | El sobre no es de este script | `tar -tf` sobre el sobre descifrado para ver los nombres |
| `401` con tu token tras restaurar | Token creado después del respaldo, o secretos equivocados | El doctor lo aclara: con 0 filas, crea un token nuevo |
| El runner sale `offline` | Aún no ha vuelto a preguntar | Espera un minuto; si sigue, `docker compose restart gitlab-runner` |
| `docker login` funciona y `docker pull` no encuentra la etiqueta | Falta la base del registry | `grep registry ~/bc-respaldo/restauracion.log` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | `/etc/gitlab` no vino del sobre entero | Paso 4: se copia el directorio completo |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — Restaurar en otra instancia](03-restaurar-en-otra-instancia.md) | [Proyecto de la semana](../3-proyecto/README.md) |
