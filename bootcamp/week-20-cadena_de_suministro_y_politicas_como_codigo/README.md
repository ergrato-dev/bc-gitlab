# Semana 20 — Cadena de suministro y políticas como código

> La Semana 19 decidió qué se fusiona. Esta decide qué se despliega, y lo decide en otro proyecto. Cada imagen y cada paquete de `app` sale de `main` con su inventario (Syft) y una firma que solo `main` puede poner (Cosign). `infra/entornos` no despliega nada que no traiga esa firma, del commit que se pide y con un inventario que cumpla su política (Conftest). La primera vez que la puerta se cierra, se cierra sobre `app`, y con razón. La segunda, sobre un paquete que alguien subió a mano encima de uno bueno.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Recorrer el camino de un artefacto desde el commit hasta el destino y señalar dónde se puede cambiar sin que nadie lo vea
- Generar el SBOM de una imagen y de un paquete con Syft, en SPDX, y saber qué no ve
- Firmar por digest con Cosign, con la clave en variables protegidas y sin publicar nada en el Sigstore público
- Atestar el SBOM de un artefacto y explicar por qué una atestación válida todavía puede ser un ataque
- Escribir políticas en Rego para Conftest, con pruebas y con excepciones que caducan
- Poner una puerta de despliegue que verifica el mismo archivo que despliega, y responder cuando se cierra sin abrirla
- Rotar una clave de firma y decidir qué pasa con lo que firmó

---

## 📋 Prerrequisitos

- **Semana 19 completada**: el componente `seguridad` en `1.3.0`, `app` detrás de los cuatro escáneres y `docs/seguridad.md`
- **Semana 18 completada**: las cuentas administradoras con 2FA. Sin él, pasado el margen, el dependency proxy no sirve imágenes a los pipelines que lanzan
- **Semana 16 completada**: `k8s-app` ejecuta los jobs de `app` y `ci/componentes`. Las tres imágenes nuevas se descargan de Docker Hub y de `ghcr.io`
- **Semana 15 completada**: el runner protegido `deploy-infra` ejecuta los jobs de `infra/entornos` con la etiqueta `deploy`
- **Semana 14 completada**: `infra/entornos` despliega en `staging` por SSH lo que `app` le dispara
- **Semana 13 completada**: el paquete genérico por SHA, con duplicados permitidos en las versiones por SHA, el dependency proxy del grupo, e `infra/entornos` en la *allowlist* del job token de `app`
- **Semana 12 completada**: sabes probar un componente en el SHA de su propio commit y publicar una versión
- **Semana 11 completada**: las `rules` de `infra/entornos`, que solo crean pipeline cuando lo dispara `app`
- **Semana 09 completada**: `npm` y el lockfile de `app`
- **Semana 07 completada**: `main` de `app` protegida, `CODEOWNERS` y el job `gobernanza`
- **Perfil `base` levantado y el clúster k3d en marcha**. Ver [perfiles](../../docs/perfiles-de-laboratorio.md). Esta semana no añade servicios
- Docker en tu máquina, para firmar, verificar y evaluar políticas en local

---

## 🗂️ Estructura de la Semana

```
week-20-cadena_de_suministro_y_politicas_como_codigo/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 20 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 6 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia
├── 3-proyecto/                # La capa 20 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — La cadena de suministro](1-teoria/01-la-cadena-de-suministro.md) | El camino del paquete y su punto ciego, inventario, firma, atestación y política, SLSA, por qué no *keyless*, qué es de pago | 20 min |
| [02 — El SBOM con Syft](1-teoria/02-el-sbom-con-syft.md) | SPDX y CycloneDX, qué lee Syft de cada fuente, el SBOM casi vacío del `.tgz`, lo que no ve | 20 min |
| [03 — Firmar con Cosign](1-teoria/03-firmar-con-cosign.md) | Firmar un digest, dónde queda la firma en el registry, la clave en variables protegidas, sin Sigstore público | 20 min |
| [04 — Atestaciones y procedencia](1-teoria/04-atestaciones-y-procedencia.md) | La declaración in-toto, imagen y paquete, el ataque de reutilización, la procedencia del runner | 20 min |
| [05 — Políticas con Conftest](1-teoria/05-politicas-con-conftest.md) | Rego v1, `deny` y `warn`, parsers, excepciones con dueño y fecha, `conftest verify` | 20 min |
| [06 — La puerta del despliegue](1-teoria/06-la-puerta-del-despliegue.md) | Tres jobs y un archivo, la clave pública en `infra`, la rotación, qué hacer cuando se cierra | 20 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — Firmar a mano](2-practicas/01-firmar-a-mano.md) | Los SBOM de `main`, las claves de `app` y `ci/componentes` en sus variables, una firma y una atestación rotas a propósito, la política contra el `Dockerfile` | 50 min |
| [02 — `seguridad` firma](2-practicas/02-el-componente-cadena.md) | `politicas`, `sbom` y `firmar` en el componente, `imagen.ref`, la imagen de prueba por digest y `1.4.0` | 60 min |
| [03 — `app` firmada](2-practicas/03-app-firmada.md) | La política para la merge request de `app`, la base por digest, `main` firmada y el paquete con su atestación | 45 min |
| [04 — La puerta de `infra/entornos`](2-practicas/04-la-puerta-de-infra.md) | `politicas/` con dueño y pruebas, la puerta delante de `desplegar`, cerrada por una licencia y por un paquete cambiado | 60 min |

### Proyecto

La **capa 20** de tu plataforma: solo se despliega lo firmado y con inventario. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (6 archivos) | 2 h 00 |
| Prácticas (50 + 60 + 45 + 60 min) | 3 h 35 |
| Proyecto | 1 h 45 |
| Revisión y verificación | 40 min |
| **Total** | **8 h 00** |

> [!NOTE]
> Cosign 3.1.4 avisa en cada firma de que `--use-signing-config` y `--tlog-upload` están *deprecated*. Es esperado: son los flags que apagan el Sigstore público, y Cosign anuncia uno nuevo para firmar *offline*. Cuando llegue, se cambia en el componente y en ningún sitio más (teoría 03, apartado 2.4).

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 20 | Después |
|---|---|---|
| Firmar sin gestionar claves | Par de claves en variables protegidas | *Keyless* con Sigstore: solo con un Fulcio que confíe en tu instancia, es decir, un Sigstore propio |
| Una marca de tiempo independiente de cada firma | Ninguna: sin Rekor | Un Rekor o una TSA propios. El registro de `infra/entornos` dice qué se desplegó y cuándo |
| Exportar el inventario desde GitLab | El SBOM como artefacto y como atestación | La lista de dependencias y su exportación: Ultimate |
| Que el clúster solo arranque imágenes firmadas | La firma está en el registry, por digest | Un control de admisión del clúster que la verifique. La Semana 25 despliega `app` en k3d por digest; la admisión queda fuera del bootcamp |
| Revisar los SBOM sin reconstruir | Están guardados y firmados | `trivy sbom` programado, con las alertas de la Semana 21 |
| Políticas de cumplimiento sobre todos los proyectos | Conftest en el componente y en `infra/entornos` | *Compliance frameworks*: Ultimate. Terraform crea cada proyecto con un pipeline inicial (Semana 24) |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| El inventario de una imagen sin registry | `syft docker-archive:imagen.tar -o spdx-json=imagen.spdx.json` |
| Cosign sin Sigstore público | Firmar con `--use-signing-config=false --tlog-upload=false -y`; verificar con `--insecure-ignore-tlog=true` |
| Lo que cuelga de una imagen firmada | `cosign tree --allow-http-registry <imagen>@sha256:…` |
| De qué habla una atestación, sin verificarla | `jq -r .dsseEnvelope.payload x.bundle \| base64 -d \| jq '{predicateType, subject}'` |
| La entrada tal como la ve una regla de Conftest | `conftest parse Dockerfile` |
| Conftest con un JSON que no se llama `.json` | `--parser json` (o `--parser dockerfile` para un `Dockerfile.prod`) |
| Probar una política antes de que bloquee nada | `conftest verify --policy <carpeta>`, con reglas `test_` y `with input as` |
| Probar un cambio en `infra/entornos` sin reconstruir `app` | Reintentar el job puente `infra` del último pipeline de `main`: usa la configuración actual de `infra` |
| Si una versión tiene un archivo de más | `GET /projects/:id/packages/:package_id/package_files`, con `file_sha256` y `created_at` |

---

## 📌 Entregables

1. `templates/seguridad.yml` en `ci/componentes` con `politicas`, `sbom` y `firmar`, sus imágenes por digest, y `imagen.ref` en `templates/imagen.yml`
2. Las claves de firma de `app` y de `ci/componentes` en variables protegidas, con la contraseña enmascarada y oculta
3. `1.4.0` publicada en el catálogo
4. La base de `app` por digest, y su `main` firmando la imagen y atestando imagen y paquete
5. `politicas/` en `infra/entornos`: `cosign.pub`, `paquete.rego` con sus pruebas, `excepciones.yaml` y dueño en `CODEOWNERS`
6. La puerta de `infra/entornos` (`verificar-firma` y `politica` delante de `desplegar`), que ha parado un paquete sin licencia y uno cambiado a mano
7. El ataque de reutilización parado y la clave de `app` rotada (proyecto)
8. `docs/seguridad.md` en `app` con las secciones `Firma` y `Rotación` (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 20
```

Las 20 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es que ninguna clave privada haya salido de tu máquina, que sepas por qué el paquete de ayer pasa la firma y no la política, ni que `docs/seguridad.md` diga lo que la firma **no** protege. Lo evalúa la rúbrica.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 19 — Seguridad del pipeline con herramientas OSS](../week-19-seguridad_del_pipeline_con_herramientas_oss/README.md) | **Semana 20** | [Semana 21 — Observabilidad, SLO y troubleshooting](../week-21-observabilidad_slo_y_troubleshooting/README.md) |

[← Volver al inicio del bootcamp](../README.md)
