# Atestaciones y procedencia

> Una firma dice "esto lo hice yo". Una atestación dice "esto lo hice yo, y te digo además que lleva estos paquetes", y lo firma todo junto: el artefacto, la afirmación y la relación entre los dos. Es lo que lee la puerta de `infra/entornos`. Con una sola verificación sabe que el paquete es de `main`, que no ha cambiado y qué contiene.

---

## 🎯 Objetivos

- Leer una atestación in-toto: sujeto, tipo de predicado y predicado
- Atestar el SBOM de una imagen con `cosign attest` y el de un `.tgz` con `attest-blob`
- Explicar por qué el paquete solo necesita la atestación y no además una firma
- Saber qué es la procedencia que genera el runner y por qué esta semana no se usa como puerta

---

## 1. Qué problema resuelve

Con una firma y un SBOM sueltos, `infra/entornos` tendría que comprobar dos cosas y relacionarlas: que el `.tgz` está firmado, y que el SBOM que tiene al lado es **de ese** `.tgz` y no de otro. La segunda no la puede comprobar: un SBOM no lleva dentro el digest del archivo que describe. Si alguien cambia el SBOM, la firma del paquete sigue siendo buena.

La atestación ata las dos cosas. Firma una declaración que dice, en un solo documento, "el archivo con este digest tiene este SBOM".

---

## 2. Cómo funciona

### 2.1 La declaración in-toto

```json
{
  "_type": "https://in-toto.io/Statement/v0.1",
  "subject": [{ "name": "app-0.2.0.tgz", "digest": { "sha256": "9a0765…" } }],
  "predicateType": "https://spdx.dev/Document",
  "predicate": { "spdxVersion": "SPDX-2.3", "packages": [ … ] }
}
```

| Campo | Qué es |
|---|---|
| `subject` | **De qué** se habla: nombre y digest del artefacto. Verificar compara este digest con el del archivo que tienes |
| `predicateType` | **Qué clase** de afirmación es. `--type spdxjson` pone `https://spdx.dev/Document` |
| `predicate` | La afirmación en sí: aquí, el SBOM entero |

Cosign mete la declaración, en base64, dentro de un **sobre DSSE** (`dsseEnvelope`), y firma el sobre. Por eso la política de Conftest la abre con `base64.decode` (teoría 05, apartado 2.2).

### 2.2 Imagen y paquete

| | Imagen | Paquete |
|---|---|---|
| Atestar | `cosign attest --type spdxjson --predicate imagen.spdx.json <ref>@sha256:…` | `cosign attest-blob --type spdxjson --predicate paquete.spdx.json --bundle paquete.sbom.bundle app.tgz` |
| Dónde queda | En el registry, junto a la firma | En `paquete.sbom.bundle`, que `publicar-paquete` sube al lado de `app.tgz` |
| Verificar | `cosign verify-attestation --type spdxjson <ref>@sha256:…` | `cosign verify-blob-attestation --type spdxjson --bundle app.sbom.bundle app.tgz` |

La imagen lleva **firma y atestación**. La firma la pide cualquier herramienta que solo sepa preguntar "¿está firmada?": el control de admisión de Kubernetes que llega con la Semana 25, sin ir más lejos. La atestación la pide quien quiera además el inventario.

El paquete lleva **solo la atestación**. `verify-blob-attestation` comprueba con la clave pública que el sobre está firmado, y que el digest del `subject` es el de `app.tgz`. Eso es todo lo que comprobaría `verify-blob` con una firma aparte, y además entrega el SBOM. Una segunda firma sería un archivo más que subir, descargar y comprobar sin ganar nada.

Lo que ves si alguien cambia el paquete después de firmarlo:

```
Error: failed to verify signature: provided artifact digests do not match digests in statement
```

### 2.3 Lo que la atestación no impide

La atestación prueba que `app.tgz` es **un** paquete bueno de `main`. No prueba que sea **el** que pediste. Si alguien sube a `app/<SHA-nuevo>/` el `.tgz` y el `.bundle` de un commit de hace un mes, la verificación pasa: es un paquete firmado y sin tocar. Es un ataque de **reutilización** (o de *rollback*): desplegar una versión vieja con una CVE conocida, con todas las firmas en regla.

Lo para la política, no Cosign. El SBOM del paquete se genera sobre el directorio del commit (`syft dir:. --source-version "$CI_COMMIT_SHA"`), así que su paquete raíz lleva el SHA como versión. La regla de `infra/entornos` lo compara con el `APP_SHA` que se pidió desplegar (práctica 04).

### 2.4 La procedencia del runner

GitLab Runner genera, si se lo pides, un documento de **procedencia** de cada artefacto. Es Free y no necesita nada más que una variable:

```yaml
package:
  variables:
    RUNNER_GENERATE_ARTIFACTS_METADATA: "true"
  artifacts:
    name: paquete
    paths: ["*.tgz"]
```

El job sube un segundo artefacto, de tipo `metadata`, con `paquete-metadata.json` dentro. Es una declaración in-toto como la del apartado 2.1, con `predicateType: https://slsa.dev/provenance/v1`:

| Lo que dice | De dónde |
|---|---|
| `subject`: cada archivo del artefacto con su `sha256` | El runner, al subir el artefacto |
| `runDetails.builder.id` | La URL del runner que lo construyó |
| `buildDefinition.externalParameters` | El proyecto, el job y los **nombres** de las variables CI. Los valores van vacíos, para no filtrar secretos |
| `runDetails.metadata` | Cuándo empezó y terminó, y el ID del job |

Es lo que pide SLSA 1. Pero en 19.2 **no va firmada**: es un JSON en un artefacto, y quien pueda cambiar el artefacto puede cambiarla. Por eso esta semana no es la puerta. Lo que se firma es la atestación del SBOM, que ya ata el paquete al commit. La procedencia del runner es una lectura útil cuando investigas un incidente ("¿qué runner construyó esto?").

---

## 3. Cómo se configura

En el componente `seguridad`, `firmar` hace las tres cosas con la misma clave y los mismos flags (teoría 03, apartado 2.4):

```bash
cosign sign   $FIRMA $HTTP "$IMAGEN"
cosign attest $FIRMA $HTTP --type spdxjson --predicate imagen.spdx.json "$IMAGEN"
cosign attest-blob $FIRMA --type spdxjson --predicate paquete.spdx.json --bundle paquete.sbom.bundle app-0.2.0.tgz
```

`$FIRMA` es `--key "$COSIGN_PRIVATE_KEY" --use-signing-config=false --tlog-upload=false -y`. `$HTTP` es `--allow-http-registry` solo en el laboratorio.

---

## 4. Antipatrones

- **El SBOM al lado, sin atestar.** Un `app.spdx.json` subido junto al paquete lo puede cambiar quien cambie el paquete.
- **Verificar la firma y luego leer el SBOM de otro sitio.** La política tiene que leer el SBOM **de dentro** de la atestación verificada, no un archivo descargado aparte.
- **Confiar en `subject.name`.** El nombre es informativo (`app-0.2.0.tgz` en la atestación; `app.tgz` en el registro). Lo que se compara es el digest.

---

## 5. Trucos

- `jq -r .dsseEnvelope.payload app.sbom.bundle | base64 -d | jq '{predicateType, subject}'` enseña de qué habla una atestación sin verificarla. Para mirar, no para decidir.
- `cosign verify-attestation … | jq -r .payload | base64 -d | jq '.predicate.packages | length'` cuenta los paquetes del SBOM de una imagen, después de verificarla.

---

## 📚 Recursos Adicionales

- [in-toto: Statement v0.1](https://github.com/in-toto/attestation/blob/main/spec/v0.1.0/statement.md) — sujeto, predicado y tipo
- [Cosign: attestations](https://docs.sigstore.dev/cosign/verifying/attestation/) — `attest`, `attest-blob` y su verificación
- [GitLab Runner: artifact provenance metadata](https://docs.gitlab.com/ci/runners/configure_runners/#artifact-provenance-metadata) — `RUNNER_GENERATE_ARTIFACTS_METADATA`

---

## ✅ Checklist de Verificación

- [ ] Sabes qué comprueba `verify-blob-attestation` y por qué el paquete no necesita además `sign-blob`
- [ ] Puedes señalar el `subject`, el `predicateType` y el `predicate` en una atestación
- [ ] Sabes qué ataque deja pasar una atestación válida y qué regla lo para
- [ ] Sabes qué trae la procedencia del runner y por qué no sirve de puerta
