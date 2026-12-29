# Práctica 03 — El canario

> La próxima versión de `app` la probará uno de cada cuatro usuarios, durante menos de un minuto, mientras alguien le pregunta cinco veces si sabe multiplicar.

**Duración estimada**: 70 min
**Prerrequisitos**: Práctica 02 · Teorías [05](../1-teoria/05-entrega-progresiva.md) y [06](../1-teoria/06-el-analisis-decide.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | Argo Rollouts, instalado por Flux |
| 2 | `app` convertida en `Rollout`, con su análisis |
| 3 | Un job que espera al canario y lo registra como despliegue |
| 4 | Una versión buena que llega al 100 % por fases |

---

## Paso 1: Argo Rollouts

**Por qué**: un `Deployment` cambia todos los pods y solo mira si arrancan. Para parar a mitad y preguntar hace falta otro controlador. Va en su propia MR: sin sus tipos instalados, el clúster no sabría qué es un `Rollout`.

```bash
source ~/.bc-gitlab-s25
cd /ruta/a/tus/clones/gitops && git switch main && git pull && git switch -c argo-rollouts
mkdir -p infraestructura/argo-rollouts

cat > infraestructura/argo-rollouts/namespace.yaml <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: argo-rollouts
EOF

cat > infraestructura/argo-rollouts/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: argo-rollouts
resources:
  - namespace.yaml
  - https://github.com/argoproj/argo-rollouts/releases/download/v1.11.0/install.yaml
EOF

cat > clusters/bootcamp/argo-rollouts.yaml <<'EOF'
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: argo-rollouts
  namespace: flux-system
spec:
  interval: 1h
  retryInterval: 1m
  sourceRef:
    kind: GitRepository
    name: gitops
  path: ./infraestructura/argo-rollouts
  prune: true
  wait: true
EOF

git add clusters infraestructura && git commit -m "feat: instala Argo Rollouts"
git push -u origin argo-rollouts -o merge_request.create -o merge_request.target=main
```

Fusiona.

**Verifica**:

```bash
kubectl -n flux-system get kustomization argo-rollouts
kubectl -n argo-rollouts get pods
kubectl get crd | grep argoproj
```

`READY True`, un pod `Running` y, entre los tipos, `rollouts` y `analysistemplates`. Aquí `wait: true` hace que `READY` sí signifique que el controlador funciona.

---

## Paso 2: De `Deployment` a `Rollout`

**Por qué**: el `Rollout` lleva la misma plantilla de pod que tu `Deployment`, más los pasos. Lo nuevo de verdad es el análisis: una pregunta de negocio con una sola respuesta correcta.

```bash
git switch main && git pull && git switch -c canario
SHA=$(grep -oE '[0-9a-f]{8}$' <(grep 'image:' apps/app/despliegue.yaml)); echo "$SHA"
git rm -q apps/app/despliegue.yaml apps/app/servicio.yaml

cat > apps/app/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: biblioteca
resources:
  - rollout.yaml
  - servicios.yaml
  - analisis.yaml
EOF

cat > apps/app/analisis.yaml <<'EOF'
# Pregunta que decide el canario: ¿cuatro días de retraso siguen costando 2 euros?
apiVersion: argoproj.io/v1alpha1
kind: AnalysisTemplate
metadata:
  name: multa-correcta
spec:
  metrics:
    - name: multa
      initialDelay: 10s        # da tiempo a que el Service apunte al canario
      count: 5
      interval: 10s
      failureLimit: 1
      consecutiveErrorLimit: 1
      successCondition: result == 2
      provider:
        web:
          url: http://app-canario.biblioteca.svc/multa?dias=4
          jsonPath: "{$.multa}"
EOF

cat > apps/app/servicios.yaml <<'EOF'
# app: todos los pods. app-estable y app-canario: Argo Rollouts les pone el selector de cada versión.
apiVersion: v1
kind: Service
metadata:
  name: app
spec:
  selector: {app: app}
  ports: [{port: 80, targetPort: 8080}]
---
apiVersion: v1
kind: Service
metadata:
  name: app-estable
  annotations:
    kustomize.toolkit.fluxcd.io/ssa: IfNotPresent   # Flux lo crea y no lo vuelve a tocar
spec:
  selector: {app: app}
  ports: [{port: 80, targetPort: 8080}]
---
apiVersion: v1
kind: Service
metadata:
  name: app-canario
  annotations:
    kustomize.toolkit.fluxcd.io/ssa: IfNotPresent   # Flux lo crea y no lo vuelve a tocar
spec:
  selector: {app: app}
  ports: [{port: 80, targetPort: 8080}]
EOF

cat > apps/app/rollout.yaml <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Rollout
metadata:
  name: app
spec:
  replicas: 4
  revisionHistoryLimit: 2
  progressDeadlineSeconds: 120   # un pod que no arranca en dos minutos no va a arrancar
  progressDeadlineAbort: true
  selector:
    matchLabels: {app: app}
  strategy:
    canary:
      stableService: app-estable
      canaryService: app-canario
      maxSurge: 1
      maxUnavailable: 0
      steps:
        - setWeight: 25
        - analysis:
            templates: [{templateName: multa-correcta}]
        - setWeight: 50
        - pause: {duration: 30s}
  template:
    metadata:
      labels: {app: app}
    spec:
      containers:
        - name: app
          image: localhost:5050/plataforma-biblioteca/app:$SHA
          env:
            - {name: ENTORNO, value: k3d}
            - {name: VERSION, value: "$SHA"}
          ports: [{containerPort: 8080}]
          readinessProbe:
            httpGet: {path: /salud, port: 8080}
            periodSeconds: 5
          resources:
            requests: {cpu: 10m, memory: 48Mi}
            limits: {memory: 128Mi}
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            runAsNonRoot: true
            runAsUser: 1000
            capabilities: {drop: [ALL]}
EOF
```

Tres detalles que no son adorno:

| Línea | Sin ella |
|---|---|
| `ssa: IfNotPresent` en dos Services | Argo Rollouts les pone el selector de cada versión, y Flux se lo quita cada minuto. El análisis acabaría preguntando a pods estables, y aprobaría cualquier cosa |
| `progressDeadlineAbort: true` | Una imagen que no existe deja el canario esperando diez minutos |
| `initialDelay: 10s` | La primera medida puede llegar antes de que el Service apunte al canario |

```bash
git add -A apps && git commit -m "feat: app se despliega por canario"
git push -u origin canario -o merge_request.create -o merge_request.target=main
```

Fusiona.

**Verifica**, pasado un par de minutos:

```bash
kubectl -n biblioteca get rollout,deployment,pods
kubectl -n biblioteca get svc -o json | jq -c '.items[] | [.metadata.name, .spec.selector]'
```

El `Rollout` con 4 de 4, ningún `Deployment` (Flux lo ha borrado: `prune`), y `rollouts-pod-template-hash` en el selector de `app-estable` y `app-canario`, pero no en el de `app`. Repite el segundo comando un minuto después: el hash sigue ahí.

La primera versión no hace canario: no hay con qué compararla.

---

## Paso 3: El pipeline espera el resultado

**Por qué**: el pipeline ya no despliega, pero quien fusiona quiere saber cómo acabó. El job pregunta al clúster por el túnel, y GitLab lo apunta como despliegue del entorno `k3d`.

```bash
git switch main && git pull && git switch -c comprobar
mkdir -p scripts
cat > scripts/comprobar-despliegue.sh <<'EOF'
#!/bin/sh
# Espera a que Flux aplique este commit y a que el canario termine. Falla si se aborta.
# Lo ejecuta el job comprobar-despliegue: necesita KUBECONFIG (lo pone el agente), curl y jq.
set -eu
KAS=${KAS:-http://gitlab:8888/-/kubernetes-agent/k8s-proxy}   # solo laboratorio: HTTP
TOKEN=$(awk '/token:/ {print $2}' "$KUBECONFIG" | tr -d '"')
k() { curl -sS --fail-with-body -H "Authorization: Bearer $TOKEN" "$KAS/apis/$1"; }

echo "Espero a que Flux aplique $CI_COMMIT_SHORT_SHA"
until k kustomize.toolkit.fluxcd.io/v1/namespaces/flux-system/kustomizations/app \
  | jq -e --arg r "main@sha1:$CI_COMMIT_SHA" '.status.lastAppliedRevision == $r' > /dev/null; do sleep 5; done

antes=
while :; do
  r=$(k argoproj.io/v1alpha1/namespaces/biblioteca/rollouts/app)
  ahora=$(echo "$r" | jq -r '"\(.status.phase) paso \(.status.currentStepIndex // 0)/\(.spec.strategy.canary.steps | length) \(.status.message // "")"')
  [ "$ahora" = "$antes" ] || echo "$(date +%T) $ahora"
  antes=$ahora
  if echo "$r" | jq -e '.status.observedGeneration == (.metadata.generation | tostring)' > /dev/null; then
    case $ahora in
      Healthy*) echo "✅ $CI_COMMIT_SHORT_SHA desplegado"; exit 0 ;;
      Degraded*) echo "❌ El canario se ha abortado. El clúster sigue en la versión estable: revierte la MR."; exit 1 ;;
    esac
  fi
  sleep 5
done
EOF
```

En `.gitlab-ci.yml`, cambia `stages` y añade el job:

```yaml
stages: [test, desplegar]
```

```yaml
comprobar-despliegue:
  stage: desplegar
  image: alpine:3.24.2@sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      changes: [apps/app/**/*, scripts/comprobar-despliegue.sh]
  timeout: 10 minutes
  environment:
    name: k3d
    kubernetes:
      agent: plataforma-biblioteca/infra/gitops:bootcamp
      dashboard:
        namespace: biblioteca
  before_script:
    - apk add --no-cache -q curl jq
  script:
    - sh scripts/comprobar-despliegue.sh
```

Si tu grupo no es `plataforma-biblioteca`, cambia la ruta del agente.

```bash
git add -A && git commit -m "feat: el pipeline espera al canario"
git push -u origin comprobar -o merge_request.create -o merge_request.target=main
```

**Verifica**, tras fusionar, en el pipeline de `main`:

```text
Espero a que Flux aplique 1a913ec7
06:43:28 Healthy paso 4/4
✅ 1a913ec7 desplegado
```

Y en **Operate → Environments → k3d**, el panel con los pods de `biblioteca`. Los ves a través del agente: es lo que abriste con `user_access`.

---

## Paso 4: Una versión buena

**Por qué**: antes de confiar en una alarma, comprueba que calla cuando todo va bien.

En `app`, en una rama `moneda`, añade la moneda a la respuesta de `/multa`:

```ts
    return responder(200, { dias, multa: calcularMulta(dias), moneda: 'EUR', sha: d.sha });
```

Fusiona, espera al job `imagen` y publica:

```bash
publicar() {   # publicar <sha nuevo>: cambia image y VERSION, y abre la MR
  local viejo; viejo=$(grep -oE '[0-9a-f]{8}$' <(grep 'image:' apps/app/rollout.yaml))
  git switch main && git pull && git switch -c "app-$1"
  sed -i "s/$viejo/$1/g" apps/app/rollout.yaml && git diff --stat
  git commit -am "feat: publica app $1"
  git push -u origin "app-$1" -o merge_request.create -o merge_request.target=main
}
P=$(printf '%s' "$PROYECTO" | jq -sRr @uri)
publicar "$(glab api "projects/$P/repository/branches/main" | jq -r .commit.short_id)"
```

Antes de fusionar, deja esto en otra terminal:

```bash
source ~/.bc-gitlab-s25
while sleep 4; do
  kubectl -n biblioteca get rollout app -o jsonpath='{.status.phase} paso {.status.currentStepIndex}  '
  kubectl -n biblioteca get rs -o json | jq -rc '[.items[] | select(.spec.replicas > 0) | "\(.metadata.name)=\(.status.readyReplicas // 0)"] | join("  ")'
done
```

**Verifica**:

```text
Healthy paso 4  app-675d648b6=4
Progressing paso 0  app-5f75ccb496=1  app-675d648b6=3
Progressing paso 1  app-5f75ccb496=1  app-675d648b6=3
Paused paso 3  app-5f75ccb496=2  app-675d648b6=2
Healthy paso 4  app-5f75ccb496=4
```

Un pod nuevo, análisis, dos, treinta segundos, cuatro. Unos dos minutos en total. Las cinco medidas quedan guardadas:

```bash
kubectl -n biblioteca get analysisrun -o json \
  | jq -c '.items | sort_by(.metadata.creationTimestamp)[-1] | [.status.phase, [.status.metricResults[].measurements[].value]]'
```

`["Successful",["2","2","2","2","2"]]`, y `comprobar-despliegue` en verde.

---

## ✅ Resultado esperado

- [ ] Argo Rollouts instalado sin `kubectl apply`
- [ ] `app` como `Rollout`, y el selector del canario estable durante más de un minuto
- [ ] Entorno `k3d` con su panel
- [ ] Un canario completo, con cinco medidas correctas

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `no matches for kind "Rollout"` en la `Kustomization` `app` | Argo Rollouts aún no está | Espera al paso 1: Flux reintenta solo |
| El hash aparece y desaparece del selector | Falta `ssa: IfNotPresent` **en el manifiesto**. Anotar el Service con `kubectl` no basta | Paso 2 |
| `argo-rollouts` no baja `install.yaml` | Sin acceso a GitHub desde el clúster | Descárgalo y guárdalo junto a `kustomization.yaml` |
| `comprobar-despliegue` acaba por tiempo en «Espero a que Flux…» | Otra MR entró detrás y Flux ya va por ella | Mira el job de la última |
| No sale `comprobar-despliegue` | La MR no tocó `apps/app/` ni el script | Es lo correcto: no había nada que desplegar |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — Flux sincroniza](02-flux-sincroniza.md) | [Práctica 04 — La versión mala](04-la-version-mala.md) |
