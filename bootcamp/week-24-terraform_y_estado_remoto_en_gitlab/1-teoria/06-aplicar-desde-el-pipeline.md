# Aplicar desde el pipeline

> Un `apply` desde tu portátil no lo ha revisado nadie. Uno desde el pipeline, sí. A cambio, el pipeline pasa a tener la llave de toda la instancia, y hay que decidir quién puede usarla.

## 🎯 Objetivos

- Ordenar el camino de un cambio, de la rama a la instancia
- Impedir que una rama cualquiera use el token de administración
- Aplicar exactamente el plan que se revisó

---

## 1. Qué problema resuelve

Con `apply` en local no hay registro de quién aplicó qué, la política se salta con no ejecutarla y cada portátil guarda un token de administración. El pipeline deja una sola puerta.

---

## 2. El camino

| Etapa | Job | Cuándo |
|---|---|---|
| `validar` | `validar`, `probar-politicas` | En toda MR y en `main` |
| `planificar` | `planificar` | En MR desde `tf/*` y en `main` |
| `politicas` | `politicas` | Después de cada plan |
| `aplicar` | `aplicar`, **manual** | Solo en `main` |
| — | `deriva` | Solo en el pipeline programado |

Al fusionar se planifica otra vez. Entre la MR y el merge la instancia ha podido cambiar, y el plan que vale es el último.

![El camino de un cambio](../0-assets/01-el-camino-de-un-cambio.svg)

---

## 3. Quién alcanza el token

Este es el punto delicado. Quien puede cambiar `.gitlab-ci.yml` en una rama decide qué ejecuta el job. Si el job ve el token, un `echo` bien disfrazado se lo lleva. Enmascararlo en el log no lo impide.

La defensa es que una rama cualquiera **no reciba** el token:

1. `GITLAB_TOKEN` se guarda como variable **protegida**: solo la ven los pipelines de ramas protegidas.
2. Las ramas `tf/*` están protegidas y solo empuja un Maintainer.
3. En una MR, GitLab entrega las variables protegidas solo si **origen y destino** están protegidos, son del mismo proyecto y quien lanza el pipeline puede fusionar en el destino.

| Rama | Quién la crea | Qué ejecuta |
|---|---|---|
| `mejora/etiquetas` | Developer | Validación y pruebas de política: sin token |
| `tf/proyecto-nuevo` | Maintainer | También el plan |
| `main` | Nadie directamente | Plan, política y botón de aplicar |

Un Developer propone. Un Maintainer lee el cambio, lo pasa a una rama `tf/` y obtiene el plan. Es un paso más, y es el precio de una credencial así. Hay otro menor: una rama protegida no se borra sola al fusionar, ni con `git push --delete`. Las `tf/*` se limpian desde **Code → Branches**.

> [!WARNING]
> Un `plan` no es inocuo. Ejecuta *providers* y fuentes de datos con el token puesto. Una MR que añade un *provider* desconocido ejecuta código ajeno con permisos de administración antes de que nadie apruebe nada.

---

## 4. Aplicar lo que se revisó

Fragmento, sin imagen ni las `rules` de `planificar`. El pipeline completo está en la práctica 03.

```yaml
planificar:
  script:
    - terraform plan -out=plan.tfplan
  artifacts:
    access: maintainer
    paths: [plan.tfplan, plan.json]
aplicar:
  needs: [planificar, politicas]
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: manual
      allow_failure: false
  script:
    - terraform apply plan.tfplan
```

`apply` con un archivo ejecuta ese plan y nada más. Sin archivo, calcula otro que la política no ha visto. Si el estado ha cambiado desde que se guardó, Terraform lo rechaza con `Saved plan is stale` y hay que relanzar el pipeline.

`access: maintainer` existe porque el plan lleva valores del estado. Por defecto, los artefactos de un proyecto los descarga cualquiera que vea sus pipelines.

---

## 5. Uno detrás de otro

El bloqueo del estado evita que dos `apply` se pisen, pero hace fallar al segundo. `resource_group: estado-plataforma` los pone en cola antes de empezar. Es **Free**, y lo conoces de los despliegues de la Semana 14.

`environment: plataforma` añade el historial: qué commit está aplicado y cuándo. Proteger ese entorno para que solo ciertas personas pulsen el botón es **Premium**. En CE decide quién puede fusionar o ejecutar jobs en `main`.

---

## 6. El resumen en la merge request

```yaml
artifacts:
  reports:
    terraform: resumen.json      # {"create":4,"update":0,"delete":0}
```

GitLab lee ese archivo y muestra en la MR cuántos recursos se crean, cambian y borran. Es **Free**. Son tres números, y sirven para saber si hay que abrir el log con calma.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Token de administración sin proteger "para que el plan funcione en todas las ramas" | Cualquier Developer es administrador | Variable protegida y ramas `tf/*` |
| `apply -auto-approve` sin plan guardado | Se aplica algo que nadie ha visto | `apply plan.tfplan` |
| `terraform init` sin `-lockfile=readonly` | El pipeline cambia de versión solo | `readonly` y actualizar en una MR |
| Seguir aplicando en local "por rapidez" | El estado avanza sin que `main` lo cuente | Local solo para arrancar y para emergencias |

---

## 📚 Para seguir

- [Acceso a variables protegidas en pipelines de MR](https://docs.gitlab.com/ci/pipelines/merge_request_pipelines/#control-access-to-protected-variables-and-runners)
- [Terraform en la merge request](https://docs.gitlab.com/user/infrastructure/iac/mr_integration/)
- [Resource groups](https://docs.gitlab.com/ci/resource_groups/)

[← Volver a la Semana 24](../README.md)
