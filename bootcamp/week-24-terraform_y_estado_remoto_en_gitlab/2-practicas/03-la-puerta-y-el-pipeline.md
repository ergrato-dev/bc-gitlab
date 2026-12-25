# Práctica 03 — La puerta y el pipeline

> El token pasa de tu disco al pipeline, con cerradura. Desde aquí ningún cambio llega a la instancia sin un plan que una política ha leído.

**Duración estimada**: 70 min
**Prerrequisitos**: Práctica 02 · Teorías [05](../1-teoria/05-el-plan-como-puerta.md) y [06](../1-teoria/06-aplicar-desde-el-pipeline.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | `GITLAB_TOKEN`, protegida y enmascarada |
| 2 | La política, con sus pruebas |
| 3 | El pipeline, en una MR desde `tf/pipeline` |
| 4 | El primer cambio aplicado desde `main` |
| 5 | Un borrado que la puerta para |
| 6 | Una rama cualquiera, sin token |

---

## Paso 1: El token, con cerradura

**Por qué**: es la llave de la instancia. Protegida, solo la reciben los pipelines de `main` y de `tf/*`, donde solo empuja o fusiona un Maintainer.

```bash
source ~/.bc-gitlab-s24
glab variable set GITLAB_TOKEN -R "$G/infra/terraform" --protected --masked --raw < ~/.bc-gitlab-terraform
```

**Verifica**, sin mostrar el valor:

```bash
glab api "projects/$G%2Finfra%2Fterraform/variables/GITLAB_TOKEN" | jq '{key, protected, masked}'
glab api "projects/$G%2Finfra%2Fterraform" | jq .protect_merge_request_pipelines
```

`protected` y `masked` en `true`. Lo último también es `true`: es el ajuste que entrega variables protegidas a las MR entre ramas protegidas.

---

## Paso 2: La política

**Por qué**: cinco cosas que no se hacen por accidente, y una lista de ajustes que no se relaja con un merge.

```bash
cd /ruta/a/tus/clones/terraform && git switch -c tf/pipeline
mkdir -p politicas

cat > politicas/plan.rego <<'EOF'
# Qué no puede aplicar infra/terraform (Semana 24).
# La entrada es el plan en JSON: terraform show -json plan.tfplan
package plan

borra(r) if "delete" in r.change.actions

exento(direccion) if {
	some e in data.excepciones
	e.recurso == direccion
	time.now_ns() < time.parse_ns("2006-01-02", e.caduca)
}

# Reemplazar también es borrar: sus acciones son ["delete", "create"].
deny contains msg if {
	some r in input.resource_changes
	r.type in {"gitlab_project", "gitlab_group"}
	borra(r)
	not exento(r.address)
	msg := sprintf("%s se borraría, con su repositorio y sus incidencias", [r.address])
}

# Sin su protección, main queda abierta; sin sus ajustes, la instancia deja de vigilarse.
deny contains msg if {
	some r in input.resource_changes
	r.type in {"gitlab_branch_protection", "gitlab_application_settings"}
	r.change.actions == ["delete"]
	not exento(r.address)
	msg := sprintf("%s dejaría de proteger la plataforma", [r.address])
}

deny contains msg if {
	some r in input.resource_changes
	r.type in {"gitlab_project", "gitlab_group"}
	r.change.after.visibility_level == "public"
	msg := sprintf("%s sería público", [r.address])
}

deny contains msg if {
	some r in input.resource_changes
	r.type == "gitlab_branch_protection"
	r.change.after.allow_force_push
	msg := sprintf("%s admitiría force push", [r.address])
}

deny contains msg if {
	some r in input.resource_changes
	r.type == "gitlab_branch_protection"
	r.change.after.branch == "main"
	r.change.after.push_access_level != "no one"
	msg := sprintf("%s admitiría push directo a main", [r.address])
}

# Los ajustes de la instancia que nadie relaja con un merge.
obligatorios := {
	"signup_enabled": false,
	"admin_mode": true,
	"require_admin_two_factor_authentication": true,
	"allow_runner_registration_token": false,
}

deny contains msg if {
	some r in input.resource_changes
	r.type == "gitlab_application_settings"
	some ajuste, valor in obligatorios
	object.get(r.change.after, ajuste, null) != valor
	msg := sprintf("%s: %s tiene que ser %v", [r.address, ajuste, valor])
}
EOF

cat > politicas/plan_test.rego <<'EOF'
package plan

cambio(tipo, acciones, despues) := {"resource_changes": [{
	"address": "recurso.x",
	"type": tipo,
	"change": {"actions": acciones, "after": despues},
}]}

test_crear_privado_pasa if {
	count(deny) == 0 with input as cambio("gitlab_project", ["create"], {"visibility_level": "private"})
		with data.excepciones as []
}

test_publico_falla if {
	count(deny) == 1 with input as cambio("gitlab_project", ["create"], {"visibility_level": "public"})
		with data.excepciones as []
}

test_borrar_falla if {
	count(deny) == 1 with input as cambio("gitlab_project", ["delete"], null)
		with data.excepciones as []
}

test_reemplazar_falla if {
	count(deny) == 1 with input as cambio("gitlab_project", ["delete", "create"], {"visibility_level": "private"})
		with data.excepciones as []
}

test_quitar_proteccion_falla if {
	count(deny) == 1 with input as cambio("gitlab_branch_protection", ["delete"], null)
		with data.excepciones as []
}

test_quitar_ajustes_falla if {
	count(deny) == 1 with input as cambio("gitlab_application_settings", ["delete"], null)
		with data.excepciones as []
}

test_borrar_con_excepcion_pasa if {
	count(deny) == 0 with input as cambio("gitlab_project", ["delete"], null)
		with data.excepciones as [{"recurso": "recurso.x", "caduca": "2099-01-01"}]
}

test_excepcion_caducada_no_vale if {
	count(deny) == 1 with input as cambio("gitlab_project", ["delete"], null)
		with data.excepciones as [{"recurso": "recurso.x", "caduca": "2020-01-01"}]
}

test_push_a_main_falla if {
	count(deny) == 1 with input as cambio("gitlab_branch_protection", ["update"], {"branch": "main", "push_access_level": "maintainer", "allow_force_push": false})
		with data.excepciones as []
}

test_ajustes_sin_declarar_fallan if {
	count(deny) == 4 with input as cambio("gitlab_application_settings", ["update"], {})
		with data.excepciones as []
}
EOF

cat > politicas/excepciones.yaml <<'EOF'
# Excepciones a politicas/plan.rego: solo borrados. Cada una con motivo, dueño y caducidad:
#   - recurso: <dirección en el plan, por ejemplo module.proyecto["x"].gitlab_project.este>
#     motivo: "<por qué, y el issue que lo sigue>"
#     dueno: "@<usuario>"
#     caduca: "AAAA-MM-DD"
excepciones: []
EOF
conftest verify --policy politicas
```

```text
10 tests, 10 passed, 0 warnings, 0 failures, 0 exceptions, 0 skipped
```

Pruébala contra tu plataforma de verdad:

```bash
tf plan -out=plan.tfplan > /dev/null && tf show -json plan.tfplan > plan.json
conftest test plan.json --namespace plan --policy politicas --data politicas/excepciones.yaml
```

`6 passed`: las seis reglas, sobre todo lo que gobiernas y no solo sobre lo que cambia.

Añade el dueño:

```bash
YO=$(glab api user | jq -r .username)
printf '/politicas/ @%s\n/CODEOWNERS @%s\n' "$YO" "$YO" > CODEOWNERS
```

---

## Paso 3: El pipeline

**Por qué**: cada job existe para que el siguiente pueda fiarse. Léelo entero antes de subirlo: decide quién manda en tu instancia.

```bash
cat > .gitlab-ci.yml <<'EOF'
# La plataforma como código (Semana 24).
workflow:
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH

stages: [validar, planificar, politicas, aplicar]

variables:
  TF_IN_AUTOMATION: "true"
  TF_INPUT: "false"
  TF_PLUGIN_CACHE_DIR: $CI_PROJECT_DIR/.terraform-cache
  TF_VAR_grupo: $CI_PROJECT_ROOT_NAMESPACE
  GITLAB_BASE_URL: $CI_API_V4_URL
  # El estado, en este mismo proyecto. Se lee y se bloquea con el token del job.
  TF_HTTP_ADDRESS: $CI_API_V4_URL/projects/$CI_PROJECT_ID/terraform/state/plataforma
  TF_HTTP_LOCK_ADDRESS: $TF_HTTP_ADDRESS/lock
  TF_HTTP_UNLOCK_ADDRESS: $TF_HTTP_ADDRESS/lock
  TF_HTTP_LOCK_METHOD: POST
  TF_HTTP_UNLOCK_METHOD: DELETE
  TF_HTTP_USERNAME: gitlab-ci-token
  TF_HTTP_PASSWORD: $CI_JOB_TOKEN

.terraform:
  image:
    name: hashicorp/terraform:1.17.2@sha256:6e9c1e647c31a960dc9b59e13272f9111d90010c10b717f77ffb324767660475
    entrypoint: [""]
  cache:
    key:
      files: [.terraform.lock.hcl]
    paths: [.terraform-cache/]
  before_script:
    - mkdir -p "$TF_PLUGIN_CACHE_DIR"

.conftest:
  image:
    name: openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
    entrypoint: [""]

validar:
  extends: .terraform
  stage: validar
  rules:
    - if: $CI_PIPELINE_SOURCE != "schedule"
  script:
    - terraform fmt -check -recursive -diff
    - terraform init -backend=false -lockfile=readonly
    - terraform validate

probar-politicas:
  extends: .conftest
  stage: validar
  rules:
    - if: $CI_PIPELINE_SOURCE != "schedule"
  script:
    - conftest verify --policy politicas

planificar:
  extends: .terraform
  stage: planificar
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
      when: never
    - if: $CI_MERGE_REQUEST_SOURCE_BRANCH_NAME =~ /^tf\//
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  resource_group: estado-plataforma
  script:
    - terraform init -lockfile=readonly
    - terraform plan -lock-timeout=60s -out=plan.tfplan
    - terraform show -json plan.tfplan > plan.json
    # "Plan: 1 to import, 2 to add, 0 to change, 0 to destroy." para el widget del merge request
    - |
      n() { terraform show -no-color plan.tfplan | sed -n "s/^Plan:.* \([0-9]*\) to $1.*/\1/p"; }
      A=$(n add) C=$(n change) D=$(n destroy)
      echo "{\"create\":${A:-0},\"update\":${C:-0},\"delete\":${D:-0}}" > resumen.json
      cat resumen.json
  artifacts:
    access: maintainer
    expire_in: 1 week
    paths: [plan.tfplan, plan.json]
    reports:
      terraform: resumen.json

politicas:
  extends: .conftest
  stage: politicas
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
      when: never
    - if: $CI_MERGE_REQUEST_SOURCE_BRANCH_NAME =~ /^tf\//
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  needs: [planificar]
  script:
    - conftest test plan.json --namespace plan --policy politicas --data politicas/excepciones.yaml

aplicar:
  extends: .terraform
  stage: aplicar
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
      when: never
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: manual
      allow_failure: false
  needs: [planificar, politicas]
  resource_group: estado-plataforma
  environment:
    name: plataforma
  script:
    - terraform init -lockfile=readonly
    - terraform apply plan.tfplan

deriva:
  extends: .terraform
  stage: planificar
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
  script:
    - terraform init -lockfile=readonly
    # 0: nada que cambiar. 2: alguien ha tocado la instancia fuera de aquí, y el job falla.
    - terraform plan -lock=false -detailed-exitcode
EOF
git add -A && git status --short
git commit -m "ci: plan, política y aplicación desde el pipeline"
git push -u origin tf/pipeline -o merge_request.create -o merge_request.target=main
```

En `git status` tienen que aparecer también `proyectos.tf` (el `gitops` de la práctica 02), y ningún `plan.json`.

| Detalle | Por qué está |
|---|---|
| `TF_HTTP_*` como variables | El plan guardado no arrastra una contraseña caducada |
| `-lockfile=readonly` | El pipeline no cambia de *provider* por su cuenta |
| `resource_group` en `planificar` y `aplicar` | Uno cada vez sobre el mismo estado |
| `access: maintainer` | El plan lleva valores del estado |
| `allow_failure: false` en el job manual | El pipeline queda en espera, y no en verde, hasta que decides |

**Verifica**: en la MR, cuatro jobs en verde: `validar`, `probar-politicas`, `planificar` y `politicas`. El log de `planificar` dice `No changes`.

---

## Paso 4: Fusionar y aplicar

**Por qué**: el plan de la MR era un anuncio. El que se aplica se calcula en `main`, y pasa otra vez por la política.

1. Fusiona la MR desde su página.
2. Abre **Build → Pipelines**: el de `main` se para en `aplicar`, esperando.
3. Lee el log de `planificar` y pulsa ▶ en `aplicar`.

```text
Apply complete! Resources: 0 added, 0 changed, 0 destroyed.
```

Cero cambios, y es lo correcto: ya lo habías aplicado en local. Has cambiado el camino, no el destino. Mira **Operate → Environments → plataforma**: ahí queda qué commit está aplicado.

Desde ahora no uses `tf apply` en local. `tf plan`, cuando quieras.

---

## Paso 5: Que pare algo

**Por qué**: una puerta que nunca se ha cerrado no está probada. Haz lo que haría alguien con prisa.

```bash
git switch main && git pull && git switch -c tf/limpieza
```

Borra el bloque `plataforma = { … }` de `proyectos.tf` y quita `"plataforma"` de la lista de `importar.tf`. Son unas pocas líneas rojas, con aspecto inocente.

```bash
git commit -am "chore: quitar un proyecto que sobra"
git push -u origin tf/limpieza -o merge_request.create -o merge_request.target=main
```

En la MR, `planificar` termina en verde con `3 to destroy`. `politicas` no:

```text
FAIL - plan.json - plan - module.proyecto["plataforma"].gitlab_branch_protection.main dejaría de proteger la plataforma
FAIL - plan.json - plan - module.proyecto["plataforma"].gitlab_project.este se borraría, con su repositorio y sus incidencias

6 tests, 4 passed, 0 warnings, 2 failures, 0 exceptions
```

Y GitLab no deja fusionar, porque el módulo exige pipeline en verde. Cierra la MR **sin fusionarla** y vuelve:

```bash
glab mr close tf/limpieza -R "$G/infra/terraform"
git switch main && git branch -D tf/limpieza
glab api --method DELETE "projects/$G%2Finfra%2Fterraform/repository/branches/tf%2Flimpieza"
```

La rama se borra por API porque está protegida: con `git push --delete` GitLab lo rechaza.

---

## Paso 6: Una rama sin llave

**Por qué**: es la otra mitad de la seguridad. Comprueba que quien no puede empujar a `tf/*` no llega al token.

```bash
git switch -c mejora/comentario
echo "# Se pasa como TF_VAR_grupo" >> variables.tf
git commit -am "docs: de dónde sale grupo"
git push -u origin mejora/comentario -o merge_request.create -o merge_request.target=main
```

**Verifica**: el pipeline de esa MR tiene **dos** jobs, `validar` y `probar-politicas`. No hay plan. Y si alguien le quitase la regla a `planificar` en esa rama, el job arrancaría con `GITLAB_TOKEN` vacío y fallaría con `Unable to authenticate`.

Fusiónala o ciérrala, como prefieras. Si la fusionas, `main` hace su propio plan.

---

## ✅ Resultado esperado

- [ ] `GITLAB_TOKEN` protegida y enmascarada
- [ ] Diez pruebas de política en verde
- [ ] `aplicar` ejecutado en `main`
- [ ] Un `politicas` en rojo por un borrado, sin fusionar
- [ ] Una MR fuera de `tf/*` sin plan

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `value is invalid` al crear la variable | El archivo del token acaba en salto de línea | `( umask 077; tr -d '\n' < ~/.bc-gitlab-terraform > ~/.bc-gitlab-terraform.n ) && mv ~/.bc-gitlab-terraform.n ~/.bc-gitlab-terraform` |
| `Unable to authenticate` en `planificar` de una rama `tf/*` | La rama no está protegida, o la variable no existe | Práctica 02, paso 4; paso 1 de esta |
| `Saved plan is stale` al aplicar | El estado cambió después del plan | Lanza un pipeline nuevo en `main` |
| `Provider dependency changes detected` | El archivo de bloqueo no está al día | `tf init` en local y sube `.terraform.lock.hcl` |
| `Configuration for import target does not exist` | Quitaste el proyecto del mapa, pero no de `importar.tf` | Quítalo de los dos |
| `terraform fmt` falla en `validar` | Formato | `tf fmt -recursive` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — El módulo proyecto](02-el-modulo-proyecto.md) | [Práctica 04 — Deriva y estado](04-deriva-y-estado.md) |
