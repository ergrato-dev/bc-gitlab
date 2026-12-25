# Un módulo propio

> "Un proyecto nuestro" significa muchas cosas: privado, con `main` cerrada, que exige pipeline y con dueño para sus imágenes. Un módulo lo escribe una vez.

## 🎯 Objetivos

- Reconocer cuándo un módulo ayuda y cuándo estorba
- Diseñar sus entradas para que lo inseguro cueste más que lo seguro
- Usar `for_each` sin que un cambio de orden borre un proyecto

---

## 1. Qué problema resuelve

En la Semana 03 creaste proyectos a mano y en la 17 escribiste un auditor que encontraba los que se habían quedado sin proteger. El módulo quita la causa: un proyecto creado con él **no puede nacer** sin proteger.

Es la misma idea que el componente de CI de la Semana 12, aplicada a la forma del proyecto en lugar de a su pipeline.

---

## 2. Las tres partes

```text
modules/proyecto/
├── variables.tf   entradas: lo que cambia entre proyectos
├── main.tf        recursos: lo que no cambia
└── outputs.tf     salidas: lo que otros necesitan
```

Lo que no es variable es una decisión de la plataforma. Que nadie empuje a `main` no tiene entrada, y quien quiera otra cosa tendrá que cambiar el módulo, con su merge request.

```hcl
resource "gitlab_branch_protection" "main" {
  project            = gitlab_project.este.id
  branch             = "main"
  push_access_level  = "no one"
  merge_access_level = "maintainer"
  allow_force_push   = false
}
```

---

## 3. Entradas que se defienden

```hcl
variable "descripcion" {
  description = "Para qué existe el proyecto"
  type        = string

  validation {
    condition     = length(var.descripcion) >= 15
    error_message = "La descripción tiene que decir para qué existe el proyecto."
  }
}
```

Una validación falla antes de hablar con GitLab. Los valores por defecto son los seguros: `visibilidad` vale `private` si no dices nada.

Cada excepción real pide su entrada. En el laboratorio apareció una: `infra/plataforma` solo ejecuta pipeline cuando cambian sus reglas de alerta. Con "exigir pipeline en verde", una MR que solo toca documentación **no crea pipeline y no se puede fusionar nunca**. De ahí `exige_pipeline`, con `true` por defecto y un comentario donde se pone a `false`.

---

## 4. `for_each` y no `count`

```hcl
module "proyecto" {
  source   = "./modules/proyecto"
  for_each = local.proyectos
  nombre   = each.key
}
```

Con `count`, los proyectos se llaman `[0]`, `[1]`, `[2]`. Si quitas el primero, los demás cambian de número y Terraform entiende que hay que renombrar unos y borrar otro. Con `for_each` cada uno tiene su clave, `["gitops"]`, y quitar uno no afecta al resto.

Cuando cambias de nombre algo que ya existe, un bloque `moved` se lo cuenta a Terraform para que no lo recree.

---

## 5. Lo que nace con Terraform y sigue sin él

Un proyecto nuevo necesita un `.gitlab-ci.yml`: sin pipeline, la regla anterior lo deja bloqueado desde el primer día. El módulo escribe uno mínimo y **se desentiende**:

```hcl
lifecycle {
  ignore_changes = [content, commit_message]
}
```

Sin esas líneas, Terraform volvería a su versión cada vez que el equipo mejorase su pipeline.

El orden importa: el archivo se escribe **antes** de cerrar `main`. Después ni Terraform puede empujar, y eso es lo que queremos.

---

## 6. Publicar el módulo

GitLab incluye un registro de módulos de Terraform, **Free**, para compartirlos entre repositorios con versión. Terraform solo descubre registros por **HTTPS**, y tu laboratorio habla HTTP. Aquí el módulo vive junto a quien lo usa, con `source = "./modules/proyecto"`. Con un solo consumidor, además, es lo que toca.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un módulo con un recurso y las mismas entradas que él | Una capa más sin decidir nada | Usar el recurso |
| 40 variables | Cada proyecto vuelve a ser distinto | Pocas entradas, con valores por defecto seguros |
| `count` sobre una lista | Quitar un elemento mueve a los demás | `for_each` sobre un mapa |
| `prevent_destroy` como única defensa | Falla el plan entero y se acaba quitando con prisa | Una política con excepciones fechadas (teoría 05) |

---

## 📚 Para seguir

- [Terraform: modules](https://developer.hashicorp.com/terraform/language/modules)
- [Validación de variables](https://developer.hashicorp.com/terraform/language/values/variables)
- [Terraform Module Registry de GitLab](https://docs.gitlab.com/user/packages/terraform_module_registry/)

[← Volver a la Semana 24](../README.md)
