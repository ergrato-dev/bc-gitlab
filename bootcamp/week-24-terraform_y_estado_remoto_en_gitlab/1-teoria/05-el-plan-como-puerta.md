# El plan como puerta

> Un plan dice qué va a pasar antes de que pase, en un formato que un programa puede leer. Es la mejor ocasión que vas a tener para decir que no.

## 🎯 Objetivos

- Leer un plan en JSON
- Escribir reglas de Conftest sobre lo que va a cambiar
- Dejar una excepción que caduca sola

---

## 1. Qué problema resuelve

Quitas tres líneas de `proyectos.tf` para "limpiar". El plan dice `3 to destroy`: el proyecto, su rama protegida y su regla de imágenes. Quien revisa ve un diff de tres líneas rojas y aprueba.

El código no parecía peligroso. El plan sí lo dice. La revisión humana mira el primero, y una máquina puede mirar siempre el segundo.

---

## 2. El plan en JSON

```bash
terraform plan -out=plan.tfplan
terraform show -json plan.tfplan > plan.json
```

```json
{ "resource_changes": [ {
    "address": "module.proyecto[\"plataforma\"].gitlab_project.este",
    "type": "gitlab_project",
    "change": { "actions": ["delete"], "before": { }, "after": null } } ] }
```

| `actions` | Significa |
|---|---|
| `["no-op"]` | Nada |
| `["create"]`, `["update"]` | Crear o cambiar |
| `["delete"]` | Borrar |
| `["delete","create"]` | **Reemplazar**: también borra |

`after` es cómo quedará. Los recursos sin cambios aparecen igual, con su `after`, así que una regla sobre `after` comprueba **toda** la plataforma en cada plan, y no solo lo que se toca hoy.

---

## 3. Las reglas

El mismo Conftest de la Semana 20, con otra entrada:

```rego
borra(r) if "delete" in r.change.actions

deny contains msg if {
	some r in input.resource_changes
	r.type in {"gitlab_project", "gitlab_group"}
	borra(r)
	not exento(r.address)
	msg := sprintf("%s se borraría, con su repositorio y sus incidencias", [r.address])
}
```

```text
FAIL - plan.json - plan - module.proyecto["plataforma"].gitlab_project.este se borraría, con su repositorio y sus incidencias
```

| Regla | Evita |
|---|---|
| Borrar proyectos o grupos | Perder un repositorio por un diff corto |
| Quitar una protección de rama o los ajustes | Dejar de vigilar sin que nadie lo diga. Al borrar, `after` es nulo: las reglas sobre `after` no lo ven |
| Visibilidad `public` | Publicar código por error |
| `allow_force_push` o `push` directo a `main` | Reescribir la historia o saltarse la revisión |
| Ajustes obligatorios de la instancia | Que la política de la Semana 18 se relaje con un merge |

Elige pocas y que duelan. Una regla que salta todos los días se aprende a ignorar.

---

## 4. Validación, política y revisión

| | Qué ve | Ejemplo |
|---|---|---|
| `validate` y las validaciones del módulo | El código, sin contexto | Un nombre con mayúsculas |
| Conftest | El plan: el efecto sobre lo que existe | Un borrado |
| Quien revisa | La intención | "¿Por qué este proyecto es `internal`?" |

Lo que se puede expresar en el módulo va en el módulo. La política cubre lo que el módulo no ve: que algo desaparezca, o que alguien escriba un recurso sin usarlo.

---

## 5. Excepciones

A veces hay que borrar un proyecto. La salida no es quitar la regla:

```yaml
excepciones:
  - recurso: module.proyecto["piloto"].gitlab_project.este
    motivo: "El piloto terminó. Decidido en infra/terraform#12"
    dueno: "@tu-usuario"
    caduca: "2027-01-15"
```

Va en la misma merge request que el borrado, tiene motivo y dueño, y pasada la fecha la regla vuelve sola. Un proyecto pide dos entradas: la suya y la de su rama protegida. Solo los borrados admiten excepción: un proyecto público o un registro abierto se discuten cambiando la política.

> [!NOTE]
> `time.parse_ns` cuenta nanosegundos en un entero de 64 bits y no pasa del año 2262. Una prueba con `caduca: "2999-01-01"` falla sin explicación. Usa 2099.

---

## 6. Las políticas también se prueban

`conftest verify` ejecuta `plan_test.rego`: planes inventados que tienen que pasar o fallar. La prueba que más importa es la de **reemplazar**, porque una regla escrita como `actions == ["delete"]` lo deja pasar.

En GitLab, las *security policies* centralizadas son **Ultimate**. Un Conftest en el pipeline, con su directorio en `CODEOWNERS` y `main` cerrada, cubre este caso en CE. Recuerda que en CE `CODEOWNERS` documenta al dueño, pero no obliga a que apruebe.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Buscar "destroy" con `grep` en la salida | Cambia con la versión y con el color | `terraform show -json` |
| La política en `allow_failure` | Es un aviso que nadie lee | Bloquear, con excepciones |
| Una excepción sin fecha | Es una regla borrada que parece viva | `caduca` obligatorio |
| Reglas sobre `before` | Juzgan el pasado | `after` y `actions` |

---

## 📚 Para seguir

- [Formato JSON del plan](https://developer.hashicorp.com/terraform/internals/json-format)
- [Conftest](https://www.conftest.dev/)
- [Rego](https://www.openpolicyagent.org/docs/policy-language)

[← Volver a la Semana 24](../README.md)
