# Práctica 04 — La versión mala

> Vas a publicar un error que pasa las pruebas, pasa el escáner, arranca y responde 200. Llegará a uno de cada cuatro usuarios, y a nadie más.

**Duración estimada**: 50 min
**Prerrequisitos**: Práctica 03 · Teoría [07](../1-teoria/07-volver-atras.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | Un cambio razonable en `app`, con todo en verde |
| 2 | La versión, camino del clúster |
| 3 | El canario abortado, y la prueba de por qué |
| 4 | Git y el clúster, otra vez de acuerdo |

---

## Paso 1: Un cambio razonable

**Por qué**: los errores que llegan a producción no parecen errores. Este es de los habituales: el código lee una configuración que nadie ha puesto.

En `app`, en una rama `tarifa`, haz que la tarifa se configure por entorno en `src/http.ts`, y quita la importación de `calcularMulta`, que ya no se usa:

```ts
    return responder(200, { dias, multa: dias * Number(process.env.TARIFA_DIARIA), moneda: 'EUR', sha: d.sha });
```

Abre la MR con el título `feat: la tarifa diaria se configura por entorno`.

**Verifica**: pipeline en verde. Pruebas, SAST, imagen, Trivy. Antes de seguir, escribe en tus notas qué va a responder `/multa?dias=4` en el clúster, donde `TARIFA_DIARIA` no existe. Fusiona y espera al job `imagen`.

---

## Paso 2: Publicarla

**Por qué**: la publicas igual que la buena. Nadie sabe todavía que es mala.

```bash
source ~/.bc-gitlab-s25
cd /ruta/a/tus/clones/gitops
P=$(printf '%s' "$PROYECTO" | jq -sRr @uri)
publicar "$(glab api "projects/$P/repository/branches/main" | jq -r .commit.short_id)"   # la función de la práctica 03
```

Deja en otra terminal el bucle de la práctica 03 y, en una tercera, a tus usuarios:

```bash
source ~/.bc-gitlab-s25
kubectl -n biblioteca run usuarios --rm -i --restart=Never --quiet --image=alpine:3.24.2 -- \
  sh -c 'while sleep 1; do wget -qO- "http://app/multa?dias=4"; done'
```

Fusiona.

**Verifica**: durante menos de un minuto, entre las respuestas buenas aparece alguna así:

```text
{"dias":4,"multa":null,"moneda":"EUR","sha":"76d42c98"}
```

`dias * NaN` es `NaN`, y en JSON eso es `null`. Código 200, pod listo, ningún error en el log. Un control que solo mirase si `app` responde la habría dado por buena.

---

## Paso 3: El aborto

**Por qué**: nadie ha pulsado nada. Conviene saber leer qué ha pasado y dónde está escrito.

```bash
kubectl -n biblioteca get rollout app -o json | jq -c '.status | {phase, abort, message}'
kubectl -n biblioteca get analysisrun -o json \
  | jq -c '.items | sort_by(.metadata.creationTimestamp)[-1] | [.status.phase, [.status.metricResults[].measurements[] | [.phase, .value]]]'
```

**Verifica**:

```text
{"phase":"Degraded","abort":true,"message":"RolloutAborted: … Metric \"multa\" assessed Failed due to failed (2) > failureLimit (1)"}
["Failed",[["Failed","null"],["Failed","null"]]]
```

A la segunda medida mala, fuera. Los usuarios vuelven a ver solo `"multa":2`. En GitLab, `comprobar-despliegue` está en rojo y el despliegue figura como *Failed* en el entorno `k3d`:

```text
❌ El canario se ha abortado. El clúster sigue en la versión estable: revierte la MR.
```

> [!NOTE]
> Si quieres comprobar cuánto vale el análisis, repite el ensayo mentalmente con un `Deployment`: `/salud` responde, los cuatro pods pasan a la versión nueva y el pipeline queda en verde.

---

## Paso 4: Que Git diga la verdad

**Por qué**: el clúster está a salvo, pero `main` sigue pidiendo la versión mala. Mira qué opina Flux:

```bash
kubectl -n flux-system get kustomization app
```

`READY True`, y es cierto: aplicó lo que ponía. El problema es lo que ponía. Si alguien reinstalase el clúster hoy, la primera versión sería la mala, y **la primera no hace canario**.

En la MR que acabas de fusionar, pulsa **Revert**, deja marcada la opción de abrir una MR nueva, y ponle un título que empiece por `revert:`. Fusiónala.

**Verifica**:

```bash
kubectl -n biblioteca get rollout app
glab api "projects/$GO/deployments?environment=k3d&order_by=id&sort=desc&per_page=3" | jq -c '.[] | {id, status}'
```

El `Rollout` `Healthy` en segundos: vuelve a una versión que ya estaba corriendo, y no hay nada que cambiar. El último despliegue, `success`; el anterior, `failed`.

Apunta en tus notas tres horas: la de la fusión, la del aborto y la del revert. La diferencia entre las dos primeras es lo que tu plataforma tarda en protegerse sin ti.

---

## ✅ Resultado esperado

- [ ] Una versión mala con todo el pipeline de `app` en verde
- [ ] Un canario abortado sin intervención
- [ ] `comprobar-despliegue` en rojo, y un despliegue fallido en el historial
- [ ] Una MR `revert:` fusionada y el entorno sano

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `ProgressDeadlineExceeded` en lugar del análisis | El pod no llegó a arrancar: casi siempre, la imagen no existe | `kubectl -n biblioteca get pods`; reintenta el job `imagen` de `app` y repite `comprobar-despliegue` |
| El canario malo pasa | El análisis pregunta a `app`, o el selector de `app-canario` no tiene hash | Práctica 03, paso 2 |
| `publicar: command not found` | Terminal nueva | Copia la función de la práctica 03 |
| Las pruebas de `app` fallan | Cambiaste `calcularMulta` en lugar de la ruta | El error de esta práctica va en `src/http.ts` |
| El job `lint` se queja de una importación | No quitaste `calcularMulta` de `http.ts` | Bórrala |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 03 — El canario](03-el-canario.md) | [Proyecto de la semana](../3-proyecto/README.md) |
