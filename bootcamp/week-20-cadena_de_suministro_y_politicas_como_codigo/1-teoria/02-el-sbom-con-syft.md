# El SBOM con Syft

> Trivy ya abrió la imagen de `app` en la Semana 19 para buscar CVE: enumeró sus paquetes, los cruzó con una base de datos y tiró la lista. El SBOM es esa lista, guardada. Sirve para contestar mañana, sin reconstruir nada, preguntas que hoy no sabes que te van a hacer: ¿qué versiones de `musl` tenemos desplegadas?, ¿algo lleva una licencia AGPL?

---

## 🎯 Objetivos

- Explicar qué es un SBOM y en qué se diferencia de un informe de vulnerabilidades
- Elegir entre SPDX y CycloneDX y saber por qué esta semana usa SPDX
- Generar con Syft el SBOM de la imagen desde el tarball, y el del paquete desde el lockfile
- Saber qué **no** ve un SBOM, y por qué el del `.tgz` de `app` sale casi vacío

---

## 1. Qué problema resuelve

Un informe de Trivy caduca: es una foto de lo que se sabía de los paquetes el día del escaneo. La lista de paquetes no caduca. Si mañana sale una CVE de `zlib`, la pregunta "¿dónde tenemos esa `zlib`?" se contesta buscando en los SBOM guardados, sin volver a descargar ni a escanear ninguna imagen.

Y hay preguntas que no son de seguridad. Una licencia AGPL en una dependencia de un servicio web obliga a publicar su código. Ningún escáner de CVE te avisa de eso. Lo ve una política sobre el SBOM (teoría 05).

---

## 2. Cómo funciona

### 2.1 Dos formatos

| | SPDX 2.3 | CycloneDX 1.6 |
|---|---|---|
| Quién lo mantiene | Linux Foundation; es la norma ISO/IEC 5962 | OWASP |
| Pensado para | Licencias y procedencia | Seguridad (vulnerabilidades, servicios) |
| Lo que lees esta semana | `.packages[] | {name, versionInfo, licenseDeclared}` | `.components[] | {name, version, licenses}` |
| Tipo de atestación en Cosign | `spdxjson` | `cyclonedx` |

Los dos sirven. Esta semana usa **SPDX** porque la pregunta de la política es de licencias, y porque `licenseDeclared` es un campo plano que la regla lee sin recorrer estructuras. Syft genera los dos a la vez si se lo pides.

### 2.2 Qué lee Syft

Syft recorre una **fuente** con sus catalogadores, uno por clase de paquete:

| Fuente | Cómo se le pasa | Qué encuentra |
|---|---|---|
| Imagen en un tarball | `docker-archive:imagen.tar` | Paquetes `apk` del sistema, binarios con versión (Node), `package.json` instalados en `node_modules` |
| Imagen en un registry | `registry:gitlab:5050/…@sha256:…` | Lo mismo, pero tiene que descargarla y autenticarse |
| Un directorio | `dir:.` | Lockfiles: `package-lock.json`, `go.sum`, `requirements.txt`… |
| Un archivo | `file:app.tgz` | Solo el archivo, con su digest. No abre el `.tgz` |

Para la imagen, la fuente es **el mismo `imagen.tar`** que escanea Trivy (Semana 19, input `tar` del componente `imagen`). El SBOM describe exactamente los bytes que se escanearon y se subieron, no lo que el registry tenga cuando llegues.

### 2.3 El `.tgz` casi vacío

`app` no tiene dependencias de ejecución: `lodash` se fue en la Semana 19, y `typescript` y `@types/node` son de desarrollo. Syft, sobre `dir:.`, lee el `package-lock.json` y **excluye las de desarrollo** por defecto. El SBOM del paquete sale con un solo paquete, el propio `app`:

```json
{ "name": "app", "versionInfo": "0.2.0", "licenseDeclared": "NOASSERTION" }
```

No es un fallo de Syft: es la verdad. Lo de terceros que corre en el destino es el Node de su imagen, no algo que viaje dentro del `.tgz`. Y `NOASSERTION` dice que `app` no declara licencia. El `package.json` no tiene campo `license`, y la política de la práctica 04 lo va a exigir.

Hay un matiz. Syft no lee el `package.json` de un directorio, solo el lockfile. Así que la licencia tiene que estar en los dos: `npm pkg set license=UNLICENSED` y `npm install --package-lock-only` para que el lockfile la recoja. `UNLICENSED` es la convención de npm para "privado, sin licencia de uso". En SPDX sale como `LicenseRef-UNLICENSED`.

### 2.4 Lo que un SBOM no ve

- **Lo que se descarga en ejecución.** Un `curl | sh` en el arranque del contenedor no está en ninguna capa.
- **Lo copiado sin metadatos.** Un binario estático suelto en `/usr/local/bin`, sin versión embebida ni gestor de paquetes que lo registre, no aparece.
- **Las dependencias de desarrollo**, salvo que las pidas. Compilaron el artefacto, pero no viajan en él. Si te preocupa el compilador comprometido, eso es procedencia (teoría 04), no inventario.

---

## 3. Cómo se configura

La imagen oficial `anchore/syft` no trae shell, y un job de GitLab la necesita. Su variante `-debug` añade busybox:

```yaml
sbom:
  image:
    name: anchore/syft:v1.57.1-debug@sha256:7ad39148c501522cec0b54eb160e3e3c26976aee0fc3eec20588d5f27d86f2b1
    entrypoint: [""]
  needs:
    - job: imagen
      artifacts: true
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
    - if: $CI_COMMIT_TAG
  variables:
    SYFT_CHECK_FOR_APP_UPDATE: "false"
  script:
    - /syft docker-archive:imagen.tar --source-name "$CI_PROJECT_PATH" --source-version "$CI_COMMIT_SHA"
      -o spdx-json=imagen.spdx.json -o syft-table
  artifacts:
    paths: [imagen.spdx.json]
    expire_in: 30 days
```

| Línea | Por qué |
|---|---|
| `-debug` y `entrypoint: [""]` | La variante con shell, y sin el `ENTRYPOINT` de Syft, que se comería el script |
| `SYFT_CHECK_FOR_APP_UPDATE: "false"` | Syft no sale a internet a preguntar si hay versión nueva |
| `--source-name`, `--source-version` | El SBOM dice de qué proyecto y commit es, no `imagen.tar` |
| `-o syft-table` además | La tabla en el log del job, para leerla sin descargar nada |

---

## 4. Antipatrones

- **Generar el SBOM desde el registry.** Descarga otra vez una imagen que ya tienes, con otra autenticación, y nada garantiza que sea la misma que escaneó Trivy.
- **Un SBOM que nadie guarda.** Un SBOM sin `expire_in` largo o sin firma es un log más. El de esta semana se adjunta firmado a la imagen y al paquete (teoría 04), y vive lo que vivan ellos.
- **Confundir el SBOM con la lista de vulnerabilidades.** El SBOM no dice si algo es vulnerable; dice qué hay. Grype o Trivy leen un SBOM y lo cruzan con su base de datos: `trivy sbom imagen.spdx.json`.

---

## 5. Trucos

- `jq -r '.packages[] | "\(.name) \(.versionInfo) \(.licenseDeclared)"' imagen.spdx.json | sort` es la lista legible. Con `| grep -v NOASSERTION` ves qué declara licencia.
- `syft … -o spdx-json=a.json -o cyclonedx-json=b.json` escribe los dos formatos en una sola pasada.
- `trivy sbom imagen.spdx.json` escanea vulnerabilidades sobre el SBOM, sin la imagen. Es el escaneo nocturno barato que la Semana 21 puede programar.

---

## 📚 Recursos Adicionales

- [Syft: README](https://github.com/anchore/syft/blob/v1.57.1/README.md) — fuentes, formatos de salida y catalogadores
- [SPDX 2.3: Package information](https://spdx.github.io/spdx-spec/v2.3/package-information/) — qué significa cada campo de `packages[]`
- [CycloneDX: especificación](https://cyclonedx.org/specification/overview/) — el otro formato

---

## ✅ Checklist de Verificación

- [ ] Sabes qué pregunta contesta un SBOM que no contesta un informe de Trivy
- [ ] Sabes por qué el SBOM de la imagen se genera desde `imagen.tar`
- [ ] Puedes explicar por qué el SBOM del `.tgz` de `app` tiene un solo paquete
- [ ] Sabes por qué la licencia tiene que estar también en el `package-lock.json`
