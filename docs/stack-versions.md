# 📦 Versiones del Stack

Todo el material se escribió y se comprobó contra estas versiones. Si algo no te funciona, lo primero que hay que descartar es una diferencia de versión.

_Última revisión: 23 de agosto de 2026 — auditoría completa de versiones y CVEs de todo el stack._

---

## Versiones fijadas

| Componente | Versión | Dónde se fija | Nota |
|---|---|---|---|
| **GitLab CE** | `19.5.9-ce.0` | `.env` → `GITLAB_VERSION` | Pinneada. No uses `latest` |
| **GitLab Runner** | `alpine-v19.5.4` | `.env` → `RUNNER_VERSION` | Misma serie que el servidor |
| Docker | 27.5+ | Tu máquina | |
| Docker Compose | 2.32+ | Tu máquina | El plugin `docker compose`, no `docker-compose` |
| Git | 2.46+ | Tu máquina | 2.34+ para firma SSH; 2.46 por comodidad |
| `glab` | 1.50+ | Tu máquina | CLI oficial de GitLab |
| `jq` | 1.7+ | Tu máquina | El autograding lo necesita |

### Dentro de la imagen de GitLab CE

No los instalas tú: vienen con Omnibus. Se listan porque el material los menciona.

| Componente | Versión en 19.5.9 |
|---|---|
| PostgreSQL | 17.12 |
| Redis | 7.2.16 |
| Nginx | 1.31.9 |
| Gitaly | La de la propia versión de GitLab |
| Puma / Sidekiq | Ídem |

Compruébalo en tu instancia:

```bash
docker compose exec gitlab gitlab-rake gitlab:env:info
```

---

## Herramientas por semana

Se instalan cuando la semana lo pide, no antes.

| Herramienta | Versión | Semana | Imagen o paquete | Para qué |
|---|---|:--:|---|---|
| Node.js (imagen de CI) | `22.23.3` | 09 | `node:22.23.3-alpine3.24` | Jobs `build`, `test` y `package` de `app` |
| Alpine (imagen de CI) | `3.24.2` | 09 | `alpine:3.24.2` | Jobs de utilidades (`gobernanza`) e imagen por defecto del runner |
| TypeScript | `7.0.2` | 09 | `devDependencies` de `app` | Comprobación de tipos en el job `build` |
| **kaniko** (fork mantenido) | `1.29.0` | 13 | `ghcr.io/osscontainertools/kaniko:v1.29.0-debug` | Componente `imagen`: construye sin privilegios |
| Node.js + OpenSSH (servicio `destino`) | `22.23.3` | 14 | `node:22.23.3-alpine3.24`, construida como `bc-gitlab-destino:1.0.0` | El destino de los despliegues de `staging`, `production` y las review apps |
| **Pandoc** | `3.11.0` | 14 | `pandoc/minimal:3.11.0-alpine` | Job `pages` de `app` |
| **k3d** | `5.9.0` | 16, 25 | binario, con su suma ([setup-entorno](setup-entorno.md#k3d-y-kubectl--desde-la-semana-16)) | Kubernetes local |
| **k3s** (nodos de k3d) | `v1.35.10-k3s1` | 16, 25 | `rancher/k3s:v1.35.10-k3s1`, con `--image` | La versión de Kubernetes del clúster `bootcamp`. Sin `--image`, k3d `5.9.0` usaría `v1.32.5` |
| `kubectl` | `v1.35.10` (vale 1.34-1.36) | 16, 25 | binario | Cliente de Kubernetes: una versión menor de distancia del clúster como mucho |
| **Helm** | `3.22.1` | 16, 25 | binario | Runner y agente en el clúster |
| **Chart `gitlab/gitlab-runner`** | `0.91.2` | 16 | `helm install … --version 0.91.2` | Instala el runner `19.2.2`, la misma versión que `RUNNER_VERSION` |
| **SeaweedFS** | `4.40` | 15 | `chrislusf/seaweedfs:4.40` | Servicio `cache-s3`: caché distribuida de los runners (`weed mini`) |
| **Docker** (cliente y daemon en el job) | `29.9.3` | 15 | `docker:29.9.3-cli`, servicio `docker:29.9.3-dind` | Job `probar-imagen` de `app`, en el runner `dind` |
| **Keycloak** | `26.8.2` | 18, 26 | `quay.io/keycloak/keycloak:26.8.2@sha256:c68e286cacd87b942ac1939a0a1481461109d6acd3a57dc496969a319a76bbf0`, perfil `sso` | Proveedor OIDC de la instancia. **Excepción** a "anterior a la última": 26.8.1 tiene CVE-2026-107889 (XSS en la página de login) y CVE-2026-107124 (`id_token_hint`), corregidas en 26.8.2 (publicada el 2026-11-05). Quay reconstruyó el tag el 2026-11-19, con menos de 7 días al fijarlo: se fija por el digest de la imagen del 2026-11-12. Al cambiarla, digest nuevo con 7 días o más |
| GitLab CE (instancia de ensayo) | `19.1.10-ce.0` → `19.2.4-ce.0` | 18 | `.env` → `ENSAYO_VERSION`, perfil `ensayo` | Versión de partida del ensayo de actualización. Una 19.1 cualquiera vale. El laboratorio principal no cambia. En la Semana 22 el mismo servicio arranca en la versión del respaldo, `19.5.9-ce.0` |
| **Semgrep** | `1.185.0` | 19 | `semgrep/semgrep:1.185.0@sha256:67518c174185a2043fdbed16c70631b79209499b3671178e7194379b48295a0d` | SAST con reglas propias, componente `seguridad` |
| **Gitleaks** | `8.30.0` | 19 | `zricethezav/gitleaks:v8.30.0@sha256:691af3c7c5a48b16f187ce3446d5f194838f91238f27270ed36eef6359a574d9` | Detección de secretos en el historial. `8.30.1` es la última publicada |
| **OSV-Scanner** | `2.7.0` | 19 | `ghcr.io/google/osv-scanner:v2.7.0@sha256:4f3b7e2c64b9d38a5febc5a7e4a3dfef1d1362f726dea7a2ef4762b46469fcd0` | Vulnerabilidades del lockfile |
| **Trivy** | `0.76.2` | 19 | `aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb` | Escaneo de la imagen. **Excepción** a "anterior a la última": `0.76.2` (publicada el 2026-11-05) reconstruye su propia imagen sobre Alpine 3.24.3 y corrige `musl` (CVE-2026-107891), `libcurl` (CVE-2026-92392, HIGH) y dependencias de Go; `0.76.1` las arrastra. Un escáner con CVE altas en su imagen tumbaría su propio umbral |
| `alpine` (imagen de prueba de `ci/componentes`) | `3.24.3` | 19 | `alpine:3.24.3` en `tests/imagen/Dockerfile` | `3.24.2` tiene la CVE alta de `musl`; `3.24.4` es la última |
| `node` (base de `app`) | `22.23.4-alpine3.24` | 19 | `Dockerfile` de `app` | `22.23.3` arrastra `musl` y `zlib` altas; `22.23.5` es la última |
| `node` (job `vigilar-respaldo`) | `22.23.4-alpine3.24` | 22 | `node:22.23.4-alpine3.24@sha256:0e1754758c2df4cfa3e68d59e2e1b7374bb7fd9ea6328eaaacf15cc934af8202` | La misma base que `app`. Comprobado el 2026-12-23: `22.23.5` arrastra las mismas CVE altas. El job solo ejecuta un script propio |
| `alpine` (copias de volúmenes) | `3.24.3` | 22 | `alpine:3.24.3@sha256:be2656061b536c1883c4034790e21d0a09c5aaaf51968b89368a3c0371ea2c9a` | Contenedor de un solo uso en las prácticas 03 y 04. Monta volúmenes con secretos: por eso va por digest |
| **Syft** | `1.57.1` | 20 | `anchore/syft:v1.57.1-debug@sha256:7ad39148c501522cec0b54eb160e3e3c26976aee0fc3eec20588d5f27d86f2b1` | SBOM de la imagen y del paquete, componente `seguridad`. Variante `-debug`: la normal no trae shell y un job de GitLab la necesita. Sin CVE altas |
| **Cosign** | `3.1.4` | 20 | `ghcr.io/sigstore/cosign/cosign:v3.1.4-dev@sha256:8af1a2cf9fba903fdfc6bdafdc25f7b13ef34ad722095543ea787fb96f7240c1` | Firma y atestación, componente `seguridad` y puerta de `infra/entornos`. Variante `-dev`: trae busybox (`sh`, `wget`). `3.1.5` (2026-11-24) tiene menos de 7 días. Arrastra 5 CVE altas de la biblioteca estándar de Go y `x/net`; no hay versión con 7 días que las corrija. Al pasar a `3.1.5`, volver a escanear |
| **Conftest / OPA** | `0.71.0` | 20, 24, 25 | `openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1` | Política como código (Rego v1). **Excepción documentada**: la imagen trae 1 CVE crítica y 16 altas en paquetes de Alpine y 7 altas en el binario de Go, y `0.71.1` las arrastra igual. Corre con `--network none` en local y solo lee archivos del job; por eso no pasa por Trivy. Al cambiarla, volver a escanear |
| **Terraform** | `1.17.2` | 24 | `hashicorp/terraform:1.17.2@sha256:6e9c1e647c31a960dc9b59e13272f9111d90010c10b717f77ffb324767660475` | La plataforma como código. `1.17.3` es la última. Escaneada el 2026-12-24: sin críticas, 13 altas en Alpine (OpenSSL y busybox) y 5 en el binario de Go. Se ejecuta en contenedores de un solo uso, sin puertos |
| **Provider `gitlabhq/gitlab`** | `19.5.0` | 24 | `.terraform.lock.hcl` | El de la versión de la instancia; `19.7.0` es la última. En CE falla `gitlab_project_container_tag_protection` |
| `node` (base de `app` en el clúster) | `22.24.0-alpine3.25` | 25 | `node:22.24.0-alpine3.25@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400` | Sustituye a `22.23.4-alpine3.24`, que arrastra 13 altas. Queda una, CVE-2026-124747 (`busybox`, `wget` por FTP), con excepción fechada |
| **GitLab agent** (`agentk`) | `19.5.0` | 25 | chart `gitlab-agent` `2.33.0` | El de la versión de la instancia. Escaneada el 2026-12-29: sin críticas, 12 altas en la biblioteca estándar de Go y `x/net`. No escucha hacia fuera y corre con el rol `view` |
| **Flux** | `2.10.2` | 25 | `ghcr.io/fluxcd/flux-cli:v2.10.2`; controladores `source` y `kustomize` `v1.10.3` | Publicada el 2026-12-10. La alta GHSA-mwcp-qpcg-fr7c está corregida desde la 2.9.4. Escaneados los dos controladores el 2026-12-29: sin críticas, altas de Alpine (OpenSSL, busybox, sqlite) sin versión que las corrija. La imagen de la CLI no se ha escaneado: solo genera YAML, en un contenedor de un solo uso |
| **Argo Rollouts** | `1.11.0` | 25 | `quay.io/argoproj/argo-rollouts:v1.11.0`, con su `install.yaml` | Publicada el 2026-12-09. **Excepción documentada**: 1 crítica sin arreglo publicado (CVE-2026-37236, `grpc-gateway` 1.16.0) y 2 altas. El controlador no publica ningún Service fuera del clúster, y aquí no se usa su panel. Al cambiarla, volver a escanear |
| **Prometheus** | `3.16.0` | 21 | `prom/prometheus:v3.16.0` | Métricas, y `promtool` en el pipeline de `infra/plataforma` (por digest) |
| **Alertmanager** | `0.35.0` | 21 | `prom/alertmanager:v0.35.0` | Entrega de alertas a GitLab, y `amtool` en el pipeline (por digest) |
| **Grafana** | `13.3.3` | 21 | `grafana/grafana:13.3.3` | Paneles. Corrige CVE-2026-88965, por la que la Semana 21 llevaba una excepción con `13.3.2`. Subida el 2026-12-23, con 15 días publicada; `13.3.4` salió el 2026-12-22 |
| **Loki** | `3.7.10` | 21 | `grafana/loki:3.7.10` | Logs centralizados |
| **Alloy** | `1.22.0` | 21 | `grafana/alloy:v1.22.0` | Recoge los logs de GitLab para Loki. Sustituye a Promtail, descontinuado |
| **PostgreSQL** (perfil `ha`) | `17.12` | 23 | `postgres:17.12-alpine3.24` | La base de Praefect y su réplica. **Excepción** a "anterior a la última": es la misma `17.12` que trae GitLab `19.5.9`, y la imagen de `17.11` arrastra 41 CVE altas en Alpine frente a 9. Las que quedan en `gosu` (1 crítica, 29 altas) son de la biblioteca de Go: solo se ejecuta al arrancar, sin red. Imagen publicada el 2026-12-16 |
| **PgBouncer** | `1.26.1-p1` | 23 | `edoburu/pgbouncer:v1.26.1-p1` | Punto fijo delante de PostgreSQL. La recompilación `p1` baja de 92 CVE altas a 13. Sin puertos en el host y en una red sin salida. Escaneada el 2026-12-24; `1.26.2` salió el 2026-12-17 |
| **Registry (cache)** | `2.8.3` | Todas | `registry:2.8.3` | Cache de Docker Hub, perfil `base` |

Las versiones **en negrita se fijaron y se auditaron el 23 de agosto de 2026** con las cuatro comprobaciones de más abajo: tag existente en el registro, CVEs consultadas en OSV y contrastadas con el aviso del propio proyecto cuando el feed no distinguía entre versiones. Cuando llegue la tanda de su semana hay que **repetir la auditoría**, no dar por buena la fecha. Las cuatro de la Semana 19 se re-auditaron el 24 de noviembre de 2026 y se fijaron por digest.

Las que van con `+` son herramientas del anfitrión que no entran en ninguna imagen del laboratorio; ahí la versión mínima basta y se pinnea en el momento de instalarlas.

> [!IMPORTANT]
> **Una herramienta que corre dentro de un job de CI no está exenta de pinado.** Es exactamente al revés: es la que más lo necesita, porque tiene acceso al código, a las variables del pipeline y al registro. Ver el caso de Trivy, aquí abajo.

### Tres hallazgos de la auditoría de agosto de 2026

**Trivy — compromiso de la cadena de suministro (marzo de 2026).** Unas credenciales robadas publicaron una release maliciosa: **binario `v0.69.4`** e **imágenes de Docker Hub `0.69.5` y `0.69.6`**, más `trivy-action` `0.0.1`-`0.34.2` y `setup-trivy` `0.2.0`-`0.2.5`. El código exfiltraba secretos del entorno de CI. `CVE-2026-33634` / `GHSA-69fq-xp46-6x23`. La entrada de OSV **no tiene evento `fixed`**, así que marca como afectada cualquier versión posterior; leyendo el aviso, la línea remediada empieza en `v0.69.2`/`v0.69.3` y sigue en las series posteriores, entre ellas la `0.76.2` que fija este bootcamp. Es el ejemplo con el que la Semana 20 explica por qué se pinnea por digest y no por tag.

**El stack de observabilidad estaba dos años atrasado.** El compose fijaba Prometheus `2.54.1`, Grafana `11.2.0` y Loki `3.2.0`, todas de mediados de 2024. La decisiva es Grafana: **`CVE-2024-9264`** es ejecución remota de código a través de las *SQL Expressions*, y se corrigió en **`11.2.1`** — es decir, la versión que fijaba el laboratorio era exactamente la afectada. Re-pinadas a `3.14.0`, `13.1.4` y `3.6.11`. El `registry:2` de la cache, que era un tag flotante de la serie 2.x, queda en `2.8.3`.

Dos avisos para la tanda de la Semana 21, cuando este perfil se levante de verdad:

- **Prometheus sube de major.** Resuelto en la Semana 21 (diciembre de 2026): el stack arrancó con Prometheus `3.16.0` y once objetivos en `up` contra GitLab `19.5.9`, sin cambios en los flags.
- **Promtail está descontinuado.** Resuelto en la Semana 21: el laboratorio migra a **Alloy** `1.22.0` y Loki sube a `3.7.10`. `monitoring/promtail-config.yml` se borró; su equivalente es `monitoring/alloy/config.alloy`.

**MinIO — sustituido por SeaweedFS.** La última release de la edición comunitaria es `RELEASE.2025-10-15T17-29-55Z`, de hace diez meses, y acumula avisos sin corregir. Dos son de omisión de autenticación: `CVE-2026-40344` y `CVE-2026-41145`, escritura de objetos arbitrarios en cualquier bucket sabiendo solo una clave de acceso —el `minioadmin` por defecto vale— sin firma válida y con prueba de concepto pública. **El arreglo salió solo en MinIO AIStor**, el producto comercial (`RELEASE.2026-04-11T03-20-12Z`); la edición libre sigue sin parche. Instalarlo en el laboratorio contradiría lo que enseña la Semana 19, así que la caché distribuida de la Semana 15 usa **SeaweedFS `4.40`** (Apache-2.0, API S3 compatible, sin CVEs conocidas). Si al llegar la Semana 15 MinIO ha publicado un parche comunitario, se reevalúa.

---

## Política de versiones

1. **Nunca `latest`. Nada, nunca.** Ni GitLab, ni el runner, ni las imágenes de los ejemplos de CI, ni un `docker run` de un solo uso. `latest` rompe el material sin avisar —un endpoint cambia de forma, una opción se mueve de sitio, una feature pasa de CE a Premium— y además **impide auditar CVEs por adelantado**: no puedes evaluar la seguridad de una versión que aún no sabes cuál será.
2. **El runner va en la misma serie que el servidor.** Un runner más nuevo que GitLab no está soportado; uno mucho más viejo pierde palabras clave del `.gitlab-ci.yml`.
3. **Las imágenes de terceros se pinnean por digest en los pipelines.** La Semana 20 explica por qué un tag no es un identificador.
4. **Lo volátil va fechado.** Cualquier afirmación sobre precios, tiers o disponibilidad de una feature lleva la fecha de comprobación.

### Los tres repos comparten versión

Esta versión no es solo del bootcamp. Hay tres repositorios que corren GitLab CE
y **los tres van a la misma**:

| Repo | Qué es |
|---|---|
| `ergrato-dev/gitlab` | Producción — gitlab.datasena.com |
| `ergrato-dev/gitlab-epti` | Laboratorio |
| `ergrato-dev/bc-gitlab` | Este bootcamp |

Si divergen, el material enseña comandos que en producción ya no existen. Es lo
que pasó hasta agosto de 2026, con tres versiones distintas a la vez: 17.11.1,
`latest` y 19.1.1.

**El orden importa**: la versión se valida primero en el laboratorio, luego
entra en el bootcamp, y **producción es la última**.

---

### Antes de cambiar la versión

Cuatro comprobaciones. Ninguna es opcional, y la segunda es la que más se salta.

**1. Que el tag existe.**

```bash
curl -s "https://hub.docker.com/v2/repositories/gitlab/gitlab-ce/tags?page_size=100&ordering=last_updated" \
  | jq -r '.results[].name' | grep -E '^19\.[0-9]+\.[0-9]+-ce\.0$' | sort -V
```

**2. Auditar sus CVEs.** Ser la última patch de su minor no basta.

```bash
curl -s -X POST "https://api.osv.dev/v1/query" -H "Content-Type: application/json" \
  -d '{"version":"19.2.4","package":{"name":"gitlab"}}' \
  | jq -r '(.vulns // [])[] | (.aliases // [.id])[] | select(startswith("CVE-"))' | sort -u
```

Compara **dos** candidatas con el mismo comando y mira la diferencia de
conjuntos: el número absoluto engaña. El feed de Bitnami en OSV tiene entradas
con un `introduced` sin `fixed` que lo cierre, y esas casan con cualquier
versión posterior. Comprueba los rangos antes de dar una CVE por abierta:

```bash
curl -s "https://api.osv.dev/v1/vulns/BIT-gitlab-2025-1754" | jq '.affected[].ranges[]?.events'
```

> [!WARNING]
> **Para algunos proyectos el feed de Go de OSV no sirve para decidir.** Grafana,
> Prometheus y Loki tienen decenas de entradas con `introduced` y sin `fixed`, así
> que **cualquier** versión que consultes sale con la misma lista: Grafana `11.2.0`
> y Grafana `13.1.4` devuelven las 38 mismas CVE. Comprobado el 23 de agosto de
> 2026. Cuando dos candidatas den listas idénticas, el feed no está diciendo nada:
> la fuente de verdad son las páginas de avisos del propio proyecto.
>
> El mismo patrón, al revés, con **Trivy**: una sola entrada abierta desde `0.69.4`
> marca como vulnerables versiones que sí están remediadas. Lee siempre el aviso
> antes de descartar o aceptar una versión.

Cuenta cuántas devuelve cada candidata antes de creerte el resultado:

```bash
for v in 11.2.0 13.1.4; do
  n=$(curl -s -X POST https://api.osv.dev/v1/query \
        -d "{\"package\":{\"name\":\"github.com/grafana/grafana\",\"ecosystem\":\"Go\"},\"version\":\"$v\"}" \
      | jq '(.vulns // []) | length')
  echo "$v: $n"
done
# 11.2.0: 38
# 13.1.4: 38   <- el feed no distingue; no decidas con esto
```

**3. Que sea parada de actualización, o que el camino pase por ellas.** En la
serie 19 son **19.2, 19.5, 19.8 y 19.11**. Desde la última patch de una parada,
el siguiente salto es directo. Ruta oficial:
<https://docs.gitlab.com/update/upgrade_paths/>

**4. Que exista el tag del runner.** No publica uno por cada patch de GitLab: la
serie 19.2 llega a `v19.2.2`, no hay `v19.2.4`. El runner puede ir por detrás
del servidor en la misma minor; **nunca por delante**.

---

### Subir la versión

> [!WARNING]
> **GitLab no soporta downgrade.** Cuando una versión aplica sus migraciones, ya
> no se puede volver atrás sin borrar los datos. En tu laboratorio eso significa
> perder el proyecto de las 26 semanas.

```bash
# Antes de tocar nada
docker compose exec gitlab /opt/lab/lab-backup
docker compose cp gitlab:/etc/gitlab/gitlab-secrets.json ./gitlab-secrets.json

# Editar GITLAB_VERSION y RUNNER_VERSION en .env, y despues
./scripts/stop.sh && ./scripts/start.sh
```

Espera a que vacíen las migraciones en segundo plano antes del siguiente salto:
`http://localhost:8888/admin/background_migrations`.

La Semana 18 practica una actualización real, con backup previo.

---

### Las claves de configuración también cambian

Una actualización no solo cambia el número: puede mover opciones de sitio.

En **GitLab 19.2** las opciones de Nginx pasaron de `nginx[...]` a
`gitlab_rails['nginx'][...]`. Las antiguas siguen aplicándose, pero están
deprecadas. Y el Registry y Pages tienen su propio Nginx —`registry['nginx'][...]`
y `gitlab_pages['nginx'][...]`— que **no** hereda lo que pongas en
`gitlab_rails['nginx']`.

Contrasta las claves de tu configuración con la plantilla oficial de esa versión:

```bash
curl -s "https://gitlab.com/gitlab-org/omnibus-gitlab/-/raw/master/files/gitlab-config-template/gitlab.rb.template" \
  | grep -oE "[a-z_]+\['[a-z_]+'\]" | sort -u
```

> [!IMPORTANT]
> Una clave que no existe **no da error**: Omnibus la ignora en silencio. Es el
> fallo más difícil de detectar de toda la configuración, y la razón por la que
> este paso está aquí y no en una nota al pie.

---

## Qué hacer si tu versión es otra

El material sigue sirviendo, pero comprueba dos cosas antes de dar por roto un ejercicio:

```bash
# Qué versión tienes de verdad
curl -s -H "PRIVATE-TOKEN: $GITLAB_TOKEN" http://localhost:8888/api/v4/version | jq

# Si un endpoint no existe, míralo en la documentación de TU versión
# https://docs.gitlab.com/ee/api/  → selector de versión arriba a la derecha
```

Si encuentras una diferencia real, es un buen issue para el repositorio del bootcamp.

---

[← Volver a docs](README.md)
