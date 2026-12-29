# Práctica 02 — Flux sincroniza

> Vas a borrar un `kubectl apply` de tu vida. Lo que fusionas en `main` aparece en el clúster, y lo que tocas a mano desaparece solo.

**Duración estimada**: 55 min
**Prerrequisitos**: Práctica 01 · Teorías [03](../1-teoria/03-flux.md) y [04](../1-teoria/04-lo-que-no-va-en-git.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 1 | `app` con un servidor HTTP propio, en una imagen |
| 2 | El clúster autorizado a bajar esa imagen |
| 3 | Flux instalado, leyendo `infra/gitops` |
| 4 | `app` desplegada por una MR |
| 5 | Un cambio a mano que Flux deshace |

---

## Paso 1: `app` se sirve sola

**Por qué**: en la Semana 14 el servidor HTTP lo ponía la máquina de destino. En Kubernetes no hay máquina que lo ponga: la imagen tiene que arrancar algo que escuche.

En tu clon de `app`, en una rama `servidor-http`:

```bash
cd /ruta/a/tus/clones/app && git switch main && git pull && git switch -c servidor-http

cat > src/servidor.ts <<'EOF'
// Servidor de app dentro del clúster (Semana 25). En el destino por SSH lo ponía la máquina.
import { createServer } from 'node:http';
import atender from './http.ts';

const desplegado = new Date().toISOString();

const servidor = createServer((req, res) => {
  const url = new URL(req.url ?? '/', 'http://app');
  atender(req, res, {
    entorno: process.env.ENTORNO ?? 'local',
    sha: process.env.VERSION ?? 'sin-version',
    desplegado,
    ruta: url.pathname,
    url,
  }).catch((e: Error) => {
    console.error(e.message);
    res.writeHead(500, { 'content-type': 'application/json' });
    res.end('{"error":"interno"}\n');
  });
});

servidor.listen(8080, () => console.log('app escucha en 8080'));
// Kubernetes avisa con SIGTERM antes de retirar el pod: se termina lo que está en curso.
process.on('SIGTERM', () => servidor.close());
EOF
```

En `src/http.ts`, importa la función y añade una ruta antes del 404:

```ts
import { calcularMulta } from './prestamos.ts';
```

```ts
  if (d.ruta === '/multa') {
    const dias = Number(d.url.searchParams.get('dias') ?? 0);
    return responder(200, { dias, multa: calcularMulta(dias), sha: d.sha });
  }
```

En el `Dockerfile`, cambia el `CMD` y sube la base:

```dockerfile
FROM node:22.24.0-alpine3.25@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400
```

```dockerfile
EXPOSE 8080
CMD ["node", "--experimental-strip-types", "src/servidor.ts"]
```

Cambia también la etiqueta de Node en `.gitlab-ci.yml`, y revisa `.trivyignore.yaml`: con esta base sobran las excepciones de la anterior y queda una CVE alta de `busybox`, la CVE-2026-124747. Está en `wget` al reanudar una descarga por FTP, que `app` no hace. Escribe la excepción con su motivo y su fecha, como en la Semana 20.

```bash
git add -A src Dockerfile .gitlab-ci.yml .trivyignore.yaml
git commit -m "feat: app responde por HTTP en el puerto 8080"
git push -u origin servidor-http -o merge_request.create -o merge_request.target=main
```

Fusiona en verde y espera al job `imagen` de `main`.

**Verifica**:

```bash
P=$(printf '%s' "$PROYECTO" | jq -sRr @uri)
SHA=$(glab api "projects/$P/repository/branches/main" | jq -r .commit.short_id)
REPO=$(glab api "projects/$P/registry/repositories" | jq --arg r "$PROYECTO" '.[] | select(.path == $r) | .id')
glab api "projects/$P/registry/repositories/$REPO/tags/$SHA" | jq -r .location
```

Si la etiqueta no existe, el job `imagen` falló o no ha acabado. **No sigas con un SHA sin imagen.**

---

## Paso 2: Que el clúster pueda bajarla

**Por qué**: hay tres obstáculos. El nodo no sabe qué es `localhost:5050`, el registry pide credenciales, y las reparte en `localhost:8888`, que dentro del nodo es el propio nodo. El tercero lo resuelve un puente que declararás en el paso 3.

El espejo, en los dos nodos:

```bash
cat > ~/.config/k3d/registries-bootcamp.yaml <<'EOF'
mirrors:
  docker.io:
    endpoint: ["http://registry-cache:5000"]
  localhost:5050:
    endpoint: ["http://gitlab:5050"]
EOF
for n in server-0 agent-0; do
  docker cp ~/.config/k3d/registries-bootcamp.yaml k3d-bootcamp-$n:/etc/rancher/k3s/registries.yaml
done
k3d cluster stop bootcamp && k3d cluster start bootcamp
```

La credencial, de solo lectura y solo del registry:

```bash
kubectl create namespace biblioteca
curl -sS --fail-with-body -X POST -H "PRIVATE-TOKEN: $GITLAB_TOKEN" "$GITLAB_URL/api/v4/projects/$P/deploy_tokens" \
  --data 'name=k3d-bootcamp&username=k3d&scopes[]=read_registry' \
  | jq -r .token | ( read -r T; kubectl -n biblioteca create secret docker-registry registro-gitlab \
      --docker-server=localhost:5050 --docker-username=k3d --docker-password="$T" )
kubectl -n biblioteca patch serviceaccount default -p '{"imagePullSecrets":[{"name":"registro-gitlab"}]}'
```

**Verifica**:

```bash
docker exec k3d-bootcamp-agent-0 cat /etc/rancher/k3s/registries.yaml
kubectl -n biblioteca get secret registro-gitlab -o jsonpath='{.type}{"\n"}'
glab api "projects/$P/deploy_tokens" | jq -c '.[] | {name, scopes, revoked}'
```

---

## Paso 3: Flux

**Por qué**: Flux son dos controladores. Uno baja el repositorio; el otro aplica lo que encuentra. Sus propios manifiestos viven en el repositorio que vigilan, así que a partir de aquí también se actualizan por MR.

```bash
cd /ruta/a/tus/clones/gitops && git switch main && git pull && git switch -c flux
mkdir -p clusters/bootcamp/flux-system

docker run --rm ghcr.io/fluxcd/flux-cli:v2.10.2 install --export \
  --components=source-controller,kustomize-controller \
  > clusters/bootcamp/flux-system/gotk-components.yaml

cat > clusters/bootcamp/flux-system/gotk-sync.yaml <<EOF
# De dónde lee Flux y qué carpeta aplica primero.
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: gitops
  namespace: flux-system
spec:
  interval: 1m
  url: http://gitlab:8888/$G/infra/gitops.git   # solo laboratorio: HTTP
  ref:
    branch: main
  secretRef:
    name: gitops-lectura
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: bootcamp
  namespace: flux-system
spec:
  interval: 10m
  sourceRef:
    kind: GitRepository
    name: gitops
  path: ./clusters/bootcamp
  prune: true
EOF

cat > clusters/bootcamp/puente-gitlab.yaml <<'EOF'
# Solo laboratorio. GitLab reparte los tokens del registry en http://localhost:8888, que dentro de un
# nodo es el propio nodo. Este puente lleva ese puerto al contenedor de GitLab.
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: puente-gitlab
  namespace: kube-system
spec:
  selector:
    matchLabels: {app: puente-gitlab}
  template:
    metadata:
      labels: {app: puente-gitlab}
    spec:
      hostNetwork: true
      dnsPolicy: Default
      containers:
        - name: nc
          image: alpine:3.24.2@sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6
          command: [nc, -lk, -s, 127.0.0.1, -p, "8888", -e, nc, gitlab, "8888"]
          resources:
            requests: {cpu: 5m, memory: 8Mi}
            limits: {memory: 32Mi}
EOF

git add clusters && git commit -m "feat: Flux sincroniza el clúster desde este repositorio"
git push -u origin flux -o merge_request.create -o merge_request.target=main
```

Fusiona. Después, **el último `kubectl apply`**: alguien tiene que instalar a quien instala.

```bash
kubectl apply --server-side -f clusters/bootcamp/flux-system/gotk-components.yaml
kubectl -n flux-system wait deploy --all --for=condition=Available --timeout=5m

curl -sS --fail-with-body -X POST -H "PRIVATE-TOKEN: $GITLAB_TOKEN" "$GITLAB_URL/api/v4/projects/$GO/deploy_tokens" \
  --data 'name=flux&username=flux&scopes[]=read_repository' \
  | jq -r .token | ( read -r T; kubectl -n flux-system create secret generic gitops-lectura \
      --from-literal=username=flux --from-literal=password="$T" )

kubectl apply -f clusters/bootcamp/flux-system/gotk-sync.yaml
```

**Verifica**, al cabo de un minuto:

```bash
kubectl -n flux-system get gitrepositories,kustomizations
kubectl -n kube-system get daemonset puente-gitlab
```

Las dos primeras filas en `READY True`, con el SHA de `main`. Y un `DaemonSet` que tú no has aplicado: lo ha creado Flux.

---

## Paso 4: `app` llega por una MR

**Por qué**: es la primera vez que nadie despliega. Tú describes; Flux compara y aplica.

```bash
git switch main && git pull && git switch -c app
mkdir -p apps/app

cat > clusters/bootcamp/app.yaml <<'EOF'
# app de la biblioteca: Flux aplica apps/app y corrige lo que se toque a mano.
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: app
  namespace: flux-system
spec:
  interval: 1m
  sourceRef:
    kind: GitRepository
    name: gitops
  path: ./apps/app
  prune: true
EOF

cat > apps/app/kustomization.yaml <<'EOF'
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: biblioteca
resources:
  - despliegue.yaml
  - servicio.yaml
EOF

cat > apps/app/servicio.yaml <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: app
spec:
  selector: {app: app}
  ports: [{port: 80, targetPort: 8080}]
EOF

echo "$SHA"        # no puede estar vacío
cat > apps/app/despliegue.yaml <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
spec:
  replicas: 4
  selector:
    matchLabels: {app: app}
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

git add clusters apps && git commit -m "feat: despliega app en el clúster"
git push -u origin app -o merge_request.create -o merge_request.target=main
```

Fusiona y no toques nada.

**Verifica**:

```bash
kubectl -n flux-system get kustomization app
kubectl -n biblioteca get pods
kubectl -n biblioteca run prueba --rm -i --restart=Never --quiet --image=alpine:3.24.2 -- \
  sh -c 'wget -qO- http://app/salud; wget -qO- "http://app/multa?dias=4"'
```

Cuatro pods `Running` y `{"dias":4,"multa":2,"sha":"…"}`, con tu SHA.

> [!WARNING]
> `READY True` en la `Kustomization` significa «aplicado», no «funciona». En el ensayo, los cuatro pods estaban en `CrashLoopBackOff` y Flux seguía en verde. Mirar si funciona es trabajo de la práctica 03.

---

## Paso 5: La mano que Flux aparta

**Por qué**: en la Semana 24 una deriva se investigaba antes de corregirla. Aquí se corrige sola, y conviene que lo veas antes de que te pase en una urgencia.

```bash
kubectl -n biblioteca scale deployment app --replicas=1
date +%T
until [ "$(kubectl -n biblioteca get deployment app -o jsonpath='{.spec.replicas}')" = 4 ]; do sleep 2; done
date +%T
```

**Verifica**: vuelve a 4 en un minuto como mucho, que es el `interval` de `clusters/bootcamp/app.yaml`.

Si algún día necesitas parar a Flux para investigar, no lo desinstales: `kubectl -n flux-system patch kustomization app --type merge -p '{"spec":{"suspend":true}}'`. Y apúntate volver a ponerlo en `false`.

---

## ✅ Resultado esperado

- [ ] Una imagen de `app` que escucha en 8080
- [ ] Dos *deploy tokens*, cada uno con un solo permiso de lectura
- [ ] Flux en `READY True` con el SHA de `main`
- [ ] `app` con cuatro pods, sin ningún `kubectl apply` tuyo
- [ ] Un cambio a mano deshecho

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `authentication required` en el `GitRepository` | El *deploy token* es de otro proyecto o le falta `read_repository` | Bórralo y repite el bloque del paso 3 |
| `kustomization path not found` | La MR de Flux no está en `main` | Fusiónala |
| `ImagePullBackOff` con `not found` | Ese SHA no tiene imagen | Reintenta el job `imagen` de `app` |
| `ImagePullBackOff` con `localhost:8888: connection refused` | Falta el puente | `kubectl -n kube-system get ds puente-gitlab` |
| `ImagePullBackOff` con `localhost:5050: connection refused` | El espejo no se aplicó | Paso 2: copia el archivo y reinicia el clúster |
| `CrashLoopBackOff` sin error en el log | Imagen anterior al paso 1: lista los módulos y termina | Usa el SHA de después de fusionar |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 01 — El agente](01-el-agente.md) | [Práctica 03 — El canario](03-el-canario.md) |
