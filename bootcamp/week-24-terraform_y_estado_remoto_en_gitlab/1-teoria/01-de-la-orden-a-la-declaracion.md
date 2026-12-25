# De la orden a la declaración

> Llevas veintitrés semanas dando órdenes a GitLab: crea este proyecto, cambia este ajuste. Funcionan, y nadie sabe si siguen siendo ciertas. Esta semana escribes cómo tiene que ser la plataforma, y una herramienta se encarga de que lo sea.

## 🎯 Objetivos

- Distinguir una orden de una declaración, y saber qué gana cada una
- Seguir el ciclo `init`, `plan` y `apply`
- Elegir entre Terraform y OpenTofu sabiendo qué cambia

---

## 1. Qué problema resuelve

En la Semana 18 cerraste el registro, exigiste segundo factor y limitaste peticiones, con varios `PUT application/settings`. Lo apuntaste en `docs/endurecimiento.md`. Quedan tres huecos:

- Cualquiera con permisos lo deshace desde **Admin → Settings**, y el documento sigue diciendo que está.
- El script que lo hizo sabe crear, pero no comparar. Ejecutado dos veces, crea dos veces o falla.
- Si pierdes la instancia sin respaldo, tienes una lista de comandos sueltos en 23 semanas de prácticas.

---

## 2. Órdenes y declaraciones

```bash
# Orden: haz esto ahora
curl --request POST "$API/projects" --data "name=gitops" ...
```

```hcl
# Declaración: tiene que existir esto
resource "gitlab_project" "gitops" {
  name             = "gitops"
  visibility_level = "private"
}
```

La segunda no dice *crea*. Terraform mira si existe, lo compara con lo escrito y calcula el camino más corto: crearlo, cambiar un campo o no hacer nada. Por eso se puede ejecutar cien veces con el mismo resultado. Eso es **idempotencia**.

| | Script contra la API | Declaración |
|---|---|---|
| Dice | Los pasos | El resultado |
| Repetirlo | Hay que programar el caso "ya existe" | No hace nada |
| Quitar algo | Otro script | Se borra el bloque |
| Saber si sigue igual | No puede | `plan` lo dice |
| Bueno para | Procesos: un respaldo, un informe, un ChatOps | Estado: proyectos, permisos, ajustes |

Los scripts de la Semana 17 no sobran. Un auditor que abre incidencias es un proceso. La lista de proyectos con `main` protegida es un estado.

---

## 3. El ciclo

| Orden | Qué hace | Qué toca |
|---|---|---|
| `terraform init` | Descarga el *provider* (el complemento que habla con GitLab), prepara los módulos y conecta con el estado | Solo `.terraform/` y el archivo de bloqueo |
| `terraform plan` | Lee la instancia, la compara con el código y enseña la diferencia | Nada |
| `terraform apply` | Ejecuta esa diferencia y apunta el resultado en el estado | La instancia |

La última línea del plan es la que se lee primero:

```text
Plan: 2 to import, 6 to add, 2 to change, 0 to destroy.
```

Un número distinto de cero en `destroy` obliga a leer el resto. Un reemplazo también cuenta ahí: Terraform borra y vuelve a crear cuando un campo no se puede cambiar en su sitio. En un proyecto de GitLab, eso es perder el repositorio.

El orden sale solo. Si la protección de `main` cita `gitlab_project.este.id`, Terraform sabe que el proyecto va antes. Cuando la dependencia no se ve en los datos, se escribe con `depends_on`.

---

## 4. Fijar versiones también aquí

```hcl
terraform {
  required_version = "~> 1.17.2"
  required_providers {
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = "19.5.0"
    }
  }
}
```

`init` escribe `.terraform.lock.hcl` con la versión y las huellas de lo descargado. **Se versiona**: es el `package-lock.json` de tu plataforma. En el pipeline se usa `-lockfile=readonly`, que falla si alguien intenta cambiarlo sin pasar por revisión.

El *provider* lleva la numeración de GitLab. Usa la de tu instancia: la 19.5.0 conoce los campos de la 19.5.

---

## 5. Terraform y OpenTofu

Terraform cambió en 2023 a una licencia, la BUSL, que restringe ofrecerlo como servicio competidor. Usarlo para tu plataforma sigue siendo gratis. **OpenTofu** es la bifurcación con licencia libre, de la Linux Foundation, y es la que cita hoy la documentación de GitLab.

| | Terraform | OpenTofu |
|---|---|---|
| Licencia | BUSL 1.1 | MPL 2.0 |
| Órdenes de esta semana | `terraform …` | `tofu …`, las mismas |
| Estado en GitLab | Sí | Sí |
| Cifrado del estado en el cliente | No | Sí |

Aquí usamos Terraform porque es lo que te vas a encontrar en más empresas. Lo que escribes esta semana es HCL común a los dos. GitLab retiró sus plantillas de CI para Terraform; por eso el pipeline lo escribes tú.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| `apply` sin leer el plan | El borrado estaba escrito, y nadie lo leyó | Leer la última línea; después, los `will be destroyed` |
| Arreglar a mano lo que gobierna el código | El siguiente `apply` lo deshace | Cambiar el código |
| Declararlo todo el primer día | Un plan de 300 líneas que nadie revisa | Empezar por lo que más duele perder |
| `version = ">= 19"` | Cada `init` puede traer otra versión | Versión exacta y archivo de bloqueo versionado |

---

## 📚 Para seguir

- [Infrastructure as Code with GitLab](https://docs.gitlab.com/user/infrastructure/iac/)
- [Terraform: core workflow](https://developer.hashicorp.com/terraform/intro/core-workflow)
- [OpenTofu](https://opentofu.org/docs/intro/)

[← Volver a la Semana 24](../README.md)
