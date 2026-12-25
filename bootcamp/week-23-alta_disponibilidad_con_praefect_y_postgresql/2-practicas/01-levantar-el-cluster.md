# Práctica 01 — Levantar el cluster

> Siete contenedores nuevos junto a tu GitLab: dos PostgreSQL, PgBouncer, Praefect y tres Gitaly. Al final, GitLab conoce un segundo almacenamiento, todavía vacío.

**Duración estimada**: 50 min
**Prerrequisitos**: Teorías [01](../1-teoria/01-lo-que-se-cae-solo.md) y [02](../1-teoria/02-gitaly-cluster-por-dentro.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | Un respaldo de hoy |
| 2 | Las siete claves en `.env` |
| 3 | El perfil `ha` en marcha |
| 4 | La réplica de PostgreSQL comprobada |
| 5 | `cluster` registrado en GitLab |
| 6 | Los tres caminos probados |

---

## Paso 1: Un respaldo antes de tocar la arquitectura

**Por qué**: vas a cambiar dónde viven los repositorios. Si algo sale mal, vuelves con lo de la Semana 22, y para eso tiene que ser de hoy.

```bash
~/.local/bin/bc-respaldar
```

Si guardaste el script en otro sitio, usa esa ruta: es el que ejecuta tu `cron` (`crontab -l`).

**Verifica**:

```bash
R=$(ls -d ~/bc-respaldo/[0-9]* | tail -n 1); ( cd "$R" && sha256sum -c SHA256SUMS ); echo "$R"
```

Los archivos en `OK`, y la fecha de hoy en la ruta.

---

## Paso 2: Las claves

**Por qué**: cada tramo tiene su token (teoría 02, apartado 2.2). Seis se inventan. La séptima ya existe: es la que GitLab comparte con sus hooks, y los nodos nuevos necesitan la misma.

```bash
cd /ruta/al/repositorio/bc-gitlab && git pull && chmod 600 .env
for v in HA_PG_PASSWORD HA_PG_REPLICA_PASSWORD HA_PRAEFECT_SQL_PASSWORD \
         HA_PRAEFECT_EXTERNAL_TOKEN HA_PRAEFECT_INTERNAL_TOKEN HA_GITALY_TOKEN; do
  grep -q "^$v=." .env || { sed -i "/^$v=/d" .env; echo "$v=$(openssl rand -hex 24)" >> .env; }
done
sed -i '/^HA_SHELL_SECRET=/d' .env
echo "HA_SHELL_SECRET=$(docker exec gitlab cat /etc/gitlab/gitlab-secrets.json | jq -r .gitaly.gitlab_secret)" >> .env
```

**Verifica**: siete líneas con valor, sin mostrarlo.

```bash
grep -cE '^HA_[A-Z_]+(PASSWORD|TOKEN|SECRET)=.{20,}' .env
# 7
```

---

## Paso 3: Levantar el perfil

**Por qué**: el perfil se suma a `base`. Todavía no cambia nada en GitLab: puedes mirar el cluster por dentro sin riesgo.

```bash
docker compose --profile ha up -d
docker compose --profile ha ps --format 'table {{.Name}}\t{{.Status}}'
```

Los tres Gitaly y Praefect tardan cerca de un minuto en pasar a `healthy`. Mientras, abre `docker-compose.yml` y busca `Alta disponibilidad (S23`. Localiza el factor de replicación, las dos entradas de PgBouncer y la red `ha-network`.

**Verifica**: siete contenedores en marcha y la memoria que ocupan.

```bash
docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}' | grep -E 'pg-|pgbouncer|gitaly-|praefect'
```

En el laboratorio sumaron unos 900 MB: cada Gitaly alrededor de 230, Praefect 165 y los dos PostgreSQL menos de 80.

---

## Paso 4: La réplica

**Por qué**: `pg-2` ha nacido copiando a `pg-1`. Conviene ver el mecanismo sano antes de romperlo en la práctica 04.

```bash
q() { docker exec "$1" psql -U postgres -At -F' | ' -c "$2"; }
q pg-1 "select application_name, state, sync_state from pg_stat_replication"
q pg-1 "select slot_name, active, wal_status from pg_replication_slots"
q pg-2 "select pg_is_in_recovery()"
q pg-2 "create table prueba (i int)"
```

**Verifica**:

```
pg-2 | streaming | async
pg_2 | t | reserved
t
ERROR:  cannot execute CREATE TABLE in a read-only transaction
```

El error es la buena noticia: `pg-2` es una réplica y no acepta escrituras.

---

## Paso 5: Registrar el almacenamiento en GitLab

**Por qué**: con `HA_ENABLED=true`, el compose hace dos cosas en `gitlab`. Añade `cluster`, y pone al Gitaly de siempre a escuchar por TCP con su token. Lo segundo hace falta para mover repositorios: los nodos nuevos tienen que poder leer del antiguo, y a un socket de otro contenedor no llegan.

```bash
sed -i '/^HA_ENABLED=/d' .env && echo 'HA_ENABLED=true' >> .env
docker compose --profile base up -d gitlab
until docker logs --since 10m gitlab 2>&1 | grep -q 'gitlab Reconfigured!'; do sleep 5; done
until curl -sf -o /dev/null http://localhost:8888/-/readiness; do sleep 5; done; echo listo
```

> [!NOTE]
> El contenedor se recrea: GitLab no responde durante unos 3 minutos. Apúntalo contra el presupuesto de `docs/slo.md`. Montar alta disponibilidad también gasta disponibilidad.

**Verifica** desde la API, con el peso de cada almacenamiento para repositorios nuevos:

```bash
glab api application/settings | jq -c .repository_storages_weighted
# {"default":100,"cluster":0}
```

**En la UI**: *Admin → Settings → Repository → Repository storage*. `cluster` aparece con peso 0.

---

## Paso 6: Los tres caminos

**Por qué**: hay tres conexiones y cada una puede fallar por su cuenta. La tercera es la que se olvida: con ella rota, clonar funciona y empujar no.

```bash
pf() { docker exec -u git praefect /opt/gitlab/embedded/bin/praefect -config /var/opt/gitlab/praefect/config.toml "$@"; }
# 1. Praefect -> los tres Gitaly y su base de datos
pf check 2>&1 | tail -n 1
# 2. GitLab -> los dos almacenamientos
docker exec gitlab gitlab-rake gitlab:gitaly:check | grep '\.\.\.'
# 3. Cada Gitaly -> la API interna de GitLab
for n in 1 2 3; do
  docker exec -u git gitaly-$n /opt/gitlab/embedded/bin/gitaly check /var/opt/gitlab/gitaly/config.toml | tail -n 1
done
```

**Verifica**: `All checks passed.`; `default ... OK` y `cluster ... OK`; y tres veces `OK`.

Guarda `pf` y `q` en tu `~/.zshrc` o `~/.bashrc`. Las vas a usar en las tres prácticas que quedan.

---

## ✅ Resultado

- [ ] Un respaldo de hoy, comprobado
- [ ] Siete contenedores nuevos en marcha
- [ ] `pg-2` sigue a `pg-1` y rechaza escrituras
- [ ] GitLab ve `cluster`, con peso 0
- [ ] Los tres caminos en `OK`

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `pg-1` reinicia y dice `superuser password is not specified` | Falta `HA_PG_PASSWORD` en `.env` | Paso 2 y repite el 3. Solo si aún no has movido nada, borra antes `bc-gitlab-ha-pg-1-data` y `bc-gitlab-ha-pg-2-data` |
| Un contenedor reinicia con `Falta HA_…` | Una clave vacía: el compose no arranca sin ella | Paso 2 |
| `pg-2` repite `esperando a pg-1` | El primario no arranca | `docker logs pg-1` |
| `password authentication failed` tras cambiar una clave | Las contraseñas se fijan al nacer el volumen | Recupera la clave antigua, o borra los dos volúmenes si aún no has movido nada |
| `default ... FAIL` y Gitaly con `invalid config: not set` | Compose sin el bloque `storage` de la S23 | `git pull` y repite el paso 5 |
| `gitaly check` da `401` o `403` | `HA_SHELL_SECRET` no coincide con el de GitLab | Repite el paso 2 y `docker compose --profile ha up -d` |
| 502 tras el paso 5 | GitLab aún arranca | Espera; mira `docker logs -f gitlab` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 08](../1-teoria/08-hasta-donde-llega.md) | [Práctica 02 — Mover los repositorios](02-mover-los-repositorios.md) |
