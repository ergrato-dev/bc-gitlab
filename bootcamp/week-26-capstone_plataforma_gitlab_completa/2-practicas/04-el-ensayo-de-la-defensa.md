# Práctica 04 — El ensayo de la defensa

> Cinco afirmaciones, sus pruebas y sus límites. Dos se demuestran en directo, con cronómetro.

**Duración estimada**: 50 min
**Prerrequisitos**: Práctica 03 · Teoría [06](../1-teoria/06-defender-una-decision.md)

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | `docs/defensa.md` con cinco afirmaciones | `defensa-escrita` |
| 2 | Demo 1: muere un nodo | — |
| 3 | Demo 2: una imagen que no es tuya | — |
| 4 | Los quince minutos, cronometrados | `ensayo-registrado` |

---

## Paso 1: Cinco afirmaciones

**Por qué**: escribirlas te obliga a encontrar la prueba. Si no la encuentras, no es una afirmación: es un deseo.

En `infra/plataforma`, en una rama `defensa`, crea `docs/defensa.md`:

```markdown
# Defensa de la plataforma

## Afirmaciones

| Afirmación | Prueba | Límite |
|---|---|---|
| Nada llega a main sin revisión | [Regla de main](…) y [una MR rechazada](…) | Un administrador puede quitar la regla; el auditor lo ve esa noche |
| … | … | … |

## Demostraciones

| Qué hago | Qué se ve | Cuánto tarda | Plan B |
|---|---|:--:|---|

## Números

| Qué | Valor | Cómo se midió |
|---|---|---|

## Lo que no tiene

## Ensayos

| Fecha | Duración | Qué falló |
|---|:--:|---|
```

Elige las cinco entre estas seis áreas, y no más de una por área: gobierno, entrega, cadena de suministro, recuperación, disponibilidad y coste.

**Verifica**: abre cada enlace de la columna «Prueba» con la sesión de tu revisor, no con la tuya. Un enlace que solo abres tú no prueba nada a nadie.

---

## Paso 2: Demo 1, muere un nodo

**Por qué**: dura un minuto, se ve y se arregla sola. Es el ensayo de la Semana 23, ahora con público.

Son las funciones de la [Semana 23](../../week-23-alta_disponibilidad_con_praefect_y_postgresql/2-practicas/03-matar-un-nodo.md). En un clon de `app`:

```bash
source ~/.bc-gitlab-s26
pf() { docker exec -u git praefect /opt/gitlab/embedded/bin/praefect -config /var/opt/gitlab/praefect/config.toml "$@"; }
ID=$(curl -s -H "$H" "$API/projects/$P" | jq .id)
RUTA="$(docker exec gitlab gitlab-psql -d gitlabhq_production -Atc "select disk_path from project_repositories where project_id = $ID").git"
primario() { pf metadata -virtual-storage cluster -relative-path "$RUTA" | awk -F'"' '/^Primary/{print $2}'; }
```

> [!WARNING]
> Con el respaldo de hoy hecho. Solo `docker kill` y `docker start` sobre un `gitaly-N`, nunca `down -v`.

```bash
git switch -c demo-ha
V=$(primario); echo "primario: $V"
docker kill "$V"; T=$(date +%s)
for i in $(seq 1 60); do
  git commit -q --allow-empty -m "chore: demo de alta disponibilidad" && git push -q origin demo-ha 2>/dev/null && break
  sleep 1
done
echo "escribiendo otra vez en $(( $(date +%s) - T )) s; primario: $(primario)"
docker start "$V"
```

**Verifica**: entre 5 y 20 segundos, y otro primario. Si pasa de un minuto, el bucle se rinde y el nodo arranca igual: mira `git push` sin el `2>/dev/null`. Guarda la salida: es tu plan B. Al acabar, `bash ha/estado.sh` con las tres copias al día y la rama `demo-ha` borrada.

El límite, dicho por ti: las tres copias están en el mismo disco.

---

## Paso 3: Demo 2, una imagen que no es tuya

**Por qué**: todo el mundo dice que firma sus imágenes. Pocos enseñan qué pasa con una sin firmar.

```bash
source ~/.bc-gitlab-s20; source ~/.bc-gitlab-s26
cosign() { docker run --rm -u "$(id -u)" -e HOME=/w -e DOCKER_CONFIG=/w/docker -v ~/bc-s20:/w -w /w --network host "$I_COSIGN" "$@"; }
R=$(curl -s -H "$H" "$API/projects/$P/registry/repositories?per_page=100" \
  | jq --arg p "$PROYECTO" '.[] | select(.path == $p) | .id')
D=$(curl -s -H "$H" "$API/projects/$P/registry/repositories/$R/tags/1.0.0" | jq -r .digest); echo "$D"
verificar() { cosign verify --key v1.pub --insecure-ignore-tlog=true --allow-http-registry "$1" > /dev/null 2>&1 \
  && echo "firmada por mi pipeline" || echo "RECHAZADA"; }

verificar "localhost:5050/$PROYECTO@$D"

printf 'FROM localhost:5050/%s@%s\nLABEL intruso=si\n' "$PROYECTO" "$D" | docker build -q --provenance=false -t "localhost:5050/$PROYECTO:demo" - \
  && docker push -q "localhost:5050/$PROYECTO:demo" \
  && verificar "localhost:5050/$PROYECTO:demo"
```

**Verifica**:

```text
firmada por mi pipeline
RECHAZADA
```

Es la misma imagen con una línea de metadatos más, y está en tu propio registry. Comprueba que el `push` ha ido bien antes de creerte el `RECHAZADA`: una imagen que no existe también se rechaza. Borra `demo` al terminar:

```bash
curl -s -o /dev/null -w '%{http_code}\n' --request DELETE -H "$H" "$API/projects/$P/registry/repositories/$R/tags/demo"
# 200
```

El límite: la puerta está en `infra/entornos`. El clúster no comprueba la firma al bajar la imagen, porque eso pide un controlador de admisión que no has montado (Semana 25).

¿Prefieres otra? Valen las que ya has ensayado, si caben en un minuto: `run estado` por ChatOps (Semana 17) o el plan de Terraform que paró la política (Semana 24).

---

## Paso 4: Quince minutos

**Por qué**: el primer ensayo siempre dura veinticinco. Mejor saberlo hoy.

| Minutos | Qué |
|:--:|---|
| 0–2 | Qué es la plataforma y para quién. La portada del sitio, con el estado de hoy |
| 2–8 | Las cinco afirmaciones, con su límite. En la de disponibilidad, la decisión de `docs/alta-disponibilidad.md`: por qué compensa, o por qué no |
| 8–12 | Las dos demos |
| 12–15 | Lo que no tiene, y qué harías después |

Grábate, o hazlo delante de alguien. Al terminar, apunta la fecha, la duración y **qué falló** en `## Ensayos`. Una fila sin fallos es una fila que no miraste.

Después, contesta en voz alta y sin leer:

1. ¿Qué pasa si esta máquina se quema ahora mismo? ¿Cuánto pierdes?
2. ¿Quién puede saltarse todas tus reglas, y quién se entera?
3. ¿Qué quitarías de todo esto en un equipo de tres personas?
4. ¿Qué parte no sabrías volver a montar sin mirar?
5. ¿Qué hizo la IA y qué hiciste tú?

**Verifica**: menos de quince minutos, o una lista de lo que vas a recortar. Fusiona la MR.

---

## ✅ Resultado esperado

- [ ] Cinco afirmaciones, cada una con prueba y límite
- [ ] Dos demos ensayadas, con su plan B
- [ ] Un ensayo registrado con duración y fallos
- [ ] La plataforma como estaba: tres copias al día, sin `demo` ni `demo-ha`

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| La demo 1 no corta nada | Mataste a un secundario | Usa `primario` justo antes |
| La demo 1 no vuelve | El nodo murió a mitad de una escritura (Semana 23) | `docker start` del nodo. Cuéntalo: es un límite real |
| `docker push` rechazado | La sesión del registry ha caducado, o tu regla protege esa etiqueta | `docker login localhost:5050`, o cambia `demo` por otro nombre |
| Las dos salen `RECHAZADA` | No encuentra la clave o no hay sesión | Quita `2>&1` y lee el error |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — El auditor y el sitio](03-el-auditor-y-el-sitio.md) | [Proyecto final](../3-proyecto/README.md) |
