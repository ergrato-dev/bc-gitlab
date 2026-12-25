# El estado

> Terraform recuerda lo que ha creado en un archivo. Si se pierde, no sabe qué es suyo. Si se filtra, enseña secretos. Si dos personas lo escriben a la vez, se rompe. GitLab resuelve las tres cosas, gratis.

## 🎯 Objetivos

- Explicar para qué sirve el estado y qué guarda
- Guardarlo en GitLab, con bloqueo y versiones
- Decidir quién puede leerlo

---

## 1. Qué problema resuelve

En tu código, un proyecto se llama `module.proyecto["gitops"].gitlab_project.este`. En GitLab es el número 79. El **estado** es la tabla que une los dos nombres, con el último valor conocido de cada campo.

Sin él, Terraform no distingue "esto lo creé yo" de "esto ya estaba". Un `plan` con el estado vacío propone crear todo de nuevo.

![Lo que recuerda el estado](../0-assets/02-lo-que-recuerda-el-estado.svg)

---

## 2. Por qué no en tu portátil

Por defecto es un `terraform.tfstate` en la carpeta. Tiene tres problemas:

- **Está solo.** El pipeline no lo ve, y tu disco no se respalda con la instancia.
- **No se bloquea entre máquinas.** Dos `apply` simultáneos escriben cada uno su versión.
- **Contiene secretos.** Terraform guarda el valor de cada campo, también los sensibles. Una variable de CI o un token creados por Terraform quedan en claro en el JSON.

El tercero explica por qué `*.tfstate` va en `.gitignore` desde el primer commit.

---

## 3. El *backend* HTTP de GitLab

Cada proyecto de GitLab puede guardar estados, en CE y sin configurar nada. Terraform los usa con su *backend* `http`:

```hcl
terraform {
  backend "http" {}
}
```

El bloque va vacío: los datos llegan por variables de entorno.

| Variable | Valor |
|---|---|
| `TF_HTTP_ADDRESS` | `…/api/v4/projects/<id>/terraform/state/<nombre>` |
| `TF_HTTP_LOCK_ADDRESS`, `TF_HTTP_UNLOCK_ADDRESS` | La misma, más `/lock` |
| `TF_HTTP_LOCK_METHOD`, `TF_HTTP_UNLOCK_METHOD` | `POST` y `DELETE` |
| `TF_HTTP_USERNAME`, `TF_HTTP_PASSWORD` | Tu usuario y tu token, o `gitlab-ci-token` y `$CI_JOB_TOKEN` |

> [!WARNING]
> La documentación ofrece también `terraform init -backend-config="password=…"`. Escribe la contraseña en `.terraform/`, y con `CI_JOB_TOKEN` deja guardada una que caduca con el job. Usa las variables.

---

## 4. Bloqueo

Antes de tocar nada, Terraform pide el bloqueo. Si otro lo tiene:

```text
Error: Error acquiring the state lock

Error message: HTTP remote state already locked:
ID=11111111-2222-3333-4444-555555555555
```

Lo normal es esperar: `-lock-timeout=60s`. Un bloqueo **huérfano** es el que deja un job que murió a mitad. Se quita con `terraform force-unlock <ID>`, y solo después de comprobar que nadie está aplicando. Es la misma precaución que con `accept-dataloss` en la Semana 23.

---

## 5. Versiones y cifrado

Cada escritura crea una versión, con su número de serie, su fecha y quién la hizo. Se ven en **Operate → Terraform states**. Si un `apply` deja el estado mal, la anterior sigue ahí.

GitLab cifra los archivos en disco con una clave derivada de `db_key_base`. Es la que está en `gitlab-secrets.json`: **sin ese archivo, un estado respaldado no se puede leer** (Semana 22).

---

## 6. Quién lo lee

| Rol en el proyecto | Puede |
|---|---|
| Developer | Leer y descargar el estado |
| Maintainer | Bloquear, escribir y borrar |

Leer el estado es leer sus secretos. Y los roles **se heredan**: un Developer del grupo raíz lo es también aquí, y un Maintainer del grupo puede usar el token de administración. Revisa `projects/:id/members/all` y da los roles en `app`, no arriba. Que `infra/terraform` sea un proyecto **privado con pocos miembros** es una decisión sobre todo el árbol, y no se crean con Terraform secretos que no haga falta. Un rol a medida que quite a Developer ese permiso existe, y es **Ultimate**. En CE se resuelve decidiendo quién entra.

Los planes guardados tienen el mismo problema: llevan dentro valores del estado. Por eso sus artefactos se publican con `access: maintainer`.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Versionar `terraform.tfstate` | Secretos en el historial, sin bloqueo | *Backend* remoto y `.gitignore` |
| Editar el JSON a mano | Un `serial` o un `lineage` mal y no se acepta | `terraform state mv`, `rm` o un bloque `import` |
| `-lock=false` para que "deje pasar" | Dos escrituras cruzadas | Solo en planes de lectura |
| Un estado para todo | Un error bloquea toda la plataforma | Un estado por ámbito; esta semana basta uno |

---

## 📚 Para seguir

- [GitLab-managed Terraform/OpenTofu state](https://docs.gitlab.com/user/infrastructure/iac/terraform_state/)
- [Administración del estado](https://docs.gitlab.com/administration/terraform_state/)
- [Terraform: state](https://developer.hashicorp.com/terraform/language/state)

[← Volver a la Semana 24](../README.md)
