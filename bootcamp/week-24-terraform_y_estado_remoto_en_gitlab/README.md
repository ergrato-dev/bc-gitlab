# Semana 24 — Terraform y estado remoto en GitLab

> Esta semana escribes tu plataforma en unos pocos archivos. Después intentas borrar un proyecto por accidente y no te deja, y alguien cambia un ajuste a mano y te enteras.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Declarar proyectos, permisos y ajustes de GitLab con Terraform
- Guardar el estado en GitLab, con bloqueo, versiones y cifrado
- Adoptar lo que ya existe sin recrearlo
- Escribir un módulo cuyos valores por defecto son los seguros
- Parar un plan peligroso con una política probada
- Aplicar desde el pipeline sin regalar el token de administración
- Detectar cambios hechos a mano y recuperarte de un estado perdido

---

## 📋 Prerrequisitos

- **Semana 23 completada**, con el laboratorio en `base` y `ha`
- **Semana 22 completada**: el respaldo y el sobre con `gitlab-secrets.json`
- **Semana 20 completada**: Conftest y Rego
- **Semana 18 completada**: `docs/endurecimiento.md`, que aquí se convierte en código
- **Semana 12 completada**: `ci/componentes`, con el componente `gobernanza`
- `GITLAB_TOKEN` vigente con `api` y `admin_mode`, `glab` y `jq`
- Unos 500 MB de disco para las imágenes

---

## 🗂️ Estructura de la Semana

```
week-24-terraform_y_estado_remoto_en_gitlab/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 19 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 7 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia
├── 3-proyecto/                # La capa 24 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — De la orden a la declaración](1-teoria/01-de-la-orden-a-la-declaracion.md) | Declarativo, `plan` y `apply`, Terraform y OpenTofu | 15 min |
| [02 — El *provider* de GitLab](1-teoria/02-el-provider-de-gitlab.md) | Identidad, adopción y límites en CE | 15 min |
| [03 — El estado](1-teoria/03-el-estado.md) | *Backend* HTTP, bloqueo, versiones y quién lo lee | 15 min |
| [04 — Un módulo propio](1-teoria/04-un-modulo-propio.md) | Entradas, validaciones y `for_each` | 15 min |
| [05 — El plan como puerta](1-teoria/05-el-plan-como-puerta.md) | El plan en JSON, reglas y excepciones con fecha | 15 min |
| [06 — Aplicar desde el pipeline](1-teoria/06-aplicar-desde-el-pipeline.md) | Quién alcanza el token y qué se aplica | 15 min |
| [07 — Deriva y desastre](1-teoria/07-deriva-y-desastre.md) | Cambios a mano, estado perdido y el huevo y la gallina | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — El estado en GitLab](2-practicas/01-el-estado-en-gitlab.md) | Cuenta de servicio, estado remoto y ajustes declarados | 55 min |
| [02 — El módulo `proyecto`](2-practicas/02-el-modulo-proyecto.md) | Dos proyectos adoptados y uno que nace protegido | 55 min |
| [03 — La puerta y el pipeline](2-practicas/03-la-puerta-y-el-pipeline.md) | Política, plan, aplicación manual y un borrado parado | 70 min |
| [04 — Deriva y estado](2-practicas/04-deriva-y-estado.md) | Un cambio a mano, un bloqueo huérfano y un estado perdido | 45 min |

### Proyecto

La **capa 24** de tu plataforma: `infra/entornos` adoptado y el manual de `infra/terraform`. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (7 archivos) | 1 h 45 |
| Prácticas (55 + 55 + 70 + 45 min) | 3 h 45 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 50 min |
| **Total** | **8 h 00** |

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 24 | Fuera de aquí |
|---|---|---|
| Estado remoto con bloqueo | GitLab: **Free** | S3, Terraform Cloud |
| Compartir módulos con versión | Módulo local | Registro de módulos de GitLab: **Free**, pero Terraform exige HTTPS |
| Que solo ciertas personas apliquen | Ramas protegidas y job manual | Entornos protegidos: **Premium** |
| Reglas para toda la organización | Conftest en el pipeline | *Security policies*: **Ultimate** |
| Que nadie con rol Developer lea el estado | Pocos miembros en `infra/terraform`, contando los heredados del grupo | Roles a medida: **Ultimate** |
| Reglas de etiquetas del registry | Siguen por API (Semana 20): el *provider* falla en CE | — |
| Declarar lo que corre en Kubernetes | `infra/gitops`, vacío | Flux lo sincroniza (Semana 25) |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| Ver solo qué va a cambiar | `terraform plan \| grep -E '^  # \|^Plan'` |
| Saber en un script si hay deriva | `terraform plan -detailed-exitcode`: 0 igual, 2 distinto, 1 error |
| Adoptar varios recursos con un bloque | `import { for_each = toset([...]) }` |
| Cambiar un nombre sin recrear | Un bloque `moved { from = … to = … }` |
| Que un campo lo lleve otra persona | `lifecycle { ignore_changes = [...] }` |
| Guardar un token sin salto de línea final | `jq -rj .token`: con salto, GitLab rechaza la variable enmascarada |
| Una versión anterior del estado | `GET /projects/:id/terraform/state/:nombre/versions/:serie` |
| Plan guardado que ya no vale | `Saved plan is stale`: pipeline nuevo, no reintentar el job |
| Fecha lejana en una prueba de Rego | 2099 como mucho: `time.parse_ns` se desborda en 2262 |

---

## 📌 Entregables

1. `infra/terraform` con el estado en GitLab, el módulo y la política
2. Los ajustes de la Semana 18, declarados
3. `infra/plataforma`, `infra/terraform` e `infra/entornos`, adoptados
4. `infra/gitops`, creado por Terraform
5. Un plan parado por la política
6. Una deriva detectada y corregida
7. El `README.md` de `infra/terraform` (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 24
```

Las 19 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es que hayas leído el plan antes de aplicarlo, ni el ensayo del estado perdido. Los evalúa la rúbrica.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 23 — Alta disponibilidad con Praefect y PostgreSQL](../week-23-alta_disponibilidad_con_praefect_y_postgresql/README.md) | **Semana 24** | [Semana 25 — GitOps con GitLab Agent y entrega progresiva](../week-25-gitops_con_gitlab_agent_y_entrega_progresiva/README.md) |

[← Volver al inicio del bootcamp](../README.md)
