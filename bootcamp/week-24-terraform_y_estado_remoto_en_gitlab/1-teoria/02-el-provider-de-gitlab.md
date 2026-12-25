# El *provider* de GitLab

> El *provider* traduce tus declaraciones a la API que ya conoces. Entender qué traduce bien, qué mal y con qué permisos te ahorra una tarde de errores raros.

## 🎯 Objetivos

- Dar a Terraform una identidad propia y los permisos justos
- Adoptar lo que ya existe sin recrearlo
- Reconocer los límites del *provider* en CE

---

## 1. Qué problema resuelve

El *provider* `gitlabhq/gitlab` lo mantiene GitLab y ofrece un recurso por cada cosa que la API sabe crear: proyectos, grupos, ramas protegidas, variables, ajustes de la instancia. Es gratuito y funciona contra CE.

No trae permisos propios. Hace lo que pueda hacer el token que le des.

---

## 2. Con qué identidad

Los ajustes de la instancia solo los cambia una cuenta de administración, con un token `api` y `admin_mode`. Es la credencial más peligrosa del bootcamp, así que no debe ser la tuya.

| Opción | Problema |
|---|---|
| Tu token personal | Cada cambio de Terraform aparece firmado por ti, y muere contigo |
| Token de grupo | No puede tocar los ajustes de la instancia |
| **Cuenta de servicio** | Ninguno de los dos: nombre propio y no entra por la web |

Las **cuentas de servicio** (*service accounts*) son **Free** desde GitLab 18.11. Se crean sin contraseña y solo actúan con tokens. La de esta semana se llama `terraform` y es administradora.

```hcl
provider "gitlab" {}   # GITLAB_BASE_URL y GITLAB_TOKEN, por entorno
```

El bloque vacío es a propósito. Un token escrito en un `.tf` acaba en Git.

> [!TIP]
> Si solo gobiernas proyectos y no la instancia, un token de grupo con rol Owner es suficiente y mucho menos peligroso. Separar en dos repositorios, uno para la instancia y otro para los proyectos, es el paso siguiente cuando hay varios equipos.

---

## 3. Adoptar lo que ya existe

Tu plataforma tiene 23 semanas. Si declaras `infra/plataforma` sin más, Terraform intenta crearla y falla porque la ruta está ocupada. Hay que decirle que ya existe:

```hcl
import {
  to = module.proyecto["plataforma"].gitlab_project.este
  id = "plataforma-biblioteca/infra/plataforma"
}
```

El bloque `import` se revisa en el plan como todo lo demás. El plan dice qué va a adoptar y **qué cambiará al adoptarlo**:

```text
# module.proyecto["plataforma"].gitlab_project.este will be updated in-place
# (imported from "plataforma-biblioteca/infra/plataforma")
  ~ only_allow_merge_if_all_discussions_are_resolved = false -> true
```

Esas líneas `~` son la diferencia entre lo que hay y lo que has escrito. Si una no te la esperas, tu código está mal, no la plataforma. El bloque se puede dejar: una vez adoptado, no hace nada.

---

## 4. Lo que gobierna y lo que no

Terraform solo vigila **los campos que declaras**. Medido en el laboratorio:

| Cambio hecho a mano | ¿Lo ve `plan`? |
|---|---|
| `deactivate_dormant_users`, que está en `ajustes.tf` | Sí: propone devolverlo a su valor |
| `user_oauth_applications`, que no está | No: "sin cambios" |

Y un detalle que sorprende: borrar una línea de `ajustes.tf` **no** devuelve el ajuste a su valor de fábrica. Deja de vigilarlo, y se queda como esté.

---

## 5. Los límites, dichos en voz alta

**`gitlab_application_settings` es experimental.** Los ajustes no nacen ni mueren, así que el recurso se "crea" sobre lo que hay, y destruirlo no deshace nada.

**Las reglas de etiquetas del registry fallan en CE.** El recurso `gitlab_project_container_tag_protection` 19.5.0 crea la regla y espera varios minutos hasta que termina con:

```text
Error: Rule not found after creation
```

La regla existe, pero Terraform no la apunta. Para comprobarla, el *provider* pide a GraphQL el campo `immutable` de las etiquetas, que es de pago y no existe en CE. La regla `sha256-*` de la Semana 20 sigue, por tanto, a cargo de la API. Lo que sí funciona es proteger el **repositorio** de imágenes entero, con `gitlab_project_container_repository_protection`.

**La protección de `main` se sustituye, no se edita.** Al adoptarla, el *provider* la quita y la vuelve a poner. Son unos segundos sin proteger: hazlo cuando nadie esté empujando.

**Hay recursos que no son para ti.** Las reglas de aprobación (`gitlab_project_approval_rule`) y los entornos protegidos son **Premium**. En CE lo cubren la rama protegida y el job manual.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| `token = "..."` en el *provider* | Queda en el historial de Git | `GITLAB_TOKEN` en el entorno |
| Recrear en vez de importar | Pierdes incidencias, MR y paquetes | Bloque `import` |
| Declarar un ajuste "por si acaso" | Lo gobiernas sin saber por qué | Declarar lo que está en `docs/endurecimiento.md` |
| Fiarse de "Error" para saber si algo se creó | El recurso puede existir sin estar en el estado | Mirarlo en la API antes de reintentar |

---

## 📚 Para seguir

- [Provider de GitLab: documentación](https://registry.terraform.io/providers/gitlabhq/gitlab/19.5.0/docs)
- [Service accounts](https://docs.gitlab.com/user/profile/service_accounts/)
- [Bloque `import`](https://developer.hashicorp.com/terraform/language/import)

[← Volver a la Semana 24](../README.md)
