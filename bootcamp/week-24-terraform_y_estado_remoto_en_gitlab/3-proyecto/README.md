# Proyecto — Semana 24: la plataforma cabe en un repositorio

> Gobiernas tres proyectos y los ajustes de la instancia. Falta adoptar el más delicado, decidir qué se queda fuera, y escribirlo para quien lo herede.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 24** de tu plataforma: `infra/terraform` con `infra/entornos` adoptado por el camino completo, y un `README.md` que explique cómo se cambia la plataforma y cómo se recupera.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| `infra/terraform` | Desde hoy, todo proyecto nuevo nace ahí |
| `infra/gitops` | S25 (guarda lo que corre en el cluster) |
| El job `deriva` | S26 (la auditoría final empieza por un plan vacío) |
| `politicas/plan.rego` | S26 (un plan parado es una de las demos posibles de la defensa) |

Se apoya en `docs/endurecimiento.md` de la Semana 18, en Conftest de la 20 y en el respaldo de la 22.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 24` contra la API de tu instancia.

1. infra/terraform no admite push directo a main
2. El estado vive en GitLab y no esta bloqueado
3. Ningun estado ni plan esta en el repositorio
4. El archivo de bloqueo fija el provider en la version de la instancia
5. infra/terraform tiene su modulo de proyecto
6. infra/gitops nace privado y exige un pipeline en verde
7. infra/gitops no admite push directo a main
8. Solo Maintainer publica imagenes en infra/gitops
9. Las ramas tf/* estan protegidas y solo empuja Maintainer
10. El token de Terraform es una variable protegida y enmascarada
11. La politica del plan tiene pruebas y archivo de excepciones
12. La politica bloquea y aplicar es manual
13. La politica ha parado al menos un plan
14. Un cambio se ha aplicado desde el pipeline de main
15. La deriva se busca en un pipeline programado
16. La deriva se detecto y despues se corrigio
17. La instancia cumple la politica de la Semana 18
18. infra/entornos esta adoptado por el modulo
19. El README de infra/terraform explica como se cambia y como se recupera

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **La adopción no rompe nada**: el despliegue de `app` sigue funcionando después.
- **Cada excepción del módulo tiene su comentario**, con el motivo.
- **`Qué no gobierna` es una lista pensada**, con la razón de cada cosa.
- **El README sirve sin ti**: quien lo lea sabe añadir un proyecto sin preguntarte.
- **Ningún token ni copia del estado** en el repositorio, en una MR o en un log.

---

## 💡 Adaptación a tu dominio

| Dominio | Qué merece una regla propia en `plan.rego` |
|---|---|
| 📖 Biblioteca | Ningún proyecto `internal` fuera de `app` y `entornos`: hay datos de socios |
| 🏋️ Gimnasio | Nada se borra en enero |
| 🎥 Cine | Los nombres de proyecto empiezan por el área: `taquilla-`, `salas-` |
| 💊 Farmacia | Todo proyecto exige pipeline en verde, sin excepción |

La regla propia es opcional, y si la escribes lleva su prueba.

---

## 🚦 Cómo entregarlo

### Paso 1: Adoptar `infra/entornos`

Es el proyecto que despliega. En una rama `tf/adoptar-entornos`:

1. Mira cómo está hoy: visibilidad, protección de `main` y si sus MR crean pipeline.

   ```bash
   source ~/.bc-gitlab-s24
   glab api "projects/$G%2Finfra%2Fentornos" | jq '{visibility, description, only_allow_merge_if_pipeline_succeeds}'
   glab api "projects/$G%2Finfra%2Fentornos/protected_branches" | jq -c '.[] | {name, push: .push_access_levels[0].access_level_description}'
   ```

2. Añádelo a `local.proyectos` con lo que haya que respetar, y a `importar.tf`. Es `internal`, y el módulo tiene una entrada `visibilidad` que `proyectos.tf` todavía no pasa.
3. Abre la MR y lee el plan. Un `~ visibility_level` que no querías significa que vas a cambiar quién ve el proyecto.
4. Fusiona, lee el plan de `main` y aplica.
5. Provoca un despliegue a `staging` y comprueba que llega.

El plan que buscas termina así:

```text
Plan: 1 to import, 2 to add, 1 to change, 0 to destroy.
```

### Paso 2: El README

En `infra/terraform`, con estos títulos exactos:

```markdown
# La plataforma como código

## Qué gobierna

Proyectos y ajustes, con el archivo donde está cada cosa.

## Qué no gobierna

| Qué | Por qué | Quién lo cuida |
|---|---|---|

## Cómo se cambia

De la rama tf/… al botón de aplicar. Cómo se pide una excepción. Qué se hace con una deriva.

## Si el estado se pierde

Los tres caminos, por orden, con sus comandos.
```

En `Qué no gobierna` tienen que estar, como mínimo, `app`, los componentes, las reglas de etiquetas del registry, el contenedor de GitLab y los secretos de los proyectos.

### Paso 3: Verificar

```bash
./scripts/verificar-semana.sh 24
```

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `deriva-detectada` en rojo | El último `deriva` está en rojo, o nunca hubo uno | Práctica 04, paso 2 |
| `aplicado-desde-main` en rojo | Nadie pulsó ▶, o solo aplicaste en local | Práctica 03, paso 4 |
| Los despliegues fallan tras adoptar `entornos` | Una automatización empujaba a `main` | Que pase por una MR: es lo que pide el módulo |
| `manual-de-la-plataforma` en rojo | Títulos sin tilde o con otro nivel | Los del paso 2, tal cual |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 23](../../week-23-alta_disponibilidad_con_praefect_y_postgresql/3-proyecto/README.md) | **Proyecto Semana 24** | [Proyecto Semana 25](../../week-25-gitops_con_gitlab_agent_y_entrega_progresiva/3-proyecto/README.md) |

[← Volver a la Semana 24](../README.md)
