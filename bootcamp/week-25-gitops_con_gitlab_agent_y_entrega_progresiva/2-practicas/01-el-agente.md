# Práctica 01 — El agente

> Tu clúster no tiene ningún puerto abierto hacia fuera, y al acabar esta práctica un pipeline sabe qué corre dentro. Lo verá todo menos los secretos.

**Duración estimada**: 50 min
**Prerrequisitos**: Semana 24, con `infra/gitops` creado · Teorías [01](../1-teoria/01-quien-aplica.md) y [02](../1-teoria/02-el-agente.md)

---

## Contexto

| Paso | Qué deja hecho |
|---|---|
| 0 | El clúster en marcha y tus variables |
| 1 | La configuración del agente, en Git |
| 2 | El agente registrado y su token en el clúster |
| 3 | El agente instalado con permisos de lectura |
| 4 | Un job que mira el clúster por el túnel |

---

## Paso 0: El clúster y las variables

**Por qué**: esta semana escribes en dos proyectos y en el clúster. Con todo en un archivo, cada terminal empieza igual.

```bash
k3d cluster start bootcamp

cat > ~/.bc-gitlab-s25 <<'EOF'
source ~/.bc-gitlab
G="${PROYECTO%%/*}"
GO="$G%2Finfra%2Fgitops"
export KUBECONFIG="$HOME/.config/k3d/kubeconfig-bootcamp.yaml"
EOF
chmod 600 ~/.bc-gitlab-s25
source ~/.bc-gitlab-s25
```

**Verifica**:

```bash
kubectl get nodes
glab api "projects/$GO" | jq '{path_with_namespace, visibility}'
helm version --short
```

Dos nodos `Ready` e `infra/gitops` en `private`. Usas el Helm de la Semana 16.

> [!NOTE]
> No levantes `observabilidad` esta semana. Si `ha` sigue arriba y tu máquina va justa, mira [los perfiles](../../../docs/perfiles-de-laboratorio.md).

---

## Paso 1: La configuración, en Git

**Por qué**: el agente lee de su proyecto quién puede usarlo. Ese permiso pasa por una MR, como cualquier otro cambio.

```bash
cd /ruta/a/tus/clones
git clone "$GITLAB_URL/$G/infra/gitops.git" && cd gitops
git switch -c agente
mkdir -p .gitlab/agents/bootcamp

cat > .gitlab/agents/bootcamp/config.yaml <<EOF
# Quién puede usar el túnel del agente "bootcamp".
ci_access:
  projects:
    - id: $G/infra/gitops
      default_namespace: biblioteca
user_access:
  access_as:
    agent: {}
  projects:
    - id: $G/infra/gitops
EOF

git add .gitlab && git commit -m "feat: registra la configuración del agente bootcamp"
git push -u origin agente -o merge_request.create -o merge_request.target=main
```

Fusiona la MR cuando el pipeline esté en verde.

**Verifica**:

```bash
glab api "projects/$GO/repository/files/.gitlab%2Fagents%2Fbootcamp%2Fconfig.yaml/raw?ref=main"
```

El nombre de la carpeta, `bootcamp`, es el nombre que tendrá el agente. Tienen que coincidir.

---

## Paso 2: Registrarlo

**Por qué**: el registro crea la identidad del agente, y el token es su única credencial. Va de GitLab al clúster sin pasar por tu disco ni por tu pantalla.

```bash
AID=$(glab api -X POST "projects/$GO/cluster_agents" -f name=bootcamp | jq -r .id)
echo "agente $AID"

kubectl create namespace gitlab-agent
glab api -X POST "projects/$GO/cluster_agents/$AID/tokens" -f name=k3d-bootcamp \
  | jq -rj .token \
  | kubectl -n gitlab-agent create secret generic agente-token --from-file=token=/dev/stdin
```

**Verifica**, sin mostrar el valor:

```bash
kubectl -n gitlab-agent get secret agente-token -o json | jq '.data.token | @base64d | length'
TID=$(glab api "projects/$GO/cluster_agents/$AID/tokens" | jq '.[0].id')
glab api "projects/$GO/cluster_agents/$AID/tokens/$TID" | jq '{name, status, last_used_at}'
```

Una longitud mayor que cero, y un token `active` con `last_used_at` en `null`: nadie lo ha usado todavía. Se pide el token por su `id` porque la lista no trae esa fecha.

---

## Paso 3: Instalarlo con lo justo

**Por qué**: por defecto, el chart da al agente `cluster-admin`. Con ese permiso, quien controle un pipeline de `infra/gitops` controla el clúster. Aquí solo necesita leer: escribir será trabajo de Flux.

```bash
helm upgrade --install bootcamp gitlab-agent \
  --repo https://charts.gitlab.io --version 2.33.0 \
  --namespace gitlab-agent \
  --set config.kasAddress=ws://gitlab:8888/-/kubernetes-agent/ \
  --set config.secretName=agente-token \
  --set replicas=1 \
  --set rbac.useExistingRole=view \
  --set config.operational_container_scanning.enabled=false \
  --wait --timeout 10m
```

`ws://gitlab:8888` es GitLab visto desde la red del compose. En producción sería `wss://`, con TLS.

El rol `view` no deja al agente guardar su propio turno de líder. Dale ese permiso, y solo en su *namespace*:

```bash
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: {name: agente-lider, namespace: gitlab-agent}
rules:
  - apiGroups: [coordination.k8s.io]
    resources: [leases]
    verbs: [get, create, update]
  - apiGroups: [""]
    resources: [events]
    verbs: [create, patch]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: agente-lider, namespace: gitlab-agent}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: agente-lider}
subjects: [{kind: ServiceAccount, name: bootcamp-gitlab-agent, namespace: gitlab-agent}]
EOF
```

**Verifica**:

```bash
kubectl -n gitlab-agent get pods
kubectl -n gitlab-agent logs -l app.kubernetes.io/name=gitlab-agent --tail=20 | jq -r .msg
glab api "projects/$GO/cluster_agents/$AID/tokens/$TID" | jq .last_used_at
kubectl get clusterrolebinding -o wide | grep bootcamp
```

El pod en `Running`, un `Successfully acquired lease` en el log, una fecha en `last_used_at` y un único enlace, a `ClusterRole/view`. En la web, **Operate → Kubernetes clusters** enseña el agente como *Connected*.

---

## Paso 4: Un job que mira el clúster

**Por qué**: el pipeline va a necesitar saber si un despliegue ha ido bien. Antes de construir sobre el túnel, comprueba qué deja ver y qué no.

```bash
git switch main && git pull && git switch -c prueba-tunel
cat >> .gitlab-ci.yml <<'EOF'

tunel:
  stage: test
  image: alpine:3.24.2@sha256:294b683cb724975bec92580e1e685676bd4b50bda910ddb8c51d4cabeaec77e6
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
  script:
    - apk add --no-cache -q curl jq
    - TOKEN=$(awk '/token:/ {print $2}' "$KUBECONFIG" | tr -d '"')
    - API=http://gitlab:8888/-/kubernetes-agent/k8s-proxy        # solo laboratorio: sin TLS
    - 'k() { curl -sS -H "Authorization: Bearer $TOKEN" "$API/$1"; }'
    - k version | jq -r .gitVersion
    - k api/v1/namespaces/gitlab-agent/pods | jq -r '.items[].metadata.name'
    - k api/v1/namespaces/gitlab-agent/secrets | jq -c '{code, message}'
EOF
git commit -am "test: mira el clúster por el túnel"
git push -u origin prueba-tunel -o merge_request.create -o merge_request.target=main
```

GitLab pone `$KUBECONFIG` en cada job de los proyectos que autoriza `ci_access`. No la has creado tú, y no hay ningún token guardado en variables.

**Verifica**, en el log de `tunel`:

```text
v1.35.10+k3s1
bootcamp-gitlab-agent-v2-…
{"code":403,"message":"secrets is forbidden: User \"system:serviceaccount:gitlab-agent:bootcamp-gitlab-agent\" cannot list resource \"secrets\" …"}
```

Lee el 403: el job actúa **como el agente**. Lo que el agente no puede, el pipeline tampoco.

> [!IMPORTANT]
> ¿Por qué `curl` y no `kubectl`? `kubectl` no envía credenciales por HTTP sin cifrar, y responde `You must be logged in to the server`. Es una protección, y hace bien. Con GitLab en HTTPS bastaría `kubectl config use-context $G/infra/gitops:bootcamp`, que es lo que verás en la documentación.

Cierra la MR **sin fusionar** y borra la rama. Era una prueba.

---

## ✅ Resultado esperado

- [ ] `config.yaml` en `main`
- [ ] Agente *Connected*, con rol `view`
- [ ] Token solo en el clúster
- [ ] Un job que leyó la versión del clúster y recibió 403 al pedir secretos

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `Error: repo gitlab not found` | Usaste `gitlab/gitlab-agent` sin añadir el repositorio | El comando del paso 3 lleva `--repo`: no hace falta añadirlo |
| `agent-1-lock is forbidden` en el log | Falta el `Role` de *leases* | El segundo bloque del paso 3 |
| El agente no conecta | Dirección equivocada, o el clúster está fuera de `bc-gitlab-network` | `kasAddress` con `gitlab`, no `localhost`; Semana 16, práctica 01, paso 3 |
| `$KUBECONFIG` vacío en el job | El proyecto no está en `ci_access`, o `config.yaml` no llegó a `main` | Paso 1 |
| `connection refused` a `localhost:8888` en el job | Usas la dirección que trae `$KUBECONFIG`, que dentro del job es el propio job | `http://gitlab:8888/-/kubernetes-agent/k8s-proxy` |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Teoría 07 — Volver atrás](../1-teoria/07-volver-atras.md) | [Práctica 02 — Flux sincroniza](02-flux-sincroniza.md) |
