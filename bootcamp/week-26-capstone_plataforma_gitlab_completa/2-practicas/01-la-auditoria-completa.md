# Práctica 01 — La auditoría completa

> Ejecutas las comprobaciones de las 25 semanas de una vez. Lo que ha caído se arregla, se aplaza con fecha o se acepta por escrito.

**Duración estimada**: 55 min
**Prerrequisitos**: Semana 25 completada · Teoría [01](../1-teoria/01-auditar-lo-construido.md)

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 0 | La plataforma entera en marcha | — |
| 1 | El resultado de las 25 semanas | — |
| 2 | Cada ❌ clasificado | — |
| 3 | Lo que la API no ve, comprobado a mano | — |
| 4 | `docs/auditoria-v1.md` y sus issues | `auditoria-escrita`, `hallazgos-con-salida` |

---

## Paso 0: Todo en marcha

**Por qué**: un servicio parado se confunde con uno roto. Antes de preguntar, levanta lo que vas a preguntar.

```bash
cd /ruta/a/bc-gitlab
docker compose --profile base --profile ha up -d
k3d cluster start bootcamp

cat > ~/.bc-gitlab-s26 <<'EOF'
source ~/.bc-gitlab
G="${PROYECTO%%/*}"
export API="$GITLAB_URL/api/v4" H="PRIVATE-TOKEN: $GITLAB_TOKEN"
P="$G%2Fapp"; PA="$G%2Fci%2Fautomatizacion"; PP="$G%2Finfra%2Fplataforma"; GO="$G%2Finfra%2Fgitops"
export KUBECONFIG="$HOME/.config/k3d/kubeconfig-bootcamp.yaml"
EOF
chmod 600 ~/.bc-gitlab-s26
source ~/.bc-gitlab-s26
```

**Verifica**: `docker compose ps` sin ningún contenedor `unhealthy`, y `kubectl get nodes` con dos `Ready`. Lanza también el respaldo de la Semana 22: esta semana tocas varios proyectos.

---

## Paso 1: Las 25 semanas

**Por qué**: es lo más barato que tienes. Ya está escrito, solo lee y tarda un par de minutos.

```bash
mkdir -p ~/bc-s26/auditoria
for n in $(seq -w 1 25); do
  ./scripts/verificar-semana.sh "$n" > ~/bc-s26/auditoria/$n.txt 2>&1
done
tail -qn1 ~/bc-s26/auditoria/*.txt | nl
```

**Verifica**: 25 líneas como estas. No esperes verlas todas completas:

```text
    21	16 de 17 verificaciones superadas.
    22	13 de 15 verificaciones superadas.
    23	14 de 14 verificaciones superadas.
```

Y la lista de lo que hay que mirar:

```bash
grep -A1 '❌' ~/bc-s26/auditoria/*.txt | sed 's/.*auditoria\///'
```

---

## Paso 2: Clasificar

**Por qué**: un ❌ tiene cuatro explicaciones, y solo una pide arreglar algo (teoría 01, apartado 2).

Estas comprobaciones fallan **a propósito**, porque una semana posterior cambió la decisión. No las arregles:

| Semana | Comprobación | Quién la sustituye |
|:--:|---|---|
| 02 | Solo queda una rama | S08: `release/0.1` |
| 10 | El token y la clave de despliegue están en `app` | S14: las credenciales pasan a `infra/entornos` |
| 10 | El despliegue manual a producción es un job de `app` | S11 y S14: `app` lo dispara, `infra/entornos` lo ejecuta |
| 10 | Todas las variables de `app`, protegidas | S14: las de las review apps no lo están, porque corren en ramas sin proteger |
| 11 | Los programados no despliegan | S14: busca `deploy-staging` en `app`, que se mudó |
| 12 | El despliegue tiene su propio archivo | S14: lo mismo |

Puede que en tu plataforma haya alguna más. La prueba es siempre la misma: **si no puedes nombrar la semana que la sustituye, no está superada; ha caído.**

Para el resto, apunta en tus notas semana, comprobación y tipo: caída, sin entorno o nunca.

**Verifica**: ningún ❌ sin tipo.

---

## Paso 3: Lo que la API no ve

**Por qué**: hay estados que solo contesta quien los gestiona. Son cinco preguntas.

**¿Hay deriva?** El plan tiene que salir vacío. En `infra/terraform`, `Build → Pipeline schedules`, ejecuta la programación de cada noche. El job `deriva` acaba con `No changes`.

**¿Las tres copias son iguales?** Desde tu clon de `infra/plataforma`:

```bash
bash ha/estado.sh
```

**¿Quién entra?** El script de la Semana 03, contra la tabla de `docs/organizacion.md`. Alguien que ya no debería estar es un hallazgo.

**¿Se cerraron las acciones del postmortem?** En `infra/plataforma`, filtra los issues por `postmortem`. Una acción con la fecha pasada y sin cerrar es un hallazgo: la próxima avería será la misma.

**¿Qué tokens siguen vivos?** Has creado muchos para las prácticas:

```bash
source ~/.bc-gitlab-s26
curl -s -H "PRIVATE-TOKEN: ${GITLAB_ADMIN_TOKEN:-$GITLAB_TOKEN}" "$API/personal_access_tokens?state=active&per_page=100" \
  | jq -r '.[] | [.id, .name, .expires_at, .last_used_at] | @tsv'
```

Revoca todos los `flujo-sNN`: eran para una semana. De los demás, averigua antes quién los usa.

> [!WARNING]
> Revocar no tiene vuelta atrás. Comprueba el nombre y no toques el tuyo, el de la cuenta `terraform`, `auditor` ni `gobernanza-ci`: sin ellos se paran la deriva, la auditoría y las merge requests.

```bash
curl -s -o /dev/null -w '%{http_code}\n' --request DELETE \
  -H "PRIVATE-TOKEN: ${GITLAB_ADMIN_TOKEN:-$GITLAB_TOKEN}" "$API/personal_access_tokens/<id>"
```

**Verifica**: `204` por cada token revocado, y la lista otra vez sin ningún `flujo-`.

---

## Paso 4: El informe y los issues

**Por qué**: un hallazgo sin salida es una queja. Cada uno sale corregido, con plazo o aceptado.

En `infra/plataforma`, crea la etiqueta `auditoria-v1` y abre un issue por cada hallazgo **caído** o **nunca**, con esa etiqueta. Los que arregles hoy, ciérralos. A los demás, dueño y fecha.

Empieza por lo barato y grave: un respaldo viejo, una incidencia abierta, un pipeline de `main` en rojo.

En una rama `auditoria`, crea `docs/auditoria-v1.md` con estos títulos:

```markdown
# Auditoría previa a la v1.0.0

**Fecha**: <hoy> · **Hecha por**: <tú> · **Commit del bootcamp**: <git rev-parse --short HEAD>

## Resultado

| Semanas | Comprobaciones | Se cumplen | Caídas | Superadas | Sin entorno | Nunca |
|---|:--:|:--:|:--:|:--:|:--:|:--:|

## Hallazgos

| Semana | Qué | Desde cuándo | Salida | Issue |
|:--:|---|---|---|---|

## Riesgos aceptados

| Riesgo | Por qué se acepta | Quién | Se revisa |
|---|---|---|---|
```

«Desde cuándo» es la columna que más enseña: el tiempo que algo estuvo roto sin que nadie lo supiera. Si no lo sabes, escribe eso.

**Verifica**: la MR fusionada, y ningún issue abierto de la etiqueta sin dueño o sin fecha:

```bash
curl -s -H "$H" "$API/projects/$PP/issues?labels=auditoria-v1&per_page=100" \
  | jq -r '.[] | [.iid, .state, .due_date // "SIN FECHA", (.assignees[0].username // "SIN DUEÑO"), .title] | @tsv'
```

---

## ✅ Resultado esperado

- [ ] Las 25 semanas ejecutadas, y cada ❌ con su tipo
- [ ] Deriva, réplicas, accesos, acciones del postmortem y tokens revisados a mano
- [ ] `docs/auditoria-v1.md` en `main`
- [ ] Cada hallazgo, corregido, con plazo o aceptado

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| Todas las semanas dicen `Falta GITLAB_URL o GITLAB_TOKEN` | `~/.bc-gitlab` no existe o está incompleto | `./scripts/verificar-semana.sh --doctor` |
| Todo falla a la vez | El token ha caducado | Lo mismo |
| Fallan solo las de administración | Falta `GITLAB_ADMIN_TOKEN`, o el modo administrador exige el scope `admin_mode` | Semana 18, práctica 01 |
| `trivy` en rojo con `failed to download vulnerability DB` | Tu red tarda más de cinco minutos en bajar la base | Variable `TRIVY_TIMEOUT=30m` en el grupo, y reintenta. No es una vulnerabilidad, pero deja `main` en rojo |
| Un job falla al bajar una imagen de `dependency_proxy` | La cuenta que lanza el pipeline es administradora sin 2FA (Semana 20) | Activa su 2FA. No quites la exigencia |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 07 — El día después](../1-teoria/07-el-dia-despues.md) | [Práctica 02 — La v1.0.0](02-la-v1-0-0.md) |
