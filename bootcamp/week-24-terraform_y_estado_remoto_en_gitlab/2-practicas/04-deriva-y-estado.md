# Práctica 04 — Deriva y estado

> Alguien toca un ajuste a mano y lo descubres sin mirar. Un bloqueo se queda huérfano. Y pierdes el estado, en un ensayo, antes de perderlo de verdad.

**Duración estimada**: 45 min
**Prerrequisitos**: Práctica 03 · Teoría [07](../1-teoria/07-deriva-y-desastre.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | El pipeline programado de cada noche |
| 2 | Una deriva detectada y corregida |
| 3 | Un bloqueo huérfano, retirado |
| 4 | El estado, perdido y recuperado en un ensayo |
| 5 | El estado, dentro del respaldo |

---

## Paso 1: Buscarla cada noche

**Por qué**: el job `deriva` ya está en `.gitlab-ci.yml`, y solo existe en pipelines programados. Falta el programa.

```bash
source ~/.bc-gitlab-s24
cd /ruta/a/tus/clones/terraform && git switch main && git pull
P="projects/$G%2Finfra%2Fterraform"
PROG=$(glab api --method POST "$P/pipeline_schedules" -f description="Deriva de cada noche" \
  -f ref=refs/heads/main -f cron="30 3 * * *" -f cron_timezone="America/Bogota" | jq .id)
echo "$PROG"
```

---

## Paso 2: Provocar una deriva

**Por qué**: quieres saber qué se ve, cuánto tarda y qué haces después. Desactiva por API un ajuste que declaraste:

```bash
glab api --method PUT "application/settings?deactivate_dormant_users=false" | jq .deactivate_dormant_users
glab api --method POST "$P/pipeline_schedules/$PROG/play"
```

`deriva` falla:

```text
  ~ resource "gitlab_application_settings" "instancia" {
      ~ deactivate_dormant_users = false -> true
Plan: 0 to add, 1 to change, 0 to destroy.
ERROR: Job failed: exit code 2
```

El código 2 es "hay diferencias", no un error de Terraform. Antes de corregir, contesta: ¿quién lo cambió? En la Semana 18 viste que `api_json.log` registra cada cambio hecho por API. Si se hizo por la web, está en `production_json.log`:

```bash
docker exec gitlab grep '"path":"/api/v4/application/settings"' /var/log/gitlab/gitlab-rails/api_json.log \
  | jq -c 'select(.method == "PUT") | {time, username}' | tail -n 3
```

Esta vez has sido tú, y no había motivo. Corrige por el camino normal: **Build → Pipelines → New pipeline** en `main`, lee el plan, ▶ en `aplicar`.

**Verifica**: vuelve a lanzar el programa.

```bash
glab api --method POST "$P/pipeline_schedules/$PROG/play"
glab api application/settings | jq .deactivate_dormant_users
# true
```

`deriva` en verde, con `No changes`.

> [!NOTE]
> Cambia ahora a mano algo que **no** esté en `ajustes.tf`, como `user_oauth_applications`, y repite. `deriva` sigue en verde: Terraform no vigila lo que no declaras. Déjalo como estaba.

---

## Paso 3: Un bloqueo huérfano

**Por qué**: un job que muere a mitad de un `apply` deja el estado cerrado. Reprodúcelo pidiendo el bloqueo y sin devolverlo:

```bash
echo '{"ID":"11111111-2222-3333-4444-555555555555","Operation":"OperationTypeApply","Info":"","Who":"yo","Version":"1.17.2","Created":"2026-12-24T10:00:00Z","Path":""}' \
  | glab api --method POST "$P/terraform/state/plataforma/lock" --header "Content-Type: application/json" --input -
tf plan -lock-timeout=5s
```

```text
Error message: HTTP remote state already locked:
ID=11111111-2222-3333-4444-555555555555
```

Antes de forzarlo, la pregunta obligada: ¿hay alguien aplicando?

```bash
glab api "$P/jobs?scope%5B%5D=running" | jq -r '.[].name'
tf force-unlock -force 11111111-2222-3333-4444-555555555555
```

**Verifica**: `tf plan` vuelve a funcionar.

---

## Paso 4: Perder el estado, en un ensayo

**Por qué**: la primera vez que lo pierdas no debería ser la primera vez que lo recuperas. Trabajas con otro nombre de estado, `ensayo`, y en otra carpeta: el de verdad no se toca.

```bash
mkdir -m 700 ~/bc-s24-ensayo && git archive main | tar x -C ~/bc-s24-ensayo
( umask 077; tf state pull > ~/bc-s24-ensayo/copia.json )
cd ~/bc-s24-ensayo
REAL="$ESTADO"; ESTADO="${REAL%plataforma}ensayo"; echo "$ESTADO"
tf init > /dev/null && tf plan | grep '^Plan'
```

```text
Plan: 2 to import, 10 to add, 0 to change, 0 to destroy.
```

Los números dependen de cuántos proyectos gobiernas. Es lo que verías tras perder el estado: Terraform reconoce lo que tiene `import` y cree que falta todo lo demás. **No lo apliques.** Devuélvele la memoria:

```bash
tf state push copia.json
tf plan | grep -E '^Plan|No changes'
```

```text
No changes. Your infrastructure matches the configuration.
```

En un caso real, la copia no la tendrías tú: la tiene GitLab. Mira una versión anterior del estado de verdad:

```bash
glab api "$P/terraform/state/plataforma/versions/2" | jq '{serial, recursos: (.resources | length)}'
```

Recoge. La copia puede llevar secretos, así que no se queda en tu disco:

```bash
glab api --method DELETE "$P/terraform/state/ensayo"
ESTADO="$REAL"; cd /ruta/a/tus/clones/terraform && rm -rf ~/bc-s24-ensayo
tf plan | grep -E '^Plan|No changes'
```

---

## Paso 5: Dentro del respaldo

**Por qué**: el estado ya es parte de lo que hay que poder recuperar. `gitlab-backup` lo incluye; compruébalo en el tuyo en lugar de creértelo.

```bash
~/.local/bin/bc-respaldar
R=$(ls -d ~/bc-respaldo/[0-9]* | tail -n 1)
T=$(ls "$R"/*_gitlab_backup.tar); tar xOf "$T" terraform_state.tar.gz | tar tz | grep -c '\.tfstate$'
```

Un número mayor que cero: un archivo por versión. Van cifrados con una clave que sale de `gitlab-secrets.json`, el del sobre de la Semana 22.

---

## ✅ Resultado esperado

- [ ] Un pipeline programado y activo
- [ ] `deriva` en rojo una vez, y la última en verde
- [ ] El estado `plataforma` sin bloqueo
- [ ] El estado `ensayo` borrado, y ninguna copia en tu disco
- [ ] `terraform_state.tar.gz` localizado en el respaldo

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `deriva` falla con código 1 | Es un error, no una deriva | Lee el log: token caducado o GitLab reiniciando |
| El pipeline programado no tiene jobs | La rama del programa no es `main` | Corrígela en **Build → Pipeline schedules** |
| `deriva` en verde justo tras el cambio | GitLab guarda los ajustes en caché cerca de un minuto | Espera y repite |
| `state push` dice que el `lineage` no coincide | Estás empujando sobre un estado que no está vacío | Comprueba que `$ESTADO` acaba en `ensayo` |
| Aplicaste en el ensayo sin querer | Terraform intentó crear lo que ya existía | Falla con `already been taken` en casi todo; revisa la instancia con `tf plan` sobre el estado real |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — La puerta y el pipeline](03-la-puerta-y-el-pipeline.md) | [Proyecto de la semana](../3-proyecto/README.md) |
