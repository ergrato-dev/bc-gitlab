# Rúbrica de Evaluación — Semana 25

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Condición para evaluar:** la entrega incluye `USO-IA.md` completo, según la
> [política de uso de IA](../../docs/uso-de-ia.md). Si falta, se devuelve sin nota y se puede corregir una vez. Ocultar
> el uso de IA se trata como plagio. Declararlo no baja la nota.
<!-- uso-ia:fin -->

## 📊 Distribución de Evidencias

| Tipo | Peso | Instrumento | Quién juzga |
|---|:--:|---|---|
| 🧠 Conocimiento | 30% | 10 preguntas conceptuales, 10 pts cada una | Autoevaluación |
| 💪 Desempeño | 40% | Las 4 prácticas, 10 pts cada una | La API de tu instancia y tus notas |
| 📦 Producto | 30% | La capa 25 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Un job ejecuta `kubectl apply` con los manifiestos de un repositorio. ¿Qué le falta para ser GitOps? |
| 2 | El clúster no tiene puertos abiertos. ¿Cómo llega hasta él la petición de un job? |
| 3 | En CE, tres proyectos comparten el agente. ¿Con qué permisos actúa cada uno, y qué implica al elegir el rol? |
| 4 | Flux dice `READY True` y los usuarios ven errores. ¿Se equivoca Flux? |
| 5 | Alguien arregla una avería con `kubectl edit` y, un minuto después, vuelve. ¿Qué ha pasado y qué debía hacer? |
| 6 | El hash del selector de `app-canario` aparece y desaparece. ¿Por qué, y por qué es peligroso para el análisis? |
| 7 | ¿Por qué `/salud` aprueba la versión mala y el análisis no? |
| 8 | Con 4 réplicas y sin *ingress*, alguien pide un canario del 5 %. ¿Qué le dices? |
| 9 | El canario se ha abortado y los usuarios están bien. ¿Qué queda por hacer, y qué pasa si no se hace? |
| 10 | Encuentras `gitops.manifest_projects` en un tutorial. ¿Funciona en tu instancia? |

<details>
<summary>Respuestas</summary>

**1.** Que algo reconcilie sin parar. Tras el job, nadie compara ni corrige. Además, el pipeline necesita permiso de escritura en el clúster.

**2.** `agentk` abre la conexión desde dentro hacia KAS y la mantiene. El job habla con KAS, KAS usa ese túnel y `agentk` hace la petición.

**3.** Con los del agente, los tres por igual: la identidad por job o por persona es Premium. Hay que elegir el rol mínimo que se pueda dar a cualquiera de ellos.

**4.** No. Sin `wait`, `READY` significa que los manifiestos se aplicaron. Si los pods fallan o calculan mal, hay que preguntarlo en otro sitio.

**5.** Flux ha devuelto el clúster a lo que dice Git. Debía abrir una MR o, en una urgencia, suspender la `Kustomization`, arreglar, llevar el arreglo a Git y reanudarla.

**6.** Argo Rollouts lo pone y Flux lo quita, porque no está en Git. Sin el hash, `app-canario` apunta a todos los pods, y el análisis mide sobre todo la versión estable: aprobaría una mala. Se resuelve con `ssa: IfNotPresent` en el manifiesto.

**7.** `/salud` pregunta si el proceso responde, y responde. El análisis exige el valor correcto de una operación de negocio, y recibe `null`.

**8.** Que sin repartidor de tráfico el peso son pods: el mínimo con 4 es el 25 %. Para un 5 % hacen falta 20 réplicas, o un *ingress* o una malla que reparta peticiones.

**9.** Revertir la MR. `main` sigue pidiendo la versión mala: quien publique después partirá de ahí, y un clúster nuevo la instalaría sin canario, porque la primera versión no lo hace.

**10.** No. La sincronización propia del agente se retiró en GitLab 17.0. Hoy se usa Flux, y el agente aporta el túnel, los permisos y el panel.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — El agente](2-practicas/01-el-agente.md) | Agente conectado con rol `view`; token solo en el clúster; el 403 de los secretos, visto y explicado | 10 |
| [02 — Flux sincroniza](2-practicas/02-flux-sincroniza.md) | Dos *deploy tokens* de solo lectura; `app` desplegada sin `kubectl apply`; una deriva deshecha, con sus dos horas | 10 |
| [03 — El canario](2-practicas/03-el-canario.md) | Selector del canario estable; canario completo con cinco medidas; entorno `k3d` con panel | 10 |
| [04 — La versión mala](2-practicas/04-la-version-mala.md) | Predicción escrita antes de publicar; aborto sin intervención; reversión por MR; las tres horas anotadas | 10 |

---

## 📦 Producto (30%)

### Verificación automática — 60 puntos

| Requisito | Check | Puntos |
|---|---|:--:|
| La configuracion del agente esta en main de infra/gitops | `agente-configurado` | 3 |
| El agente bootcamp esta registrado en infra/gitops | `agente-registrado` | 3 |
| El agente se ha conectado a GitLab | `agente-conectado` | 4 |
| Flux entra en infra/gitops con un deploy token de solo lectura | `flux-solo-lee` | 3 |
| El cluster baja imagenes con un deploy token de solo lectura | `cluster-solo-baja` | 3 |
| La sincronizacion de Flux esta declarada en el repositorio | `flux-en-git` | 4 |
| app arranca un servidor HTTP propio | `app-responde-http` | 3 |
| app se despliega con un Rollout que analiza el canario | `rollout-con-analisis` | 4 |
| La imagen de app se fija por SHA, nunca por latest | `imagen-por-sha` | 3 |
| El analisis pregunta al canario y comprueba el valor | `analisis-mira-el-canario` | 4 |
| Flux no pisa el selector que pone Argo Rollouts | `servicios-sin-pelea` | 3 |
| El entorno k3d muestra el cluster a traves del agente | `entorno-con-agente` | 3 |
| Un canario ha terminado bien desde main | `canario-completado` | 4 |
| Un canario malo se ha abortado | `canario-abortado` | 5 |
| La version mala se retiro con una MR de reversion | `vuelta-atras-en-git` | 4 |
| El ultimo despliegue en k3d ha terminado bien | `ultimo-despliegue-sano` | 3 |
| La politica valida los manifiestos en cada MR y en main | `politica-de-manifiestos` | 2 |
| El README de infra/gitops explica como se publica y como se vuelve atras | `manual-del-cluster` | 2 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| El canario detecta una regresión de verdad | Explica qué vio el análisis que no vieron las pruebas, el escáner ni la sonda | 12 |
| La versión corregida | Una prueba en `app` que falla con el código malo y pasa con el bueno | 10 |
| La política | Un caso de prueba por regla; ninguna regla que se pueda esquivar cambiando `kind` | 8 |
| El README | Alguien nuevo publica y vuelve atrás; «Qué no está en Git», completo | 10 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| Un token o un `Secret` en un repositorio, MR, issue o log | −30 |
| El agente con `cluster-admin` | −20 |
| Un token con `api` o `write_repository` dentro del clúster | −20 |
| `politicas` o `comprobar-despliegue` en `allow_failure` | −10 |
| Una imagen con `latest` | −10 |

---

[← Volver a la Semana 25](README.md)
