# Práctica 03 — Restaurar en otra instancia

> Restauras tu respaldo en una instancia desechable, dos veces. La primera, mal a propósito: todo parece correcto y no lo está. La segunda, bien.

**Duración estimada**: 50 min
**Prerrequisitos**: Práctica 02 completada · Teorías [03](../1-teoria/03-los-secretos-van-aparte.md) y [05](../1-teoria/05-restaurar.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | El laboratorio parado y el respaldo elegido |
| 2 | Una restauración con los secretos equivocados |
| 3 | La prueba de que está rota |
| 4 | La restauración correcta |
| 5 | Las comprobaciones, con tiempos |
| 6 | El ensayo borrado y el laboratorio de vuelta |
| 7 | El borrador del procedimiento |

Esta práctica no tiene comprobaciones automáticas: ocurre en una instancia que se borra. Lo que queda son los tiempos, que irán a `docs/recuperacion.md`.

> [!IMPORTANT]
> El ensayo y el laboratorio no caben a la vez en 16 GB. Mientras dure la práctica, `localhost:8888` está parado.

---

## Paso 1: Parar y elegir

**Por qué**: se ensaya con el último respaldo, el que usarías de verdad. La versión y el registry se pasan como variables de la terminal, que ganan a `.env`, para no cambiar el archivo.

```bash
cd /ruta/al/repositorio/bc-gitlab
docker compose --profile base stop
k3d cluster stop bootcamp
export R=$(ls -d ~/bc-respaldo/[0-9]* | tail -n 1); export ID=$(basename "$R")
export ENSAYO_VERSION=$(jq -r .version "$R/manifiesto.json")-ce.0 ENSAYO_REGISTRY=true
export ALPINE=alpine:3.24.3@sha256:be2656061b536c1883c4034790e21d0a09c5aaaf51968b89368a3c0371ea2c9a
( cd "$R" && sha256sum -c SHA256SUMS ); echo "$ID en $ENSAYO_VERSION"
```

Y tres funciones para no repetir comandos:

```bash
esperar_ensayo() { until docker logs gitlab-ensayo 2>&1 | grep -q 'gitlab Reconfigured!'; do sleep 5; done; echo listo; }
restaurar_ensayo() {
  docker cp -q "$R/datos.tar" "gitlab-ensayo:/var/opt/gitlab/backups/${ID}_gitlab_backup.tar"
  docker exec gitlab-ensayo chown git:git "/var/opt/gitlab/backups/${ID}_gitlab_backup.tar"
  docker exec gitlab-ensayo gitlab-ctl stop puma
  docker exec gitlab-ensayo gitlab-ctl stop sidekiq
  docker exec gitlab-ensayo gitlab-backup restore BACKUP="$ID" force=yes > ~/bc-respaldo/restauracion.log 2>&1
  echo "salida: $?"
  docker exec gitlab-ensayo gitlab-ctl start > /dev/null
  until curl -sf -o /dev/null http://localhost:8889/-/readiness; do sleep 3; done; echo restaurado
}
borrar_ensayo() {
  docker compose --profile ensayo rm -sf gitlab-ensayo
  docker volume rm bc-gitlab-ensayo-config bc-gitlab-ensayo-logs bc-gitlab-ensayo-data
}
```

Todos los comandos nombran `gitlab-ensayo`. **No los adaptes a `gitlab`**: la restauración borra la base de datos donde se ejecuta.

**Verifica**: `datos.tar: OK`, `sobre.tar.gpg: OK`, y `docker ps` sin `gitlab`.

---

## Paso 2: La restauración que parece buena

**Por qué**: es lo que hace quien solo guardó el `.tar`. La instancia nueva se inventa sus secretos al arrancar.

```bash
docker compose --profile ensayo up -d gitlab-ensayo && time esperar_ensayo
time restaurar_ensayo
```

**Verifica**: `salida: 0` y `restaurado`. Tarda entre 5 y 6 minutos en total.

---

## Paso 3: Mirar dos veces

**Por qué**: tres comprobaciones dicen que sí y dos dicen que no. Si te quedas en las primeras, das por buena una instancia inservible.

```bash
curl -s -o /dev/null -w 'entrada: %{http_code}\n' http://localhost:8889/users/sign_in
diff <(~/bc-respaldo/recuento.sh gitlab-ensayo) "$R/recuento.txt" && echo "recuentos iguales"
```

`200` y recuentos iguales. Y ahora:

```bash
source ~/.bc-gitlab
curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" http://localhost:8889/api/v4/version
# {"message":"401 Unauthorized"}
docker exec gitlab-ensayo gitlab-rake gitlab:doctor:secrets 2>&1 | grep -v 'failures: 0' | tail
```

**Verifica**: tu token no vale, y el doctor cuenta decenas de filas:

```
- User failures: 8
- Ci::Variable failures: 17
- Ci::Runner failures: 1
…
Total: 41 row(s) affected
```

Busca en la lista qué significaría cada línea en tu plataforma. `Ci::Variable` son las credenciales de despliegue de `app`.

---

## Paso 4: La restauración correcta

**Por qué**: copiar los secretos ahora llegaría tarde, porque la instancia ya ha escrito con los suyos. Se empieza de cero, con el archivo en su sitio **antes** del primer arranque.

```bash
borrar_ensayo
docker compose --profile ensayo create gitlab-ensayo
```

Del sobre solo interesan los secretos: la configuración del ensayo es la de su compose. La cadena abre el sobre, saca el `tar` interior y de él un único archivo, sin dejar nada descifrado en disco:

```bash
gpg --batch --quiet --pinentry-mode loopback --passphrase-file ~/.config/bc-respaldo/clave -d "$R/sobre.tar.gpg" \
  | tar -xOf - ./etc-gitlab.tar \
  | tar -xOf - gitlab/gitlab-secrets.json \
  | docker run --rm -i -v bc-gitlab-ensayo-config:/c "$ALPINE" sh -c 'umask 077; cat > /c/gitlab-secrets.json; ls -l /c'
docker compose --profile ensayo start gitlab-ensayo && time esperar_ensayo
time restaurar_ensayo
```

**Verifica**: el archivo es de `root`, con permisos `-rw-------`, y la restauración termina con `salida: 0`.

---

## Paso 5: Las comprobaciones

**Por qué**: es la lista que seguirás en la práctica 04 con el reloj corriendo. Aquí la aprendes sin prisa.

```bash
diff <(~/bc-respaldo/recuento.sh gitlab-ensayo) "$R/recuento.txt" && echo "recuentos iguales"
curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" http://localhost:8889/api/v4/version | jq -r .version
docker exec gitlab-ensayo gitlab-rake gitlab:doctor:secrets 2>&1 | tail -n 2
for t in git:fsck artifacts:check lfs:check uploads:check; do
  echo "== $t"; docker exec gitlab-ensayo gitlab-rake "gitlab:$t" 2>&1 | grep -iE 'fail|error|done'
done
```

**Verifica**: recuentos iguales, con las etiquetas del registry; tu versión; `Total: 0 row(s) affected`; y ningún fallo en los archivos.

Comprueba también que la copia está aislada:

```bash
docker exec gitlab-ensayo getent hosts destino || echo "no alcanza destino"
```

Anota los tiempos. Los del laboratorio:

| Tramo | Medido | El tuyo |
|---|:--:|:--:|
| Arranque de la instancia vacía | 3 min 20 s | |
| `gitlab-backup restore` | 1 min 15 s | |
| Arranque de los servicios | 1 min | |
| `doctor:secrets` | 40 s | |

---

## Paso 6: Recoger

**Por qué**: el ensayo lleva tus datos de verdad, con sus secretos. No se deja por ahí.

```bash
borrar_ensayo
unset ENSAYO_VERSION ENSAYO_REGISTRY
docker compose --profile base up -d && k3d cluster start bootcamp
until curl -sf -o /dev/null http://localhost:8888/-/readiness; do sleep 10; done; echo listo
```

> [!WARNING]
> Se borra **por nombre**. `docker compose down -v` se llevaría también los volúmenes del laboratorio.

**Verifica**:

```bash
docker volume ls --format '{{.Name}}' | grep ensayo || echo "ensayo borrado"
~/bc-respaldo/recuento.sh gitlab
```

---

## Paso 7: El borrador del procedimiento

**Por qué**: en la práctica 04 vas a recuperar la instancia siguiendo tu manual, así que tiene que existir. Escríbelo ahora, con los comandos recientes. El desastre te dirá qué le falta, y lo corriges en el proyecto.

En `docs/recuperacion.md`, en una rama `recuperacion` del clon, añade detrás del inventario:

```markdown
## Objetivos

RPO: …, porque …
RTO: …, porque …
Condición de aborto: …

## Procedimiento

1. Elegir el respaldo y comprobar sus sumas
2. Crear el contenedor sin arrancarlo y colocar `/etc/gitlab` desde el sobre
3. Arrancar y esperar a `gitlab Reconfigured!`
4. Copiar los datos, parar Puma y Sidekiq, restaurar
5. Arrancar los servicios
6. Comprobar: recuentos, secretos, runner
```

Debajo de cada punto, el comando completo **para `gitlab`**, no para `gitlab-ensayo`, y el tiempo que mediste. No la fusiones todavía.

**Verifica**: los seis puntos tienen su comando, y ninguno nombra `gitlab-ensayo`.

---

## ✅ Resultado

- [ ] Has visto una restauración con salida `0` y 41 secretos rotos (o los que sean en tu caso)
- [ ] La segunda, con cero filas afectadas y los recuentos iguales
- [ ] Los cuatro tiempos anotados
- [ ] El ensayo y sus volúmenes borrados, y el laboratorio en marcha
- [ ] El borrador de objetivos y procedimiento en `docs/recuperacion.md`

**No pases a la práctica 04 si la segunda restauración no ha quedado perfecta.**

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `GitLab version mismatch` | `ENSAYO_VERSION` distinta de la del respaldo | Paso 1: sale del manifiesto |
| `etiquetas_registry` a 0 | Falta `ENSAYO_REGISTRY=true` o `REGISTRY_BACKUP_PASSWORD` | `echo $ENSAYO_REGISTRY`; `borrar_ensayo` y repite |
| El doctor sigue con fallos en el paso 5 | Los secretos entraron después de arrancar | `borrar_ensayo` y repite el paso 4 entero |
| `ERROR: must be owner of extension` en el log | Extensiones ya creadas | Ignóralo: es inocuo |
| `timeout: run: puma` al parar | Puma aún terminaba peticiones | Repite `gitlab-ctl stop puma` |
| `readiness` da 404 | Compose anterior a esta semana, sin `monitoring_whitelist` | `git pull` y `borrar_ensayo` |
| `port is already allocated` en 8889 | Queda otro ensayo | `docker ps` y `borrar_ensayo` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — El respaldo automático](02-el-respaldo-automatico.md) | [Práctica 04 — El desastre](04-el-desastre.md) |
