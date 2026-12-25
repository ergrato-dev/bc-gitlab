# Deriva y desastre

> El código dice una cosa y la instancia otra. A veces porque alguien tocó un ajuste a las tres de la mañana, con razón. A veces porque has perdido el estado. Las dos tienen arreglo si las has previsto.

## 🎯 Objetivos

- Detectar la deriva sin mirar
- Responder a ella sin borrar una corrección legítima
- Recuperarse de un estado perdido

---

## 1. Qué problema resuelve

La declaración es cierta el día que se aplica. La **deriva** (*drift*) es lo que se separa después. Sin vigilancia, la descubres en el siguiente `apply`, mezclada con tu cambio, y sin saber quién la hizo.

---

## 2. Detectarla

```bash
terraform plan -lock=false -detailed-exitcode
```

| Salida | Significa |
|:--:|---|
| 0 | Nada que cambiar |
| 1 | Error |
| 2 | Hay diferencias |

En un pipeline programado cada noche, el 2 hace fallar el job, y el aviso llega por el camino de siempre. `-lock=false` es correcto aquí porque solo lee: no debe frenar a quien esté aplicando.

---

## 3. Responder

Un job de deriva en rojo es una pregunta, no una orden de aplicar.

| Lo que ha pasado | Qué haces |
|---|---|
| Alguien relajó un ajuste sin motivo | `aplicar`, y hablar con esa persona |
| Fue una corrección de urgencia y era buena | Llevarla al código en una MR: el plan vuelve a cero |
| Cambió el *provider* o GitLab, no una persona | Actualizar el código o declarar menos |

¿Quién fue? El plan no lo dice. `api_json.log`, si fue por API, y `production_json.log`, si fue por la web, sí (Semana 18).

Reaplicar en automático cada noche es tentador. Borraría también las correcciones buenas, y sin contárselo a nadie. La Semana 25 lo hace dentro del cluster, donde todo cambio a mano se da por malo. Aquí no.

---

## 4. Perder el estado

La plataforma sigue funcionando: el estado no es la plataforma. Lo que has perdido es la relación entre el código y lo que existe. Por orden:

1. **Una versión anterior.** GitLab las guarda. Es el caso de un `apply` cortado o un `state rm` equivocado.
2. **El respaldo.** `gitlab-backup` incluye `terraform_state.tar.gz` con todas las versiones, cifradas. Necesitas también `gitlab-secrets.json`.
3. **Reconstruirlo.** Con el estado vacío y bloques `import` para cada recurso. El plan que buscas dice `N to import, 0 to add, 0 to destroy`. En el laboratorio, solo con los `import` de los proyectos, un estado vacío propone `3 to import, 12 to add`: cada rama protegida y cada regla pide también el suyo.

Por eso los bloques `import` se quedan en el código: son la mitad del camino 3.

---

## 5. El huevo y la gallina

`infra/terraform` describe GitLab, vive en GitLab y guarda su estado en GitLab. Si la instancia muere, Terraform no la resucita: necesita una instancia viva para leer su propio código.

| Desastre | Qué te salva |
|---|---|
| Un ajuste cambiado, un proyecto mal configurado | Terraform |
| La instancia entera | El respaldo de la Semana 22. Terraform confirma después que ha vuelto igual: el plan sale vacío |
| Ni instancia ni respaldo, solo un clon del repositorio | Creas a mano el grupo y el subgrupo, y Terraform recrea los proyectos de `infra`, sus protecciones y los ajustes, **vacíos**. El código está en los clones; las incidencias, en ningún sitio |

Terraform **no es un respaldo**. Guarda la forma, no el contenido. Y un clon de `infra/terraform` fuera de la instancia no cuesta nada: ponlo junto al sobre de la Semana 22.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Aplicar para "quitar el rojo" | Borras la corrección de quien estuvo de guardia | Preguntar primero |
| `force-unlock` como primer reflejo | Dos escrituras a la vez | Mirar si hay un job vivo |
| Borrar el estado "para empezar limpio" | El plan propone crear lo que ya existe | Volver a una versión anterior |
| Contar Terraform como plan de recuperación | Vuelve la estructura sin una sola incidencia | Respaldo y Terraform, cada uno a lo suyo |

---

## 📚 Para seguir

- [`terraform plan -detailed-exitcode`](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [Restaurar estados desde un respaldo](https://docs.gitlab.com/administration/terraform_state/#restoring-terraform-state-files-from-backups)
- [Pipelines programados](https://docs.gitlab.com/ci/pipelines/schedules/)

[← Volver a la Semana 24](../README.md)
