# Práctica 03 — Matar un nodo

> Un bucle hace un `push` tras otro. A mitad, matas el servidor que los está recibiendo. Al final cuentas los commits.

**Duración estimada**: 60 min
**Prerrequisitos**: Práctica 02 completada · Teorías [03](../1-teoria/03-escribir-en-tres-sitios.md) y [04](../1-teoria/04-cuando-cae-un-nodo.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | Una rama de ensayo y el nodo que vas a matar |
| 2 | El bucle, con la caída en medio |
| 3 | Los segundos de corte |
| 4 | La cuenta de commits |
| 5 | El nodo de vuelta y al día |
| 6 | El caso malo: ninguna copia válida |
| 7 | La incidencia |

> [!WARNING]
> Solo se tocan contenedores `gitaly-N`, y siempre con `docker kill` y `docker start`. No uses `down` ni borres volúmenes: aquí dentro están tus repositorios.

---

## Paso 1: Preparar

**Por qué**: hay que matar al **primario de `app`**, no a uno cualquiera. Matar a un secundario apenas se nota.

```bash
cd /ruta/a/tus/clones/app && git fetch origin
git worktree add ../app-ensayo -b ensayo-ha origin/main && cd ../app-ensayo
primario() { pf metadata -virtual-storage cluster -relative-path "$RUTA" | awk -F'"' '/^Primary/{print $2}'; }
primario
```

`RUTA` es la de la práctica 02, paso 4. Si has cambiado de terminal, vuelve a calcularla.

**Verifica**: responde `gitaly-1`, `gitaly-2` o `gitaly-3`.

---

## Paso 2: Escribir y matar

**Por qué**: una medida necesita escrituras continuas, cada una con su hora y su resultado. El bucle no reintenta: anota el fallo y sigue con el commit siguiente, como harían varias personas empujando. Los commits van firmados y con mensaje convencional porque el hook de la Semana 07 sigue ahí.

```bash
escribir() {
  : > ../ensayo.log; : > ../ensayo.err
  for n in $(seq 1 80); do
    git commit -q --allow-empty -m "chore: ensayo-ha $n"
    if timeout 60 git push -q -o ci.skip origin ensayo-ha 2>> ../ensayo.err; then r=ok; else r=FALLO; fi
    echo "$(date +%s) $(date +%T) $n $r" >> ../ensayo.log
    sleep 0.5
  done
}
escribir &
sleep 12; V=$(primario); date +%T; docker kill "$V"
wait
```

`docker kill` corta el proceso sin despedida, como un fallo de corriente.

**Verifica**: 80 líneas en el registro.

```bash
wc -l < ../ensayo.log; grep -c ok ../ensayo.log; grep -c FALLO ../ensayo.log
```

---

## Paso 3: Medir el corte

**Por qué**: es el número que irá a `docs/alta-disponibilidad.md`. El corte va del primer fallo al primer éxito posterior.

```bash
awk '$4=="FALLO" && !a {a=$1} $4=="ok" && a && !b {b=$1} END {print "corte:", (b ? b-a " s" : "sin recuperar")}' ../ensayo.log
cat ../ensayo.err; primario
```

**Verifica**: entre 5 y 20 segundos, y otro primario. En el laboratorio fueron 14 una vez y 7 otra. El error de los fallidos era:

```
send-pack: unexpected disconnect while reading sideband packet
fatal: the remote end hung up unexpectedly
```

> [!IMPORTANT]
> Si sale `sin recuperar`, el nodo murió **a mitad de una escritura** y ningún otro quedó al día. Pasó en uno de los tres ensayos del laboratorio. Arranca el nodo con `docker start "$V"`, espera a `fully available` y sigue: el `push` del paso 4 lleva los commits. Anota ese corte, porque es tan real como el otro (teoría 04).

---

## Paso 4: Contar

**Por qué**: es la promesa de la semana. Los `push` fallidos dejaron sus commits en tu clon, y el primer `push` bueno se los llevó todos.

```bash
git push -o ci.skip origin ensayo-ha
P=$(printf '%s' "<grupo>/app" | jq -sRr @uri)
glab api "projects/$P/repository/commits?ref_name=ensayo-ha&per_page=100" \
  | jq '[.[].title | select(startswith("chore: ensayo-ha ")) | ltrimstr("chore: ensayo-ha ") | tonumber] | unique | {hay: length, de: min, a: max}'
```

**Verifica**: `{"hay": 80, "de": 1, "a": 80}`. Ni un hueco.

Y pregunta al cluster en qué estado ha quedado:

```bash
pf dataloss
pf dataloss -partially-unavailable | grep -A8 "$RUTA"
```

El primero dice que todo está disponible. El segundo, que el nodo muerto va decenas de cambios por detrás. Las dos cosas son ciertas.

---

## Paso 5: El nodo vuelve

**Por qué**: el servicio lleva un rato funcionando, pero con dos copias. El incidente no ha terminado.

```bash
T=$(date +%s); docker start "$V"
until pf dataloss -partially-unavailable 2>/dev/null | grep -q 'fully available'; do sleep 2; done
echo "tres copias en $(( $(date +%s) - T )) s"; primario
```

**Verifica**: unos 20 a 60 segundos. El primario **no** vuelve a ser el de antes: no hay motivo para moverlo otra vez.

---

## Paso 6: El caso malo

**Por qué**: con un nodo caído todo va bien. Lo que hay que reconocer es la situación en la que el cluster se niega a servir, y saber que la salida es arrancar el nodo que falta.

Mata al primario y a otro. Queda uno, y sigue aceptando escrituras:

```bash
A=$(primario); B=$(printf 'gitaly-%s\n' 1 2 3 | grep -v "$A" | head -n 1); C=$(printf 'gitaly-%s\n' 1 2 3 | grep -vE "$A|$B")
docker kill "$A" "$B"; sleep 15
git commit -q --allow-empty -m "chore: ensayo-ha 81" && git push -o ci.skip origin ensayo-ha 2>&1 | tail -n 1
```

Ese commit está en **un solo disco**. Ahora muere ese disco, y vuelven los otros dos:

```bash
docker kill "$C"; docker start "$A" "$B"; sleep 60
pf dataloss
glab api "projects/$P/repository/files/README.md/raw?ref=main"
```

**Verifica**: `app` aparece como `(unavailable)`, con `$C` como única copia al día, y la API contesta `404` pese a haber dos nodos sanos.

> [!CAUTION]
> Aquí es donde alguien con prisa ejecuta `accept-dataloss`. Borraría el commit 81 para siempre, y el nodo que lo tiene está a un `docker start` de distancia. **No lo ejecutes.**

```bash
docker start "$C"
until pf dataloss -partially-unavailable 2>/dev/null | grep -q 'fully available'; do sleep 2; done; echo "todo al día"
glab api "projects/$P/repository/branches/ensayo-ha" | jq -r .commit.title
# chore: ensayo-ha 81
```

---

## Paso 7: La incidencia

**Por qué**: el formato de la Semana 22 también sirve cuando el sistema se recupera solo. Un incidente que nadie apunta se repite.

```bash
PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri)
glab api --method POST "projects/$PP/labels" -f name=alta-disponibilidad -f color="#554488" > /dev/null
I=$(glab api --method POST "projects/$PP/issues" -f issue_type=incident -f labels=alta-disponibilidad \
  -f title="Ensayo: cae el primario de app en el cluster de Gitaly" \
  -f description="Nodo, hora, segundos de corte, segundos hasta recuperar tres copias y qué notó quien empujaba." | jq .iid)
```

Sustituye la descripción por tus datos y ciérrala cuando el cluster esté entero:

```bash
glab api --method PUT "projects/$PP/issues/$I" -f state_event=close | jq '{iid, state}'
cd ../app && git worktree remove ../app-ensayo
```

**Verifica**: `"state": "closed"`. Deja la rama `ensayo-ha` en el servidor: la comprobación la lee.

---

## ✅ Resultado

- [ ] Los segundos de corte, medidos
- [ ] La rama `ensayo-ha` sin huecos
- [ ] Las tres copias otra vez al día
- [ ] Has visto un `(unavailable)` y lo has resuelto sin perder nada
- [ ] La incidencia cerrada, con tus cifras

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| Ningún `FALLO` en el registro | Mataste a un secundario | Repite desde el paso 2; `primario` justo antes |
| El nodo vuelve solo tras matarlo | Lo paraste con otra orden y actuó `restart` | `docker kill` |
| `GL-HOOK-ERR` en todos los `push` | Tu hook de la S07 exige firma y mensaje convencional en todas las ramas | `git config commit.gpgsign` tiene que dar `true` en el clon; no cambies el `chore:` del bucle |
| El bucle se queda parado en el primer commit | La clave de firma pide su frase | `ssh-add` antes de empezar (Semana 02) |
| Los fallos no terminan | No quedan copias al día | `pf dataloss`; arranca los tres nodos |
| `RUTA` vacía | Terminal nueva | Práctica 02, paso 4 |
| `branch 'ensayo-ha' already exists` | Segundo intento | `git worktree remove --force ../app-ensayo; git branch -D ensayo-ha; git push origin --delete ensayo-ha` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — Mover los repositorios](02-mover-los-repositorios.md) | [Práctica 04 — La base que decide](04-la-base-que-decide.md) |
