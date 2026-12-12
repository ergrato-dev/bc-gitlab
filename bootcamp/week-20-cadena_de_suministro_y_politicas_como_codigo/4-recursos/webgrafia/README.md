# 🔗 Enlaces — Semana 20

Comprobados en noviembre de 2026 contra la documentación de GitLab 19.2, Syft 1.57, Cosign 3.1 y Conftest 0.71.

## Los que vas a tener abiertos toda la semana

| Enlace | Para qué |
|---|---|
| [Syft](https://github.com/anchore/syft#readme) | Fuentes (`docker-archive:`, `dir:`, `file:`), formatos de salida y opciones |
| [Cosign — Signing containers](https://docs.sigstore.dev/cosign/signing/signing_with_containers/) | `cosign sign` por digest y con clave |
| [Cosign — Verifying attestations](https://docs.sigstore.dev/cosign/verifying/attestation/) | `attest`, `verify-attestation` y sus equivalentes para archivos |
| [Conftest](https://www.conftest.dev/) | `test`, `verify`, `parse`, los parsers y `--data` |
| [OPA — Policy language](https://www.openpolicyagent.org/docs/policy-language) | Rego v1: `if`, `contains`, `some … in`, `default` y las funciones (`time.parse_ns`, `base64.decode`) |
| [Generic packages](https://docs.gitlab.com/user/packages/generic_packages/) | Subir y descargar, y qué pasa con dos archivos del mismo nombre en una versión |

## GitLab

| Enlace | Para qué |
|---|---|
| [Packages API](https://docs.gitlab.com/api/packages/) | `package_files`: listar los archivos de una versión y borrar uno |
| [CI/CD variables](https://docs.gitlab.com/ci/variables/) | Variables de archivo, protegidas, enmascaradas y ocultas |
| [Protected container tags](https://docs.gitlab.com/user/packages/container_registry/protected_container_tags/) | La regla `sha256-.*` que impide borrar o reescribir una firma |
| [Downstream pipelines](https://docs.gitlab.com/ci/pipelines/downstream_pipelines/) | El disparo de `app` a `infra/entornos` y el reintento del job puente |
| [Signing examples (Sigstore)](https://docs.gitlab.com/ci/yaml/signing_examples/) | La firma *keyless* de gitlab.com: lo que esta semana no usa, y por qué |
| [Configure runners](https://docs.gitlab.com/ci/runners/configure_runners/) | `RUNNER_GENERATE_ARTIFACTS_METADATA` y la procedencia SLSA del runner |

---

[← Volver a la Semana 20](../../README.md)
