# Práctica 01 — El estado en GitLab

> Una cuenta de servicio, un proyecto nuevo y la política de la Semana 18 escrita como código. Al final, Terraform gobierna los ajustes de tu instancia y el estado vive en GitLab.

**Duración estimada**: 55 min
**Prerrequisitos**: Teorías [01](../1-teoria/01-de-la-orden-a-la-declaracion.md), [02](../1-teoria/02-el-provider-de-gitlab.md) y [03](../1-teoria/03-el-estado.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | La cuenta de servicio `terraform` y su token |
| 2 | `infra/terraform`, creado a mano por última vez |
| 3 | Terraform conectado a GitLab y al estado |
| 4 | Los ajustes de la instancia, declarados |
| 5 | El estado, visto por dentro |

---

## Paso 1: Una identidad para Terraform

**Por qué**: va a cambiar ajustes de la instancia, y eso exige administración. Con una cuenta propia, los registros distinguen lo que hizo Terraform de lo que hiciste tú, y puedes revocar su token sin quedarte fuera.

```bash
source ~/.bc-gitlab
G="${PROYECTO%%/*}"
glab api --method POST service_accounts -f name=Terraform -f username=terraform | jq '{id, username}'
SA=$(glab api "users?username=terraform" | jq '.[0].id')
glab api --method PUT "users/$SA" -f admin=true | jq '{username, is_admin}'
```

El token va directo a un archivo que solo lees tú. No aparece en pantalla, y `-j` lo guarda sin salto de línea final: con él, GitLab lo rechazaría como variable enmascarada en la práctica 03.

```bash
CADUCA=$(date -d '+90 days' +%F)
( umask 077
  glab api --method POST \
    "users/$SA/personal_access_tokens?name=infra-terraform&scopes%5B%5D=api&scopes%5B%5D=admin_mode&expires_at=$CADUCA" \
    | jq -rj .token > ~/.bc-gitlab-terraform )
```

> [!CAUTION]
> Ese archivo contiene la llave de toda la instancia. No lo copies a un repositorio, a una issue ni a un chat. Si se filtra, revócalo en **Admin → Users → Terraform**.

**Verifica**:

```bash
stat -c '%a' ~/.bc-gitlab-terraform; wc -l < ~/.bc-gitlab-terraform
# 600
# 0
```

---

## Paso 2: El último proyecto a mano

**Por qué**: Terraform necesita un sitio donde vivir y guardar su estado antes de poder crear nada. En la práctica 02 adoptará también este proyecto.

```bash
INFRA=$(glab api "groups/$G%2Finfra" | jq .id)
glab api --method POST projects -f name=terraform -f path=terraform \
  -f namespace_id="$INFRA" -f visibility=private | jq '{id, path_with_namespace}'
```

En tu carpeta de clones:

```bash
cd /ruta/a/tus/clones && mkdir terraform && cd terraform && git init -q -b main
git remote add origin "$GITLAB_URL/$G/infra/terraform.git"
cat > .gitignore <<'EOF'
.terraform/
*.tfstate
*.tfstate.*
*.tfplan
plan.json
EOF
```

`.gitignore` va primero. Un estado subido una vez sigue en el historial aunque lo borres.

---

## Paso 3: Conectar Terraform

**Por qué**: Terraform corre en un contenedor, como todo en este bootcamp. Las conexiones van por entorno para que el código no lleve ni direcciones ni secretos.

```bash
cat > terraform.tf <<'EOF'
terraform {
  required_version = "~> 1.17.2"

  required_providers {
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = "19.5.0"
    }
  }

  # Dirección, usuario y contraseña llegan por variables TF_HTTP_*: nunca por aquí.
  backend "http" {}
}

# La URL y el token llegan por GITLAB_BASE_URL y GITLAB_TOKEN.
provider "gitlab" {}
EOF

cat > variables.tf <<'EOF'
variable "grupo" {
  description = "Ruta del grupo raíz de la plataforma"
  type        = string
}
EOF
```

Guarda esta función: la usas toda la semana. Pásale el nombre de cada variable a `docker`, no su valor, para que el token no salga en la lista de procesos.

```bash
cat > ~/.bc-gitlab-s24 <<'EOF'
source ~/.bc-gitlab
G="${PROYECTO%%/*}"
I_TERRAFORM=hashicorp/terraform:1.17.2@sha256:6e9c1e647c31a960dc9b59e13272f9111d90010c10b717f77ffb324767660475
I_CONFTEST=openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
ESTADO="$GITLAB_URL/api/v4/projects/$G%2Finfra%2Fterraform/terraform/state/plataforma"
tf() {
  GITLAB_TOKEN="$(cat ~/.bc-gitlab-terraform)" GITLAB_BASE_URL="$GITLAB_URL/api/v4" TF_VAR_grupo="$G" \
  TF_HTTP_ADDRESS="$ESTADO" TF_HTTP_LOCK_ADDRESS="$ESTADO/lock" TF_HTTP_UNLOCK_ADDRESS="$ESTADO/lock" \
  TF_HTTP_LOCK_METHOD=POST TF_HTTP_UNLOCK_METHOD=DELETE \
  TF_HTTP_USERNAME=terraform TF_HTTP_PASSWORD="$(cat ~/.bc-gitlab-terraform)" \
  docker run --rm -u "$(id -u):$(id -g)" --network host -v "$PWD":/w -w /w -e HOME=/tmp \
    -e GITLAB_TOKEN -e GITLAB_BASE_URL -e TF_VAR_grupo \
    -e TF_HTTP_ADDRESS -e TF_HTTP_LOCK_ADDRESS -e TF_HTTP_UNLOCK_ADDRESS \
    -e TF_HTTP_LOCK_METHOD -e TF_HTTP_UNLOCK_METHOD -e TF_HTTP_USERNAME -e TF_HTTP_PASSWORD \
    "$I_TERRAFORM" "$@"
}
conftest() { docker run --rm -u "$(id -u)" -v "$PWD":/w -w /w --network none "$I_CONFTEST" "$@"; }
EOF
source ~/.bc-gitlab-s24
tf init
```

**Verifica**: `Terraform has been successfully initialized!`, y el archivo de bloqueo con la versión:

```bash
grep -A1 'gitlabhq/gitlab' .terraform.lock.hcl
```

---

## Paso 4: La política de la Semana 18, declarada

**Por qué**: `docs/endurecimiento.md` cuenta lo que decidiste. Este archivo lo mantiene. Guarda antes una foto: declarar lo que ya hay no debería cambiar nada.

```bash
( umask 077; glab api application/settings | jq -S . > ~/ajustes-antes-s24.json )
cat > ajustes.tf <<'EOF'
# La política de docs/endurecimiento.md (infra/plataforma, Semana 18), declarada.
# Solo se gobierna lo que está escrito aquí: el resto de ajustes sigue siendo manual.
resource "gitlab_application_settings" "instancia" {
  signup_enabled                           = false
  require_admin_approval_after_user_signup = true

  admin_mode                              = true
  require_admin_two_factor_authentication = true

  password_authentication_enabled_for_git                       = false
  disable_password_authentication_for_users_with_sso_identities = true

  restricted_visibility_levels = ["public"]
  default_project_visibility   = "private"
  default_group_visibility     = "private"

  deactivate_dormant_users        = true
  deactivate_dormant_users_period = 90
  allow_runner_registration_token = false

  throttle_authenticated_api_enabled   = true
  throttle_unauthenticated_api_enabled = true
  throttle_unauthenticated_web_enabled = true

  allow_local_requests_from_web_hooks_and_services = false
  allow_local_requests_from_system_hooks           = false
}
EOF
tf fmt && tf validate
tf plan -out=plan.tfplan
```

Compara cada línea con **tu** `docs/endurecimiento.md`. Si un valor no coincide, manda el documento: cambia el código. Cuando estés conforme:

```bash
tf apply plan.tfplan
```

**Verifica**: nada ha cambiado en la instancia, y Terraform está de acuerdo con ella.

```bash
glab api application/settings | jq -S . | diff ~/ajustes-antes-s24.json - && echo "sin cambios" && rm ~/ajustes-antes-s24.json
tf plan -detailed-exitcode > /dev/null; echo "código $?"
# sin cambios
# código 0
```

---

## Paso 5: El estado por dentro

**Por qué**: vas a confiarle toda la plataforma. Conviene haberlo visto una vez.

```bash
tf state list
tf state pull | jq '{version, terraform_version, serial, lineage}'
docker exec gitlab sh -c 'find /var/opt/gitlab/gitlab-rails/shared/terraform_state -name "*.tfstate" | head -n 1 | xargs head -c 48 | od -c | head -n 3'
```

`state pull` te lo da descifrado, porque pasas por la API. En el disco solo hay bytes sin sentido. Míralo también en **Operate → Terraform states** del proyecto: nombre, versión y quién la escribió.

Sube lo que tienes:

```bash
git add -A && git status --short
git commit -m "feat: ajustes de la instancia como código" && git push -u origin main
```

**Verifica**: en la lista no hay ningún `.tfplan` ni `.tfstate`, y sí está `.terraform.lock.hcl`.

---

## ✅ Resultado esperado

- [ ] La cuenta `terraform` con su token en un archivo `600`
- [ ] `infra/terraform` con `main` y sin estados en Git
- [ ] El estado `plataforma` visible en GitLab
- [ ] `tf plan` sin cambios, y los ajustes iguales que antes

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `Unable to authenticate. Unable to find GitLab token` | `GITLAB_TOKEN` vacío | `source ~/.bc-gitlab-s24` y revisa el archivo del paso 1 |
| `403` al aplicar los ajustes | Al token le falta `admin_mode` o la cuenta no es administradora | Repite el paso 1 |
| `tf init` no llega a `localhost` | Docker Desktop sin red de host | **Settings → Resources → Network → Enable host networking** |
| El plan quiere cambiar algo que no esperabas | Tu instancia y tu documento no coinciden | Averigua cuál tiene razón antes de aplicar |
| `Error acquiring the state lock` | Un `tf` anterior cortado con Ctrl+C | Práctica 04, paso 3 |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 07](../1-teoria/07-deriva-y-desastre.md) | [Práctica 02 — El módulo proyecto](02-el-modulo-proyecto.md) |
