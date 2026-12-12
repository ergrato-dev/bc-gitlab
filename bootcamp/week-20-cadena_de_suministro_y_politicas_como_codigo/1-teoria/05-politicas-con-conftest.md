# Políticas con Conftest

> "La imagen base va fijada por digest" lleva en el material desde la Semana 13, y la base de `app` sigue yendo por etiqueta. Una norma que nadie comprueba es una sugerencia. Conftest convierte cada norma en una regla que lee un archivo (un `Dockerfile`, un SBOM, un YAML) y hace fallar el job si no se cumple. La regla vive en un repositorio, con su historia, su revisión y sus pruebas.

---

## 🎯 Objetivos

- Escribir reglas `deny` y `warn` en Rego v1 y saber qué hace fallar el job
- Hacer que Conftest lea un `Dockerfile` y un JSON que no se llama `.json`
- Gestionar excepciones como datos versionados, con dueño y caducidad, igual que en la Semana 19
- Probar una política con `conftest verify` antes de que bloquee un despliegue

---

## 1. Qué problema resuelve

Las `rules` de un `.gitlab-ci.yml` deciden **cuándo** corre un job. Lo que un job **acepta** lo decide su script, y un `if` en shell para cada norma acaba en scripts que nadie lee. Conftest separa las dos cosas: el job llama a `conftest test`, y las normas están en archivos `.rego` aparte, que se prueban solos.

Las dos políticas de esta semana:

| Dónde | Lee | Exige |
|---|---|---|
| Componente `seguridad`, en cada merge request de `app` | El `Dockerfile` | Cada `FROM` fijado por digest; `USER` distinto de `root` como aviso |
| `infra/entornos`, antes de desplegar | La atestación del SBOM del `.tgz` | Que sea un SBOM SPDX del commit que se despliega, que cada paquete declare licencia y que ninguna sea AGPL |

---

## 2. Cómo funciona

### 2.1 Entrada, regla, resultado

Conftest convierte el archivo en un documento (`input`) con el **parser** que toca por extensión: `Dockerfile`, `.json`, `.yaml`, `.hcl`… Luego evalúa las reglas del `package` que le digas:

```rego
package dockerfile

deny contains msg if {
	some i
	input[i].Cmd == "from"
	imagen := input[i].Value[0]
	not contains(imagen, "@sha256:")
	msg := sprintf("FROM %s no va fijada por digest", [imagen])
}
```

| Pieza | Qué hace |
|---|---|
| `package dockerfile` | El espacio de nombres. `--namespace dockerfile` evalúa solo este |
| `deny contains msg if { … }` | Rego v1: añade `msg` al conjunto `deny` si **todas** las líneas del cuerpo son ciertas |
| `some i` / `input[i]` | Recorre las instrucciones. El parser de `Dockerfile` da una lista de `{Cmd, Value, Stage…}` |
| `not contains(…)` | Una línea falsa corta el cuerpo: sin digest, la regla se cumple y hay mensaje |

El resultado tiene tres clases, y solo una para el job:

| Regla | Si produce mensajes | Código de salida |
|---|---|---|
| `deny` (o `violation`) | `FAIL` | 1 |
| `warn` | `WARN` | 0, salvo con `--fail-on-warn` |
| Ninguna | `PASS` | 0 |

`warn` es para lo que quieres ver antes de exigirlo. `USER root` en una imagen se avisa esta semana y se exige cuando no quede ningún proyecto que lo use.

### 2.2 El parser que no adivina

Conftest elige el parser por la extensión. Una atestación de Cosign se guarda como `app.sbom.bundle`, que es JSON, pero `.bundle` no le dice nada a Conftest, y responde `unknown parser: bundle`. Lo arreglas con `--parser json`. Pasa lo mismo con un `Dockerfile.prod`: `--parser dockerfile`.

Y la atestación no trae el SBOM a la vista. Lo lleva codificado en base64 dentro de un sobre DSSE (teoría 04). La regla lo abre con funciones de Rego, sin `jq` ni pasos previos:

```rego
declaracion := json.unmarshal(base64.decode(input.dsseEnvelope.payload))
paquetes := declaracion.predicate.packages
```

### 2.3 Excepciones con dueño y fecha

La Semana 19 dejó un modelo: cada excepción es una línea en un archivo versionado, con motivo, dueño y caducidad, protegido por CODEOWNERS. Conftest lo sigue con `--data`: cualquier YAML que le pases aparece en `data`:

```yaml
# politicas/excepciones.yaml
excepciones:
  - paquete: libreria-agpl
    motivo: "Solo se usa en el script de migración, que no se despliega. Issue #31"
    dueno: "@tu-usuario"
    caduca: "2027-01-31"
```

```rego
vigente(nombre) if {
	some e in data.excepciones
	e.paquete == nombre
	time.now_ns() < time.parse_ns("2006-01-02", e.caduca)
}
```

`"2006-01-02"` no es una fecha tuya: es el **formato** al estilo de Go, que se escribe con esa fecha de referencia. El día después de `caduca`, la excepción deja de valer y el despliegue vuelve a fallar, sin que nadie tenga que acordarse.

Conftest tiene además su propia regla `exception`, que anula una regla `deny_<nombre>` entera. No lleva fecha ni dice qué paquete exime, así que esta semana no se usa.

### 2.4 Las políticas también se prueban

Una política que siempre pasa es peor que no tenerla, porque da confianza. `conftest verify` ejecuta las reglas `test_` del mismo `package`, con entradas inventadas:

```rego
test_sin_digest_falla if {
	count(deny) == 1 with input as [{"Cmd": "from", "Value": ["node:22"]}]
}
```

`with input as` sustituye la entrada solo para esa prueba. Si alguien rompe la regla (un `contains` mal escrito, un `not` de más), `conftest verify` falla en su merge request, antes de que la política deje pasar algo.

---

## 3. Cómo se configura

La imagen oficial trae shell (es Alpine):

```yaml
politicas:
  image:
    name: openpolicyagent/conftest:v0.71.0@sha256:3ec6dad358db08acecda56b7a3184037cd810394a65046fafa4f33c7750141b1
    entrypoint: [""]
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  script:
    - conftest verify --policy politicas
    - conftest test --parser dockerfile --policy politicas --namespace dockerfile --output junit Dockerfile > politicas.junit.xml || true
    - conftest test --parser dockerfile --policy politicas --namespace dockerfile Dockerfile
  artifacts:
    when: always
    reports:
      junit: politicas.junit.xml
```

`--output junit` lleva cada regla al widget de tests del merge request, como los cuatro escáneres de la Semana 19. Esa llamada no decide nada (`|| true`): la segunda repite la evaluación en texto, con los `WARN` a la vista en el log, y su código de salida es el del job. En el componente, las políticas viven dentro de la plantilla, como las reglas de Semgrep (práctica 02).

La imagen de Conftest 0.71.0 trae paquetes de Alpine con CVE altas (`git`, `curl`, `expat`) y una crítica (`brotli`). Ninguno se ejecuta: Conftest solo lee archivos locales. Está documentado como excepción en `docs/stack-versions.md`, igual que Trivy en la Semana 19.

---

## 4. Antipatrones

- **Excepciones dentro del `.rego`.** Un `not input.name == "libreria-agpl"` metido en la regla no tiene dueño ni fecha, y nadie lo ve en el informe. La excepción va en `--data`.
- **`warn` para siempre.** Un aviso que lleva tres meses en cada log ya no lo lee nadie. Cada `warn` tiene fecha para pasar a `deny`, escrita en `docs/seguridad.md`.
- **Una política sin pruebas en un repositorio sin CODEOWNERS.** Quien puede editar la regla puede desactivarla. `politicas/` va con dueño, como los archivos de excepción de la Semana 19.

---

## 5. Trucos

- `conftest parse Dockerfile` enseña el `input` tal como lo ve la regla. Es lo primero que se mira cuando una regla no salta.
- `conftest test --all-namespaces` evalúa todos los `package` de la carpeta a la vez. Esta semana cada job usa `--namespace` para no evaluar la política del SBOM contra un `Dockerfile`.
- Un ejemplo de internet con `deny[msg] { … }` es Rego v0. Conftest 0.71 lo rechaza (`` `if` keyword is required before rule body``): reescríbelo como `deny contains msg if { … }`, o pásale `--rego-version v0` mientras lo migras.

---

## 📚 Recursos Adicionales

- [Conftest: documentación](https://www.conftest.dev/) — parsers, `--data`, `verify`, salidas
- [OPA: Policy language](https://www.openpolicyagent.org/docs/policy-language) — Rego v1, `some`, `every`, `contains … if`
- [OPA: Built-in functions](https://www.openpolicyagent.org/docs/policy-reference/builtins) — `time.parse_ns`, `base64.decode`, `json.unmarshal`

---

## ✅ Checklist de Verificación

- [ ] Sabes qué diferencia `deny` de `warn` en el código de salida
- [ ] Sabes por qué una atestación necesita `--parser json`
- [ ] Puedes escribir una excepción con caducidad en `--data` y explicar el formato `2006-01-02`
- [ ] Sabes qué rompe `conftest verify` y por qué va antes de `conftest test`
