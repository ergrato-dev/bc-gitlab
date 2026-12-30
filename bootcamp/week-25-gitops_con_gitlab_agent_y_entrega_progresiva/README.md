# Semana 25 — GitOps con GitLab Agent y entrega progresiva

> Esta semana dejas de desplegar. Fusionas, y el clúster se pone al día solo. Después publicas un error que nadie había visto, y se retira sin que pulses nada.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Conectar un clúster a GitLab con el agente, sin abrir ningún puerto
- Limitar lo que un pipeline puede hacer dentro del clúster
- Sincronizar el clúster con un repositorio usando Flux
- Publicar una versión por fases con Argo Rollouts
- Escribir un análisis que detecte un error de negocio
- Volver atrás dejando Git y el clúster de acuerdo
- Explicar cuándo compensa GitOps, y cuándo basta con Auto DevOps o un job

---

## 📋 Prerrequisitos

- **Semana 24 completada**: `infra/gitops`, creado por Terraform
- **Semana 20 completada**: Conftest, Rego y excepciones con fecha
- **Semana 16 completada**: el clúster `bootcamp` de k3d, `kubectl` y `helm`
- **Semana 14 completada**: entornos, y `src/http.ts` en `app`
- **Semana 13 completada**: el job `imagen` publica `app` con el SHA corto
- `GITLAB_TOKEN` vigente con `api`, `glab` y `jq`
- Sobre 1 GB de disco para imágenes

---

## 🗂️ Estructura de la Semana

```
week-25-gitops_con_gitlab_agent_y_entrega_progresiva/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 18 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 7 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia y tu clúster
├── 3-proyecto/                # La capa 25 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — Quién aplica](1-teoria/01-quien-aplica.md) | Empujar, tirar y los cuatro principios de GitOps | 15 min |
| [02 — El agente](1-teoria/02-el-agente.md) | KAS, `agentk` y tres permisos distintos | 15 min |
| [03 — Flux](1-teoria/03-flux.md) | De `main` al clúster, y dos dueños para un campo | 15 min |
| [04 — Lo que no va en Git](1-teoria/04-lo-que-no-va-en-git.md) | Secretos, credenciales de lectura y la puerta | 15 min |
| [05 — Entrega progresiva](1-teoria/05-entrega-progresiva.md) | Estrategias y pasos de un canario | 15 min |
| [06 — El análisis decide](1-teoria/06-el-analisis-decide.md) | Qué preguntar, cuántas veces y a quién | 15 min |
| [07 — Volver atrás](1-teoria/07-volver-atras.md) | Aborto, reversión y Auto DevOps | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — El agente](2-practicas/01-el-agente.md) | Un pipeline que ve tu clúster, menos los secretos | 50 min |
| [02 — Flux sincroniza](2-practicas/02-flux-sincroniza.md) | `app` llega al clúster por una MR | 55 min |
| [03 — El canario](2-practicas/03-el-canario.md) | Una versión buena, por fases | 70 min |
| [04 — La versión mala](2-practicas/04-la-version-mala.md) | Un error que pasa las pruebas y no llega a todos | 50 min |

### Proyecto

La **capa 25** de tu plataforma: una política sobre los manifiestos, la versión corregida y el manual de `infra/gitops`. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (7 archivos) | 1 h 45 |
| Prácticas (50 + 55 + 70 + 50 min) | 3 h 45 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 50 min |
| **Total** | **8 h 00** |

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 25 | Fuera de aquí |
|---|---|---|
| Que un pipeline vea el clúster | Agente: **Free** | — |
| Que cada persona o job lleve su identidad en Kubernetes | Todos actúan como el agente, con rol de lectura | `access_as: user`, `ci_job` y `ci_user`: **Premium** |
| Sincronizar desde Git | Flux, libre | La sincronización del propio agente se retiró en GitLab 17.0 |
| Ver los pods desde GitLab | Panel del entorno: **Free** | — |
| Canario con análisis | Argo Rollouts, libre | Pesos del 1 %: necesitan un *ingress* o una malla |
| Todo montado con una casilla | Solo teoría: Auto DevOps, **Free** | Montarlo |
| Decidir con métricas de usuarios | Una petición conocida | Prometheus: no cabe en memoria junto al clúster |
| Impedir manifiestos en el propio clúster, o exigir la firma de la imagen | Conftest en el pipeline; `app` se firma desde la Semana 20 | Controladores de admisión |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| Pasar un token al clúster sin verlo | `… \| jq -rj .token \| kubectl create secret generic x --from-file=token=/dev/stdin` |
| Que Flux no espere al siguiente minuto | `kubectl -n flux-system annotate gitrepository gitops reconcile.fluxcd.io/requestedAt="$(date +%s)" --overwrite` |
| Parar Flux para investigar | `spec.suspend: true` en su `Kustomization`, y acordarse de quitarlo |
| Ver qué va a aplicar Flux | `kubectl kustomize apps/app` |
| Que dos controladores no se peleen por un objeto | `kustomize.toolkit.fluxcd.io/ssa: IfNotPresent` en el manifiesto |
| Instalar un chart sin `helm repo add` | `helm upgrade --install … --repo <url>` |
| Que un canario sin imagen no espere diez minutos | `progressDeadlineSeconds` y `progressDeadlineAbort: true` |
| Hablar con Kubernetes sin `kubectl` | `curl` con el token de `$KUBECONFIG` a `…/k8s-proxy/api/v1/…` |
| Saber quién es dueño de un campo | `kubectl get … -o yaml --show-managed-fields` |

---

## 📌 Entregables

1. El agente `bootcamp`, conectado y con rol de lectura
2. Flux sincronizando `infra/gitops`
3. `app` servida por HTTP y desplegada con un `Rollout`
4. Un canario completo y uno abortado
5. La MR de reversión
6. La política de manifiestos, con pruebas (proyecto)
7. El `README.md` de `infra/gitops` (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 25
```

Las 18 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es que entiendas por qué el canario se abortó, ni que la prueba nueva de `app` habría parado el error. Los evalúa la rúbrica.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 24 — Terraform y estado remoto en GitLab](../week-24-terraform_y_estado_remoto_en_gitlab/README.md) | **Semana 25** | [Semana 26 — Capstone: plataforma GitLab completa](../week-26-capstone_plataforma_gitlab_completa/README.md) |

[← Volver al inicio del bootcamp](../README.md)
