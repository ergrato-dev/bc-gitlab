# Práctica 02 — El módulo `proyecto`

> Escribes una vez cómo es un proyecto de tu plataforma. Adoptas dos que ya existen y creas el que necesitarás la semana que viene.

**Duración estimada**: 55 min
**Prerrequisitos**: Práctica 01 · Teoría [04](../1-teoria/04-un-modulo-propio.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | `modules/proyecto` |
| 2 | La lista de proyectos, y los bloques `import` |
| 3 | El código en `main`, antes de cerrarla |
| 4 | `infra/plataforma` e `infra/terraform`, adoptados |
| 5 | `infra/gitops`, creado por Terraform |

---

## Paso 1: El módulo

**Por qué**: lo que no es variable es una decisión de la plataforma. Aquí nadie empuja a `main`, y eso no se puede pedir de otra forma.

```bash
source ~/.bc-gitlab-s24
cd /ruta/a/tus/clones/terraform && mkdir -p modules/proyecto

cat > modules/proyecto/variables.tf <<'EOF'
variable "nombre" {
  description = "Nombre y ruta del proyecto"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.nombre))
    error_message = "Minúsculas, números y guiones, empezando por letra."
  }
}

variable "descripcion" {
  description = "Para qué existe el proyecto"
  type        = string

  validation {
    condition     = length(var.descripcion) >= 15
    error_message = "La descripción tiene que decir para qué existe el proyecto."
  }
}

variable "grupo_id" {
  description = "Id del grupo en el que vive"
  type        = number
}

variable "visibilidad" {
  description = "private o internal"
  type        = string
  default     = "private"
}

variable "ramas_con_acceso" {
  description = "Patrones de rama protegidos además de main"
  type        = set(string)
  default     = []
}

variable "pipeline_inicial" {
  description = "Crear .gitlab-ci.yml. Solo para proyectos nuevos"
  type        = bool
  default     = false
}

variable "exige_pipeline" {
  description = "Exigir un pipeline en verde para fusionar. Un MR sin pipeline no se puede fusionar"
  type        = bool
  default     = true
}
EOF

cat > modules/proyecto/main.tf <<'EOF'
terraform {
  required_providers {
    gitlab = {
      source = "gitlabhq/gitlab"
    }
  }
}

resource "gitlab_project" "este" {
  name             = var.nombre
  path             = var.nombre
  description      = var.descripcion
  namespace_id     = var.grupo_id
  visibility_level = var.visibilidad
  default_branch   = "main"

  initialize_with_readme                           = true
  only_allow_merge_if_pipeline_succeeds            = var.exige_pipeline
  only_allow_merge_if_all_discussions_are_resolved = true
  remove_source_branch_after_merge                 = true

  lifecycle {
    ignore_changes = [initialize_with_readme]
  }
}

resource "gitlab_branch_protection" "main" {
  project            = gitlab_project.este.id
  branch             = "main"
  push_access_level  = "no one"
  merge_access_level = "maintainer"
  allow_force_push   = false

  # Después de esto nadie empuja a main, tampoco Terraform.
  depends_on = [gitlab_repository_file.pipeline]
}

resource "gitlab_branch_protection" "extra" {
  for_each = var.ramas_con_acceso

  project            = gitlab_project.este.id
  branch             = each.value
  push_access_level  = "maintainer"
  merge_access_level = "maintainer"
  allow_force_push   = false
}

# Solo Maintainer publica o borra imágenes del proyecto.
resource "gitlab_project_container_repository_protection" "imagenes" {
  project                         = gitlab_project.este.id
  repository_path_pattern         = "${gitlab_project.este.path_with_namespace}*"
  minimum_access_level_for_push   = "maintainer"
  minimum_access_level_for_delete = "maintainer"
}

# El primer pipeline de un proyecto nuevo. Después lo cambia quien lleva el proyecto.
resource "gitlab_repository_file" "pipeline" {
  count = var.pipeline_inicial ? 1 : 0

  project        = gitlab_project.este.id
  branch         = "main"
  file_path      = ".gitlab-ci.yml"
  content        = templatefile("${path.module}/pipeline.yml.tftpl", { grupo = split("/", gitlab_project.este.path_with_namespace)[0] })
  encoding       = "text"
  commit_message = "ci: pipeline inicial"

  lifecycle {
    ignore_changes = [content, commit_message]
  }
}
EOF

cat > modules/proyecto/outputs.tf <<'EOF'
output "id" {
  description = "Id numérico del proyecto"
  value       = gitlab_project.este.id
}

output "ruta" {
  description = "Ruta completa del proyecto"
  value       = gitlab_project.este.path_with_namespace
}
EOF

cat > modules/proyecto/pipeline.yml.tftpl <<'EOF'
# Pipeline inicial creado por infra/terraform (Semana 24).
workflow:
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH

include:
  - component: $CI_SERVER_FQDN/${grupo}/ci/componentes/gobernanza@1

stages: [test]

gitleaks:
  stage: test
  image:
    name: zricethezav/gitleaks:v8.30.0@sha256:691af3c7c5a48b16f187ce3446d5f194838f91238f27270ed36eef6359a574d9
    entrypoint: [""]
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  variables:
    GIT_DEPTH: "0"
  script:
    - gitleaks git --redact --no-banner .
EOF
```

En el último archivo solo `${grupo}` lo rellena Terraform. Los `$CI_…` sin llaves llegan intactos al pipeline.

---

## Paso 2: La lista, y lo que ya existe

**Por qué**: añadir un proyecto a la plataforma pasa a ser añadir tres líneas a un mapa. Los bloques `import` evitan que Terraform intente crear lo que lleva semanas en marcha.

```bash
cat > proyectos.tf <<'EOF'
data "gitlab_group" "infra" {
  full_path = "${var.grupo}/infra"
}

locals {
  proyectos = {
    plataforma = {
      descripcion = "Política, observabilidad y recuperación de la instancia"
      # Sus merge requests de solo documentación no crean pipeline.
      exige_pipeline = false
    }
    terraform = {
      descripcion      = "La plataforma como código"
      ramas_con_acceso = ["tf/*"]
    }
  }
}

module "proyecto" {
  source   = "./modules/proyecto"
  for_each = local.proyectos

  nombre           = each.key
  descripcion      = each.value.descripcion
  grupo_id         = data.gitlab_group.infra.group_id
  ramas_con_acceso = try(each.value.ramas_con_acceso, [])
  exige_pipeline   = try(each.value.exige_pipeline, true)
  pipeline_inicial = try(each.value.pipeline_inicial, false)
}
EOF

cat > importar.tf <<'EOF'
# Lo que ya existía antes de que Terraform lo gobernara.
import {
  for_each = toset(["plataforma", "terraform"])
  to       = module.proyecto[each.key].gitlab_project.este
  id       = "${var.grupo}/infra/${each.key}"
}
EOF
tf fmt -recursive && tf init && tf validate
```

`init` otra vez: hay un módulo nuevo que registrar.

---

## Paso 3: Subir antes de cerrar

**Por qué**: en cuanto apliques, nadie podrá empujar a `main` de `infra/terraform`, y tú tampoco. Es el último `push` directo.

```bash
git add -A && git commit -m "feat: módulo proyecto y adopción de infra" && git push
```

---

## Paso 4: Adoptar

**Por qué**: el plan de una adopción se lee con más atención que ninguno. Dice qué va a cambiar en algo que ya funciona.

```bash
tf plan -out=plan.tfplan
```

Busca tres cosas:

1. La última línea: `2 to import` y, sobre todo, **`0 to destroy`**.
2. Cada línea con `~`. Son diferencias entre tu proyecto y el módulo: la descripción, la exigencia de resolver las conversaciones.
3. Que `visibility_level` no aparezca entre ellas.

Si algo no te lo esperas, corrige el código y repite. Después:

```bash
tf apply plan.tfplan
```

**Verifica**:

```bash
for p in plataforma terraform; do
  glab api "projects/$G%2Finfra%2F$p/protected_branches" \
    | jq -c --arg p "$p" '.[] | {proyecto: $p, rama: .name, push: .push_access_levels[0].access_level_description}'
done
tf plan -detailed-exitcode > /dev/null; echo "código $?"
```

`main` con `No one` en los dos, `tf/*` en `terraform`, y código `0`.

---

## Paso 5: Un proyecto que nace cerrado

**Por qué**: `infra/gitops` guardará lo que corre en el cluster de la Semana 25. Compara este paso con la Semana 03, donde proteger era algo que se hacía después.

Añade a `local.proyectos`, en `proyectos.tf`:

```hcl
    gitops = {
      descripcion      = "Lo que corre en el cluster, declarado"
      pipeline_inicial = true
    }
```

```bash
tf plan -out=plan.tfplan | tail -n 6
tf apply plan.tfplan
```

```text
Plan: 4 to add, 0 to change, 0 to destroy.
```

Fíjate en el orden de la salida: primero el proyecto, luego `.gitlab-ci.yml` y al final la rama protegida. Lo impone `depends_on`.

**Verifica**:

```bash
P="projects/$G%2Finfra%2Fgitops"
glab api "$P" | jq '{visibility, description, only_allow_merge_if_pipeline_succeeds}'
glab api "$P/protected_branches/main" | jq -r '.push_access_levels[0].access_level_description'
glab api "$P/pipelines" | jq -c '.[0] | {status, source}'
```

Privado, con descripción, `No one` y su primer pipeline en `success`.

No subas todavía el cambio de `proyectos.tf`. `main` está cerrada: viajará en la merge request de la práctica 03.

> [!NOTE]
> Prueba a romper el módulo antes de seguir: pon `descripcion = "varios"` en `gitops` y ejecuta `tf plan`. Falla sin haber hablado con GitLab. Deshazlo.

---

## ✅ Resultado esperado

- [ ] `modules/proyecto` en `main`
- [ ] Dos proyectos adoptados sin destruir nada
- [ ] `infra/gitops` privado, protegido y con un pipeline en verde
- [ ] `tf plan` sin cambios

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `has already been taken` | Falta el `import` de ese proyecto | Paso 2 |
| `Module not installed` | Módulo nuevo sin `init` | `tf init` |
| `Rule not found after creation` tras varios minutos | Has usado `gitlab_project_container_tag_protection` | En CE no funciona (teoría 02, apartado 5). Usa la protección del repositorio |
| Una MR de `infra/plataforma` no se puede fusionar y no tiene pipeline | `exige_pipeline` en `true` con un pipeline que no siempre se crea | `exige_pipeline = false` en ese proyecto |
| `push` rechazado en `main` | Es lo que has pedido | Rama `tf/…` y merge request |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — El estado en GitLab](01-el-estado-en-gitlab.md) | [Práctica 03 — La puerta y el pipeline](03-la-puerta-y-el-pipeline.md) |
