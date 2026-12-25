# Práctica 02 — Mover los repositorios

> `app` cambia de casa mientras sigue en uso. Primero ella sola, y cuando estés seguro, todos los demás.

**Duración estimada**: 45 min
**Prerrequisitos**: Práctica 01 completada · Teorías [02](../1-teoria/02-gitaly-cluster-por-dentro.md) y [07](../1-teoria/07-mover-y-respaldar-un-cluster.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | El inventario de lo que se mueve |
| 2 | Los proyectos nuevos, al cluster |
| 3 | `app` movida |
| 4 | Sus tres copias comprobadas |
| 5 | El resto, movido |
| 6 | El hook de la Semana 07, en los tres nodos |

Las rutas de esta práctica piden un token de administrador.

---

## Paso 1: El inventario

**Por qué**: después querrás demostrar que no falta nada. Guarda el último commit de cada proyecto **antes** de moverlos.

```bash
source ~/.bc-gitlab
inventario() {
  glab api --paginate "projects?per_page=100" | jq -r '.[].id' | sort -n | while read -r id; do
    printf '%s %s\n' "$id" "$(glab api "projects/$id/repository/commits?per_page=1&all=true" 2>/dev/null | jq -r '.[0].id // "vacio"' 2>/dev/null)"
  done
}
inventario | tee ~/inventario-antes.txt
glab api "projects?repository_storage=default&per_page=100" | jq length
```

**Verifica**: una línea por proyecto, y todos en `default`.

---

## Paso 2: Los nuevos, al cluster

**Por qué**: si no cambias el peso, mientras mueves los viejos se crean otros en el sitio antiguo.

**Con la UI**: *Admin → Settings → Repository → Repository storage*. `cluster` a 100, `default` a 0, y *Save changes*.

**Con `glab`**:

```bash
glab api --method PUT "application/settings?repository_storages_weighted%5Bcluster%5D=100&repository_storages_weighted%5Bdefault%5D=0" \
  | jq -c .repository_storages_weighted
```

**Verifica**: `{"default":0,"cluster":100}`.

---

## Paso 3: Mover `app`

**Por qué**: uno primero. Mientras dura el movimiento, el repositorio está en **solo lectura**: un `push` se rechaza y hay que repetirlo. Con repositorios pequeños es un segundo; con uno de varios gigas, avisa antes.

```bash
P=$(printf '%s' "<grupo>/app" | jq -sRr @uri)
M=$(glab api --method POST "projects/$P/repository_storage_moves" -f destination_storage_name=cluster | jq .id)
sleep 5; glab api "projects/$P/repository_storage_moves/$M" | jq '{state, source_storage_name, destination_storage_name, error_message}'
```

**Verifica**: `state` es `finished`, y el proyecto lo confirma:

```bash
glab api "projects/$P" | jq -r .repository_storage
# cluster
```

El movimiento incluye la wiki del proyecto, que es otro repositorio.

---

## Paso 4: Las tres copias

**Por qué**: `finished` dice que GitLab está conforme. Ahora pregunta al cluster, y después a los discos.

```bash
ID=$(glab api "projects/$P" | jq .id)
ruta() { docker exec gitlab gitlab-psql -d gitlabhq_production -Atc "select disk_path from project_repositories where project_id = $1"; }
RUTA="$(ruta "$ID").git"; echo "$RUTA"
pf metadata -virtual-storage cluster -relative-path "$RUTA"
```

Tres `Storage`, las tres con `fully up to date` y `Healthy: true`. Compara `Relative Path` con `Replica Path`: el nombre que usa GitLab ya no es el directorio del disco.

Y la prueba que no depende de lo que diga ninguna base de datos, una suma de todas las referencias calculada en cada nodo:

```bash
docker exec gitlab gitlab-rake "gitlab:praefect:replicas[$ID]"
```

**Verifica**: el mismo valor en las tres columnas:

```
Project name | gitaly-1 (primary)  | gitaly-2            | gitaly-3
app          | 39b62e7b9aed1539…   | 39b62e7b9aed1539…   | 39b62e7b9aed1539…
```

Haz también un `git fetch` en tu clon de `app`. La URL no ha cambiado: para quien usa GitLab no ha pasado nada.

---

## Paso 5: El resto

**Por qué**: con el primero comprobado, se programan todos de una vez. Los *snippets* tienen su propio movimiento.

```bash
glab api --method POST project_repository_storage_moves \
  -f source_storage_name=default -f destination_storage_name=cluster
glab api --method POST snippet_repository_storage_moves \
  -f source_storage_name=default -f destination_storage_name=cluster
until [ "$(glab api 'projects?repository_storage=default&per_page=100' | jq length)" = 0 ]; do sleep 3; done; echo "nada en default"
glab api "project_repository_storage_moves?per_page=100" | jq -r 'group_by(.state)[] | "\(.[0].state): \(length)"'
```

**Verifica**: todos en `finished`, y el inventario no ha cambiado:

```bash
inventario | diff ~/inventario-antes.txt - && echo "ningún commit perdido"
pf dataloss -partially-unavailable
# All repositories are fully available on all assigned storages!
```

El Gitaly de `gitlab` se queda encendido y sin proyectos. No lo quites: es el sitio al que volverías.

---

## Paso 6: El hook de la Semana 07

**Por qué**: `app` tiene un `pre-receive` instalado con `gitaly hooks set`. El movimiento lo ha copiado a los tres nodos. Lo que cambia es **cómo se actualiza**: hay que hacerlo en cada nodo y con la ruta real del disco.

```bash
REPLICA=$(pf metadata -virtual-storage cluster -relative-path "$RUTA" | awk -F'"' '/^Replica Path/{print $2}')
for n in 1 2 3; do
  printf 'gitaly-%s ' "$n"
  docker exec gitaly-$n sha256sum "/var/opt/gitlab/git-data/repositories/$REPLICA/custom_hooks/pre-receive"
done
```

**Verifica**: la misma suma tres veces. Es la de tu archivo versionado (`git show origin/main:scripts/hooks/pre-receive | sha256sum` en el clon de `app`).

Anota el comando para la próxima actualización del hook. Donde antes ponía `--storage default` y la ruta `@hashed`, ahora:

```bash
for n in 1 2 3; do
  docker exec -i gitaly-$n /opt/gitlab/embedded/bin/gitaly hooks set \
    --storage gitaly-$n --repository "$REPLICA" \
    --config /var/opt/gitlab/gitaly/config.toml < hooks.tar
done
```

Si actualizas uno solo, la regla se aplicará o no según qué nodo atienda el `push`.

---

## ✅ Resultado

- [ ] Los proyectos nuevos nacen en el cluster
- [ ] `app` tiene tres copias con la misma suma
- [ ] `default` está vacío y el inventario coincide
- [ ] Sabes actualizar el hook en los tres nodos

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `state: failed` con `connection refused` | `default` no escucha por TCP | Práctica 01, pasos 5 y 6 |
| `403 Forbidden` | El token no es de administrador, o le falta `admin_mode` | `GITLAB_TOKEN` en `~/.bc-gitlab` |
| Se queda en `scheduled` | Sidekiq parado u ocupado | `docker exec gitlab gitlab-ctl status sidekiq` |
| `400` al pedir el movimiento | El proyecto ya está en `cluster` | Mira `repository_storage` |
| El inventario difiere en una línea | Alguien empujó entre medias | Comprueba que el commit nuevo es posterior |
| `custom_hooks: No such file` | `app` no tenía el hook instalado | Semana 07, práctica 03, con el comando de arriba |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — Levantar el cluster](01-levantar-el-cluster.md) | [Práctica 03 — Matar un nodo](03-matar-un-nodo.md) |
