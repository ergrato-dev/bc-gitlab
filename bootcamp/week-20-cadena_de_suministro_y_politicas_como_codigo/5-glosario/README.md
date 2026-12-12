# 📖 Glosario — Semana 20

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## A

**Atestación** (*attestation*) — Una afirmación firmada sobre un artefacto: "este SBOM describe el archivo con este digest". Cosign la guarda en un sobre DSSE con una declaración in-toto dentro. La de `app` la verifica `infra/entornos` con `verify-blob-attestation`.

## B

**Bundle** — El archivo que deja `cosign attest-blob --bundle`: el sobre firmado con la declaración, en JSON. En el registro de paquetes, `app.sbom.bundle`, al lado de `app.tgz`.

## C

**Cadena de suministro** (*software supply chain*) — Todo lo que pasa entre un commit y lo que corre en el destino: dependencias, imagen base, build, registro y despliegue. Cada eslabón es un sitio donde cambiar el artefacto.

**Conftest** — Ejecuta políticas en Rego contra archivos estructurados (JSON, YAML, `Dockerfile`). `deny` falla, `warn` avisa. Imagen `openpolicyagent/conftest:v0.71.0`, por digest.

**Control de admisión** (*admission controller*) — Un componente de Kubernetes que decide si un pod puede arrancar, por ejemplo porque su imagen no está firmada. Fuera de este bootcamp.

**Cosign** — Firma y verifica imágenes OCI y archivos, y crea atestaciones. Proyecto de Sigstore. Esta semana, con par de claves y sin el Sigstore público.

## D

**Declaración in-toto** (*in-toto statement*) — JSON con `subject` (nombre y digest de lo que se describe), `predicateType` (qué clase de afirmación es) y `predicate` (la afirmación: el SBOM).

**DSSE** (*Dead Simple Signing Envelope*) — El sobre de la atestación: `payload` (la declaración en base64), `payloadType` y las firmas. `jq -r .dsseEnvelope.payload | base64 -d` la abre sin verificar.

## E

**Excepción con caducidad** — Una entrada de `politicas/excepciones.yaml` con `paquete`, `motivo`, `dueno` y `caduca`. Pasada la fecha, la regla vuelve a fallar sola: `time.now_ns() < time.parse_ns("2006-01-02", e.caduca)`.

## F

**Firma por digest** — La firma de `sha256:…`, no de una etiqueta. Una etiqueta se puede mover; un digest es el contenido. Cosign avisa si firmas por etiqueta.

**Fulcio** — La autoridad de certificados de Sigstore para firma *keyless*. Solo emite certificados a emisores OIDC que conoce: tu instancia no es uno.

## K

**Keyless** — Firma con un certificado de corta vida emitido por Fulcio a partir del token OIDC del job, sin clave que guardar. **Free**, pero solo en gitlab.com con el Sigstore público.

## L

**Lista de dependencias** (*dependency list*) — Inventario de dependencias por proyecto, con exportación a CycloneDX. **Ultimate**. En CE, el SBOM de Syft como artefacto y como atestación.

## P

**Política como código** — Una regla de despliegue escrita en un archivo versionado, con dueño y pruebas, que un job ejecuta. La alternativa es una regla que alguien recuerda.

**Procedencia** (*provenance*) — Una atestación de cómo se construyó un artefacto: quién, dónde, desde qué commit. El runner la genera con `RUNNER_GENERATE_ARTIFACTS_METADATA: "true"` (**Free**), sin firmar.

**Puerta del despliegue** — Los jobs `verificar-firma` y `politica` de `infra/entornos`, delante de `desplegar`. Si fallan, `staging` sigue con lo que tenía.

## R

**Referrers** — La forma OCI de colgar artefactos (firmas, atestaciones) de una imagen. Sin soporte del registry, Cosign usa una etiqueta `sha256-<digest>` en el mismo repositorio. Es lo que la regla de protección `sha256-.*` protege.

**Rego** — El lenguaje de políticas de Open Policy Agent. Conftest 0.71 usa Rego v1: `deny contains msg if { … }`.

**Rekor** — El registro de transparencia público de Sigstore. Da a cada firma una marca de tiempo que nadie puede cambiar. Sin él (`--tlog-upload=false`), la firma no prueba cuándo se hizo.

**Reutilización** (*replay*) — Subir un artefacto bueno, firmado, en el lugar de otro: el paquete de ayer como el de hoy. La firma lo da por válido; lo para la regla que compara el commit del SBOM con el que se despliega.

**Rotación de clave** — Sustituir el par de firma: la pública nueva en `infra/entornos`, la privada nueva en las variables, volver a firmar, borrar la vieja. El orden depende de si la vieja se filtró.

## S

**SBOM** (*Software Bill of Materials*) — Inventario de lo que lleva un artefacto: paquetes, versiones y licencias. Esta semana, en SPDX 2.3 JSON, generado por Syft.

**SLSA** (*Supply-chain Levels for Software Artifacts*) — Marco de niveles para la integridad del build. Tu plataforma está en el nivel 2: procedencia firmada por una plataforma alojada.

**SPDX** — Formato de SBOM de la Linux Foundation, norma ISO/IEC 5962. El otro común es CycloneDX, de OWASP.

**Syft** — Genera SBOM de imágenes, directorios y archivos. De Anchore. La imagen `-debug` trae shell; la normal no, y un job de GitLab la necesita.

---

[← Volver a la Semana 20](../README.md)
