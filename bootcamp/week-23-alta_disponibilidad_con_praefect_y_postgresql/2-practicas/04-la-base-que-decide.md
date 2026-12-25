# Práctica 04 — La base que decide

> Tres discos sanos no sirven de nada si muere la base que sabe cuál está al día. La matas, promueves la réplica y lo dejas todo como estaba, con los papeles cambiados.

**Duración estimada**: 60 min
**Prerrequisitos**: Práctica 03 completada, con el cluster entero · Teorías [05](../1-teoria/05-postgresql-replicado.md) y [06](../1-teoria/06-conmutar-la-base.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | La réplica, síncrona |
| 2 | El precio de que lo sea |
| 3 | El primario muerto y sus efectos |
| 4 | La réplica promovida y PgBouncer girado |
| 5 | El primario antiguo, rehecho como réplica |
| 6 | El reparto nuevo, fijado en `.env` |
| 7 | `ha/estado.sh` |

Necesitas `pf` y `q` (práctica 01), `RUTA` y `P` (práctica 02), y la rama `ensayo-ha`:

```bash
cd /ruta/a/tus/clones/app && git worktree add ../app-ensayo ensayo-ha
empuja() ( cd /ruta/a/tus/clones/app-ensayo && git commit -q --allow-empty -m "chore: $1" && time timeout 60 git push -q -o ci.skip origin ensayo-ha && echo empujado )
cd /ruta/al/repositorio/bc-gitlab
```

---

## Paso 1: Réplica síncrona

**Por qué**: GitLab la recomienda para la base de Praefect. Una generación olvidada puede dar por buena una copia vieja.

```bash
q pg-1 "alter system set synchronous_standby_names = '*'"
q pg-1 "select pg_reload_conf()"
sleep 1; q pg-1 "select application_name, sync_state from pg_stat_replication"
empuja "con réplica síncrona"
```

**Verifica**: `pg-2 | sync`, y un `push` de medio segundo, como antes.

---

## Paso 2: El precio

**Por qué**: "síncrona" suena a mejor sin más. Mira qué pasa cuando muere la **réplica**, la pieza que en teoría sobra.

```bash
docker kill pg-2
empuja "con la réplica caída"
```

A los 60 segundos, el `push` sigue esperando y `timeout` lo corta. El primario funciona, pero no confirma nada hasta que la réplica lo tenga.

```bash
docker start pg-2; sleep 8
empuja "con la réplica de vuelta"
```

**Verifica**: el último termina en menos de un segundo, y se lleva los dos commits.

En una emergencia, la salida es `alter system reset synchronous_standby_names` y `pg_reload_conf()`: renuncias a la garantía para poder escribir. Apúntalo para el proyecto.

---

## Paso 3: Matar al primario

**Por qué**: hasta ahora el cluster se ha arreglado solo. Aquí no. Conviene saber qué aspecto tiene desde fuera.

```bash
q pg-1 "select pg_current_wal_lsn()"; q pg-2 "select pg_last_wal_replay_lsn()"
T=$(date +%s); docker kill pg-1
curl -s -o /dev/null -m 60 -w 'issues: %{http_code} en %{time_total} s\n' -H "PRIVATE-TOKEN: $GITLAB_TOKEN" "http://localhost:8888/api/v4/projects/$P/issues"
curl -s -o /dev/null -m 60 -w 'código: %{http_code} en %{time_total} s\n' -H "PRIVATE-TOKEN: $GITLAB_TOKEN" "http://localhost:8888/api/v4/projects/$P/repository/files/README.md/raw?ref=main"
empuja "sin base de datos"
```

**Verifica**: los *issues* responden al momento, porque su base es otra. El código tarda unos 30 segundos y da `404`. El `push` falla. Los tres Gitaly están perfectamente sanos.

---

## Paso 4: Promover y girar el cartel

**Por qué**: el orden de la teoría 06. `pg-1` está muerto, y como lo mataste con `docker kill` no volverá solo. Comprobado eso, se promueve.

```bash
docker inspect -f '{{.State.Status}}' pg-1      # exited: es la barrera contra dos primarios
q pg-2 "select pg_promote()"
q pg-2 "select pg_is_in_recovery()"             # f: ya acepta escrituras
```

PgBouncer sigue apuntando a `pg-1`:

```bash
sed -i '/^PG_PRIMARIO=/d' .env && echo 'PG_PRIMARIO=pg-2' >> .env
docker compose --profile ha up -d --no-deps pgbouncer
until pf sql-ping > /dev/null 2>&1; do sleep 1; done; echo "corte: $(( $(date +%s) - T )) s"
empuja "tras promover"
pf dataloss
```

**Verifica**: el `push` sale, y `All repositories are available!`. La promoción y el giro son unos pocos segundos: casi todo el corte lo has gastado leyendo y escribiendo. Ese es el coste de lo manual.

---

## Paso 5: Rehacer `pg-1`

**Por qué**: su historia se separó de la de `pg-2` en la promoción. No se arranca: se rehace como réplica.

> [!WARNING]
> Borras el volumen de datos de `pg-1`. Lee el nombre dos veces, y comprueba antes que `pg-2` es el primario. Al revés, borrarías la única copia buena.

```bash
if [ "$(q pg-2 'select pg_is_in_recovery()')" = f ] \
  && docker compose --profile ha rm -sf pg-1 && docker volume rm bc-gitlab-ha-pg-1-data; then
  sed -i -e '/^PG1_PRIMARIO=/d' -e '/^PG2_PRIMARIO=/d' .env
  printf 'PG1_PRIMARIO=pg-2\nPG2_PRIMARIO=\n' >> .env
  docker compose --profile ha up -d --no-deps pg-1; sleep 15
else echo "PARA: pg-2 no es el primario o pg-1 no se ha podido borrar"; fi
q pg-2 "select application_name, state, sync_state from pg_stat_replication"
```

`PG1_PRIMARIO` solo cuenta con el volumen vacío: le dice a `pg-1` de quién copiarse al nacer.

**Verifica**: `pg-1 | streaming | async`. **Asíncrona**: el ajuste del paso 1 vivía en el nodo que ya no existe.

---

## Paso 6: Fijar el reparto

**Por qué**: decide si la quieres síncrona, ahora que sabes lo que cuesta, y ponlo en el primario actual. Comprueba también que `.env` cuenta la verdad: es lo que leerá Compose la próxima vez.

```bash
q pg-2 "alter system set synchronous_standby_names = '*'"; q pg-2 "select pg_reload_conf()"   # si es tu decisión
grep -E '^PG(_|1_|2_)PRIMARIO' .env
docker compose --profile ha up -d
pf check 2>&1 | tail -n 1
```

**Verifica**: `PG_PRIMARIO=pg-2`, `PG1_PRIMARIO=pg-2`, `PG2_PRIMARIO=` vacía, y `All checks passed.`

---

## Paso 7: Un script que lo mire todo

**Por qué**: esta semana has visto tres estados en los que GitLab **parece** ir bien: un Gitaly caído, dos caídos y una réplica desconectada. Nadie te va a avisar si no preguntas.

En el clon de `infra/plataforma`, en una rama `alta-disponibilidad`, crea `ha/estado.sh`:

```bash
#!/usr/bin/env bash
# Estado del cluster. Sale con 1 si falta redundancia, aunque el servicio funcione.
set -uo pipefail
mal=0
aviso() { echo "MAL  $*"; mal=1; }
pf() { docker exec -u git praefect /opt/gitlab/embedded/bin/praefect -config /var/opt/gitlab/praefect/config.toml "$@"; }

pf check > /dev/null 2>&1 && echo "bien praefect check" || aviso "praefect check"

if pf dataloss -partially-unavailable 2>/dev/null | grep -q 'fully available'; then
  echo "bien todas las copias al día"
else
  aviso "hay repositorios con menos copias: praefect dataloss -partially-unavailable"
fi

primarios=0
for n in pg-1 pg-2; do
  [ "$(docker exec "$n" psql -U postgres -Atc 'select pg_is_in_recovery()' 2>/dev/null)" = f ] || continue
  primarios=$((primarios + 1))
  r=$(docker exec "$n" psql -U postgres -Atc "select count(*) from pg_stat_replication where state = 'streaming'")
  [ "$r" -ge 1 ] && echo "bien $n es primario y tiene réplica" || aviso "$n es primario y no tiene réplica"
done
[ "$primarios" -eq 1 ] || aviso "hay $primarios primarios de PostgreSQL"

exit "$mal"
```

Pruébalo con todo sano y con algo roto. Una comprobación que nunca has visto fallar no es una comprobación:

```bash
bash ha/estado.sh; echo "salida $?"
docker kill gitaly-3; sleep 15; bash ha/estado.sh; echo "salida $?"
docker start gitaly-3; sleep 60; bash ha/estado.sh; echo "salida $?"
```

**Verifica**: salidas `0`, `1` y `0`. Haz commit; la merge request la completas en el proyecto. Y recoge el árbol de trabajo:

```bash
cd /ruta/a/tus/clones/app && git worktree remove ../app-ensayo
```

---

## ✅ Resultado

- [ ] Has visto una réplica síncrona bloquear las escrituras
- [ ] El corte por la caída del primario, medido
- [ ] `pg-2` es el primario y `pg-1` lo sigue
- [ ] `.env` refleja el reparto nuevo
- [ ] `ha/estado.sh` falla cuando tiene que fallar

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `push` lento o bloqueado con todo en marcha | Síncrona y sin réplica conectada | `pg_stat_replication`; arranca la réplica o `reset synchronous_standby_names` |
| `pg-1` repite `esperando a pg-2` | `pg-2` no está en marcha | `docker start pg-2` |
| `replication slot "pg_1" already exists` | Segundo intento de rehacerlo | `q pg-2 "select pg_drop_replication_slot('pg_1')"` y repite |
| `pg-1` arranca como primario | Volumen vacío y `PG1_PRIMARIO` sin valor | Repite el paso 5 entero |
| `pf check` falla con `read-only transaction` | PgBouncer apunta a una réplica | `PG_PRIMARIO` en `.env` y recrea `pgbouncer` |
| Dos nodos con `pg_is_in_recovery` en `f` | Dos primarios | Para el que no recibe tráfico y rehazlo |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — Matar un nodo](03-matar-un-nodo.md) | [Proyecto de la semana](../3-proyecto/README.md) |
