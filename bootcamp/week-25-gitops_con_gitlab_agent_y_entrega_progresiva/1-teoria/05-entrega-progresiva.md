# Entrega progresiva

> Desplegar es poner la versión nueva a funcionar. Publicarla es que la use la gente. Separar las dos cosas es lo que te da tiempo a arrepentirte.

## 🎯 Objetivos

- Comparar las estrategias de despliegue
- Elegir según lo que cuesta un error
- Leer los pasos de un canario

---

## 1. Qué problema resuelve

Un `Deployment` cambia los pods poco a poco, y sigue adelante si cada uno responde a su sonda. Protege de una versión que **no arranca**. De una que arranca y calcula mal, no: llega a todo el mundo igual de deprisa.

---

## 2. Las estrategias

| Estrategia | Cómo | Quién ve un error | Coste |
|---|---|---|---|
| Recrear | Se para la vieja y arranca la nueva | Todos, y hay corte | Ninguno |
| Gradual (*rolling update*) | Pod a pod, sin preguntar | Todos, en unos segundos | Un pod de más |
| Azul/verde | Dos entornos completos y un cambio de golpe | Todos, hasta que vuelves | El doble de recursos |
| **Canario** | Una parte pequeña, y se decide | Unos pocos | Un pod de más y alguien que decida |
| *Feature flag* | La versión está en todos; la función, apagada | Quien tú elijas | Código con dos caminos |

Los *feature flags* de la Semana 14 y el canario se complementan. El canario prueba **la versión**; el *flag*, **la función**. Y con la estrategia *Percent of users* (**Free**), el *flag* también va por fases, y siempre para los mismos usuarios.

---

## 3. Argo Rollouts

Sustituye el `Deployment` por un `Rollout`, con la misma plantilla de pod y una lista de pasos:

```yaml
steps:
  - setWeight: 25
  - analysis:
      templates: [{templateName: multa-correcta}]
  - setWeight: 50
  - pause: {duration: 30s}
```

Al acabar los pasos, el 100 %. Si un análisis falla, la versión nueva se retira y la estable recupera todos los pods.

![Un canario bueno y uno malo, paso a paso](../0-assets/02-dos-canarios.svg)

Flagger, del mismo mundo que Flux, hace algo parecido sin cambiar el tipo del recurso. Aquí se usa Argo Rollouts porque funciona sin malla de servicios ni *ingress*.

---

## 4. De dónde sale el 25 %

Sin un repartidor de tráfico, el peso es una proporción de **pods**. Con cuatro réplicas, 25 % es un pod, y el Service reparte entre los cuatro. Consecuencias:

- El reparto es aproximado, y por conexión.
- Con 4 réplicas no puedes pedir un 5 %.
- Un mismo usuario puede ver una versión y luego la otra.

Con un *ingress* o una malla compatibles, el peso se aplica a las peticiones y puede ser del 1 %. Los pasos se escriben igual.

---

## 5. Qué debe aguantar la aplicación

Durante el canario, **dos versiones conviven**. Si la nueva cambia una columna de la base, la vieja se rompe mientras tanto. La regla: primero se añade, después se migra, y se borra en otra publicación. Si un cambio no admite convivencia, el canario no es para él.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un canario sin nadie que decida | Es un despliegue lento | Un análisis, o una persona con un criterio escrito |
| Canario con una sola réplica | 25 % de uno es uno | Cuatro réplicas, o un repartidor de tráfico |
| Fases de un día «por seguridad» | Se acumulan versiones y nadie sabe cuál corre | La duración que necesita la medida, no más |
| Migración que rompe la versión anterior | Falla la estable, que era tu red | Añadir, migrar, borrar |

---

## 📚 Para seguir

- [Canario en Argo Rollouts](https://argo-rollouts.readthedocs.io/en/stable/features/canary/)
- [Estrategia de un `Deployment`](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/#strategy)
- [*Feature flags* en GitLab](https://docs.gitlab.com/operations/feature_flags/)

[← Volver a la Semana 25](../README.md)
