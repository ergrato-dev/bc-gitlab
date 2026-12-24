# Práctica 01 — Inventario y primer respaldo

> Antes de automatizar nada, haces una lista de lo que hay que salvar, arreglas un hueco que el respaldo no te diría que tiene y mides el primero a mano.

**Duración estimada**: 50 min
**Prerrequisitos**: Semana 21 completada · Teorías [01](../1-teoria/01-que-puedes-perder.md), [02](../1-teoria/02-que-guarda-gitlab-backup.md) y [03](../1-teoria/03-los-secretos-van-aparte.md)

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | Sitio en disco y en memoria | — |
| 2 | El inventario en `docs/recuperacion.md` | `plan-de-recuperacion` (se completa en el proyecto) |
| 3 | Un respaldo incompleto, visto con tus ojos | — |
| 4 | La base del registry dentro del respaldo | — |
| 5 | La línea base con la que comparar | — |

```bash
source ~/.bc-gitlab
export G=<grupo> PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri) PA=$(printf '%s' "$PROYECTO" | jq -sRr @uri)
cd /ruta/al/repositorio/bc-gitlab
```

---

## Paso 1: Sitio

**Por qué**: esta semana habrá varias copias de tu instancia a la vez. La de la práctica 04 ocupa lo mismo que el original.

```bash
docker compose --profile observabilidad stop
docker system df -v | grep -E 'bc-gitlab-(data|config|logs)'
df -h ~ | tail -n 1
```

**Verifica**: tienes libre al menos **cuatro veces** lo que ocupa `bc-gitlab-data`. En el laboratorio, 6 GB de volumen y un respaldo de 390 MB.

---

## Paso 2: El inventario

**Por qué**: decidir qué no se respalda es tan útil como decidir qué sí. Si no está escrito, el día del desastre no se distingue una decisión de un olvido.

```bash
cd /ruta/a/tus/clones/plataforma && git switch main && git pull --ff-only
git switch -c respaldo
```

Crea `docs/recuperacion.md` con esta base y complétala con lo que tenga **tu** instancia:

```markdown
# Recuperación de la plataforma

## Inventario

| Pieza | Dónde vive | Quién la respalda | Si falta |
|---|---|---|---|
| Base de datos de GitLab | Volumen `bc-gitlab-data` | `gitlab-backup` | Se pierden issues, MR, variables y usuarios |
| Base de metadatos del registry | Volumen `bc-gitlab-data` | `gitlab-backup`, con `backup_role` | Las imágenes vuelven sin etiquetas |
| Repositorios, artefactos, imágenes, paquetes | Volumen `bc-gitlab-data` | `gitlab-backup` | Se pierden |
| `gitlab-secrets.json` y claves de host | Volumen `bc-gitlab-config` | El sobre | Lo cifrado no se puede leer |
| `config.toml` del runner | Volumen `bc-gitlab-runner-config` | El sobre | Hay que crear el runner otra vez |
| Claves de `destino` | Volúmenes `bc-gitlab-destino-*` | El sobre | No se puede desplegar |
| `.env` del laboratorio | Esta máquina | El sobre | Hay que rehacer la configuración |
| Clave de firma de Cosign | Variables de CI/CD de `app` | `gitlab-backup`, cifrada | No se puede firmar con la misma clave |
| Clave del sobre | Gestor de contraseñas | Yo | El sobre no se abre |
| Caché S3, espejo de Docker Hub | Volúmenes propios | Nadie: se rehacen | El primer pipeline tarda más |
| Métricas y logs | Volúmenes de observabilidad | Nadie: caducan en días | Se pierde el histórico reciente |
```

**Verifica**: compara la lista con los volúmenes que existen. Cada uno tiene que estar en alguna fila.

```bash
docker volume ls --format '{{.Name}}' | grep '^bc-gitlab'
```

No subas la rama todavía: la práctica 02 le añade los scripts.

---

## Paso 3: Un respaldo incompleto

**Por qué**: `gitlab-backup` termina con éxito aunque no pueda leer la base del registry (teoría 02, apartado 3). Conviene verlo antes de arreglarlo.

```bash
cd /ruta/al/repositorio/bc-gitlab
time docker compose exec gitlab gitlab-backup create STRATEGY=copy CRON=1; echo "salida: $?"
```

```bash
docker compose exec gitlab sh -c 'tar -tf "$(ls -t /var/opt/gitlab/backups/*.tar | head -n 1)" | grep "^db/"'
# db/
# db/database.sql.gz
```

**Verifica**: salida `0`, y **una sola** base de datos dentro. Restaurar este archivo te devolvería las imágenes sin ninguna etiqueta. Anota cuánto ha tardado (44 s en el laboratorio).

---

## Paso 4: La base del registry, dentro

**Por qué**: el comando necesita un usuario de PostgreSQL que pueda leer la base `registry`. El compose configura las tres claves de `gitlab.rb` si `REGISTRY_BACKUP_PASSWORD` tiene valor.

```bash
cd /ruta/al/repositorio/bc-gitlab
sed -i '/^REGISTRY_BACKUP_PASSWORD=/d' .env
echo "REGISTRY_BACKUP_PASSWORD=$(openssl rand -hex 24)" >> .env
docker compose --profile base up -d gitlab
until curl -sf -o /dev/null http://localhost:8888/-/readiness; do sleep 10; done; echo listo
```

El contenedor se recrea con la configuración nueva. Los datos están en los volúmenes y no se tocan. Tarda unos tres minutos.

```bash
docker compose exec gitlab ls /opt/gitlab/etc/gitlab-backup/env
# env-backup_user  env-connection  env-restore_user
docker compose exec gitlab gitlab-backup create STRATEGY=copy CRON=1
```

**Verifica**: ahora hay dos bases.

```bash
docker compose exec gitlab sh -c 'tar -tf "$(ls -t /var/opt/gitlab/backups/*.tar | head -n 1)" | grep "^db/"'
# db/
# db/database.sql.gz
# db/registry_database.sql.gz
```

---

## Paso 5: La línea base

**Por qué**: después de restaurar querrás saber si está todo. Para eso hace falta haberlo contado antes, y guardarlo fuera de GitLab. Se cuenta por SQL y no por API porque en la práctica 03 habrá una instancia donde tu token no funcione.

```bash
mkdir -p ~/bc-respaldo && chmod 700 ~/bc-respaldo
cat > ~/bc-respaldo/recuento.sh <<'FIN'
#!/usr/bin/env bash
# Recuento de una instancia, por SQL. Uso: recuento.sh <contenedor>
set -euo pipefail
docker exec "$1" gitlab-psql -At -F ' ' -c "
  select 'issues', count(*) from issues
  union all select 'merge_requests', count(*) from merge_requests
  union all select 'pipelines', count(*) from p_ci_pipelines
  union all select 'proyectos', count(*) from projects
  union all select 'usuarios', count(*) from users
  order by 1"
docker exec "$1" gitlab-psql -d registry -At -F ' ' -c "select 'etiquetas_registry', count(*) from tags"
FIN
chmod +x ~/bc-respaldo/recuento.sh
~/bc-respaldo/recuento.sh gitlab
```

**Verifica**: seis líneas con números que reconoces, y `etiquetas_registry` mayor que cero.

```
issues 24
merge_requests 21
pipelines 242
proyectos 13
usuarios 8
etiquetas_registry 50
```

En la práctica 02 guardarás este recuento junto a cada respaldo que vayas a ensayar.

---

## ✅ Resultado

- [ ] El inventario escrito, con una fila por volumen y las decisiones de no respaldar
- [ ] `REGISTRY_BACKUP_PASSWORD` en `.env`, y `db/registry_database.sql.gz` dentro del respaldo
- [ ] `~/bc-respaldo/recuento.sh` funcionando sobre `gitlab`
- [ ] La duración del respaldo anotada

```bash
./scripts/verificar-semana.sh 22
```

Todavía fallan casi todas: esta práctica prepara el terreno.

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `No space left on device` al respaldar | `STRATEGY=copy` necesita sitio para la copia | Libera disco, o repite sin `STRATEGY=copy` con la instancia sin uso |
| No existe `gitlab-backup/env` | Falta `backup_role`, o el compose es anterior a esta semana | `git pull` en el repositorio del bootcamp y repite el paso 4 |
| `Unable to connect to the registry database` | La clave cambió sin recrear el contenedor | `docker compose --profile base up -d gitlab` |
| GitLab no vuelve tras el paso 4 | Aún reconfigura, o falta memoria | `docker compose logs --tail 20 gitlab` y `docker stats --no-stream` |
| `relation "tags" does not exist` | El registry no usa la base de metadatos | `docker compose exec gitlab grep -A1 '^database' /var/opt/gitlab/registry/config.yml` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 08 — El postmortem](../1-teoria/08-el-postmortem.md) | [Práctica 02 — El respaldo automático](02-el-respaldo-automatico.md) |
