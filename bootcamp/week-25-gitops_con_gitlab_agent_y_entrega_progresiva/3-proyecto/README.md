# Proyecto — Semana 25: el clúster se gobierna desde Git

> Un canario te ha salvado de un error. Ahora evita que alguien se salte el canario, publica bien lo que publicaste mal y deja escrito cómo se hace.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 25** de tu plataforma: `infra/gitops` con una política que lee cada manifiesto, la tarifa configurable publicada sin el error, y un `README.md` para quien publique cuando tú no estés.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| `infra/gitops` como única vía al clúster | S26 (la auditoría final parte de ahí) |
| El entorno `k3d` con despliegues fallidos y sanos | S26 (cuentan para tus métricas de entrega) |
| El canario abortado | S26 (la defensa enseña una versión mala que no llegó) |

Se apoya en Conftest de la Semana 20, en el clúster de la 16 y en `infra/gitops`, que creó Terraform en la 24.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 25` contra la API de tu instancia.

1. La configuracion del agente esta en main de infra/gitops
2. El agente bootcamp esta registrado en infra/gitops
3. El agente se ha conectado a GitLab
4. Flux entra en infra/gitops con un deploy token de solo lectura
5. El cluster baja imagenes con un deploy token de solo lectura
6. La sincronizacion de Flux esta declarada en el repositorio
7. app arranca un servidor HTTP propio
8. app se despliega con un Rollout que analiza el canario
9. La imagen de app se fija por SHA, nunca por latest
10. El analisis pregunta al canario y comprueba el valor
11. Flux no pisa el selector que pone Argo Rollouts
12. El entorno k3d muestra el cluster a traves del agente
13. Un canario ha terminado bien desde main
14. Un canario malo se ha abortado
15. La version mala se retiro con una MR de reversion
16. El ultimo despliegue en k3d ha terminado bien
17. La politica valida los manifiestos en cada MR y en main
18. El README de infra/gitops explica como se publica y como se vuelve atras

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **El canario detecta de verdad**: sabes explicar por qué el análisis vio lo que `/salud` no.
- **La versión corregida lleva una prueba** en `app` que habría parado el error antes de construir la imagen.
- **Cada regla de la política tiene una prueba** que la hace fallar.
- **El README sirve sin ti**: quien lo lea publica una versión y vuelve atrás sin preguntarte.
- **Ningún secreto** en el repositorio, ni cifrado en base64.

---

## 💡 Adaptación a tu dominio

El análisis pregunta algo que solo tu negocio sabe responder.

| Dominio | La pregunta del canario |
|---|---|
| 📖 Biblioteca | ¿Cuatro días de retraso siguen costando 2 euros? |
| 🏋️ Gimnasio | ¿Una clase llena rechaza la siguiente reserva? |
| 🎥 Cine | ¿Dos butacas cuestan el doble que una? |
| 💊 Farmacia | ¿Un medicamento con receta sigue pidiéndola? |

---

## 🚦 Cómo entregarlo

### Paso 1: La política

En `infra/gitops`, en una rama `politica`, crea `politicas/despliegue.rego`. Tiene que rechazar, como mínimo:

- una imagen que no vaya por SHA corto
- un `VERSION` distinto del SHA de la imagen
- un contenedor sin límite de memoria
- un `Rollout` sin ningún paso de análisis
- un `Deployment` en `apps/`, porque se salta el canario
- un `Secret`

Junto a ella, `politicas/despliegue_test.rego`, con un caso correcto y uno por cada regla. El job:

```yaml
politicas:
  stage: test
  image:
    name: openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
    entrypoint: [""]
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  script:
    - conftest verify -p politicas
    - conftest test apps/app -p politicas
```

Pruébala en local antes de subirla, con la misma imagen:

```bash
CONFTEST=$(grep -oE 'openpolicyagent/conftest:\S+' .gitlab-ci.yml | head -1)
docker run --rm --network none -v "$PWD:/w" -w /w "$CONFTEST" verify -p politicas
docker run --rm --network none -v "$PWD:/w" -w /w "$CONFTEST" test apps/app -p politicas
```

### Paso 2: La tarifa, bien

1. En `app`, una prueba en `src/http.test.ts` que llame a `/multa` **sin** `TARIFA_DIARIA` y exija un número. Comprueba que falla con el código de la práctica 04.
2. Arregla `src/http.ts` y fusiona.
3. En `infra/gitops`, declara `TARIFA_DIARIA` en `rollout.yaml`, publica la versión y mira el canario hasta el 100 %.

### Paso 3: El README

En `infra/gitops`, con estos títulos exactos:

```markdown
# El clúster desde Git

## Qué corre aquí

| Carpeta | Qué declara | Quién lo aplica |
|---|---|---|

## Cómo se publica una versión

Del SHA en app al 100 %, con lo que se mira en cada paso.

## Cómo se vuelve atrás

Qué hace el clúster solo y qué te toca a ti.

## Qué no está en Git

| Qué | Dónde está | Cómo se repone |
|---|---|---|
```

En la última tabla tienen que estar, como mínimo, los tres secretos y el propio agente.

### Paso 4: Verificar

```bash
./scripts/verificar-semana.sh 25
```

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `canario-abortado` en rojo | El job `comprobar-despliegue` no existía cuando publicaste la versión mala | Repite la práctica 04: el orden importa |
| `vuelta-atras-en-git` en rojo | El título de la MR no empieza por «revert» | Edita el título, también después de fusionar |
| `ultimo-despliegue-sano` en rojo | Lo último publicado se abortó, o sigue en marcha | Espera, o revierte |
| La política rechaza `servicios.yaml` | Una regla no comprueba `kind` | Cada archivo pasa por todas las reglas |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 24](../../week-24-terraform_y_estado_remoto_en_gitlab/3-proyecto/README.md) | **Proyecto Semana 25** | [Proyecto final](../../week-26-capstone_plataforma_gitlab_completa/3-proyecto/README.md) |

[← Volver a la Semana 25](../README.md)
