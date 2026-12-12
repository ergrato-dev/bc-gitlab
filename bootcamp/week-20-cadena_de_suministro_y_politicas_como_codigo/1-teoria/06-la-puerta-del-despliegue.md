# La puerta del despliegue

> La Semana 19 puso una puerta en la fusión: lo que no pasa los escáneres no llega a `main`. Esta pone otra en el despliegue, en el otro proyecto: lo que no trae la firma de `main` y un inventario aceptable no llega al destino, venga de donde venga. Las dos puertas son independientes. Quien se salte la primera subiendo un archivo a mano se encuentra la segunda.

---

## 🎯 Objetivos

- Ordenar en `infra/entornos` la descarga, la verificación, la política y el despliegue, sin que el archivo cambie entre ellos
- Decidir dónde vive la clave pública y quién puede cambiarla
- Rotar la clave de firma, y saber qué pasa con lo firmado antes
- Responder a una puerta cerrada sin abrirla para todos

---

## 1. Qué problema resuelve

Hasta ahora `desplegar` descargaba `app/<SHA>/app.tgz` y lo llevaba al destino en el mismo job. Meter la verificación en medio parece cuestión de añadir dos líneas, pero hay tres maneras de hacerlo mal:

1. **Verificar un archivo y desplegar otro.** Si `verificar` descarga y `desplegar` vuelve a descargar, entre las dos descargas alguien puede subir otro archivo a la misma versión.
2. **Verificar con una clave que controla el atacante.** Si la clave pública se lee de una variable de `app`, quien pueda cambiar `app` cambia la clave.
3. **Dejar la puerta abierta "solo esta vez".** Un `allow_failure: true` en la verificación, para desbloquear un despliegue urgente, se queda puesto.

---

## 2. Cómo funciona

### 2.1 Un archivo, tres jobs

![La puerta de infra/entornos](../0-assets/02-la-puerta-de-infra.svg)

| Job | Stage | Imagen | Qué hace |
|---|---|---|---|
| `verificar-firma` | `verificar` | Cosign | Descarga `app.tgz` y `app.sbom.bundle`, y verifica la atestación con `politicas/cosign.pub`. Los deja como artefactos |
| `politica` | `verificar` | Conftest | Evalúa `politicas/paquete.rego` sobre la atestación ya verificada |
| `desplegar` | `desplegar` | Alpine | Lleva al destino **el artefacto** de `verificar-firma`, no una descarga nueva |

`desplegar` declara `needs` sobre los dos: si cualquiera falla, no corre. Y `registrar.sh` deja de descargar. Si no encuentra `app.tgz`, falla: es la prueba de que alguien quitó la verificación de delante.

Son tres jobs y no uno porque cada herramienta tiene su imagen. Además, así el log dice exactamente qué falló: "la firma no es de `main`" (`verificar-firma`) no se arregla igual que "el paquete no declara licencia" (`politica`).

### 2.2 La clave pública, en `infra/entornos`

`politicas/cosign.pub` va versionada en `infra/entornos`, con `CODEOWNERS`:

```
/politicas/ @tu-usuario
```

- **En `infra`, no en `app`**: quien decide qué se acepta en un entorno es el dueño del entorno, no el que produce el paquete. Es la separación de la Semana 14 (`app` dispara, `infra` despliega).
- **Versionada**: cambiar la clave es un commit con autor, fecha y revisión. Una variable CI cambia sin dejar rastro en el repositorio.
- **Con dueño**: igual que los archivos de excepción de la Semana 19. Quien cambia la clave o la política puede desactivar la puerta entera. En CE, `CODEOWNERS` dice quién responde pero no bloquea por sí solo (exigir la aprobación del dueño es Premium). Lo que bloquea es que a `main` de `infra/entornos` solo empujan Maintainers, y que cada cambio queda firmado en su historia.

### 2.3 Rotar la clave

Se rota cuando caduca la contraseña, cuando alguien que la conocía se va, o cuando se sospecha que se filtró. El procedimiento:

1. Generar un par nuevo en tu máquina (práctica 01, paso 2).
2. Merge request en `infra/entornos` que sustituye `politicas/cosign.pub`. Desde que se fusiona, nada firmado con la clave vieja se despliega.
3. Sustituir `COSIGN_PRIVATE_KEY` y `COSIGN_PASSWORD` en `app`.
4. Relanzar el pipeline de `main` de `app`: firma de nuevo el mismo commit, sube un `app.sbom.bundle` nuevo a la misma versión, y `infra/entornos` lo acepta.
5. Borrar la clave vieja de tu máquina.

El paso 2 rompe los *rollback*: la versión de hace una semana está firmada con la clave vieja. Es lo que quieres si la clave se filtró, porque cualquier cosa firmada con ella puede ser del atacante. Si no se filtró y quieres conservar las versiones viejas, el orden cambia: primero los pasos 3 y 4, y la clave vieja se queda en `infra` hasta que la última versión firmada con ella deje de ser candidata a *rollback*. Esa decisión va escrita en `docs/seguridad.md`.

### 2.4 Cuando la puerta se cierra

Tres casos, tres respuestas:

| Falla | Significa | Qué haces |
|---|---|---|
| `verificar-firma`: `digests do not match` | El paquete cambió después de firmarse | Incidente: ¿quién subió un segundo archivo a esa versión? `GET …/packages/:id/package_files`. Borras el falso y relanzas |
| `verificar-firma`: `no such file`, `404` del bundle | El paquete no pasó por `firmar` | Su pipeline no corrió en una rama protegida, o falló a medias. Se relanza en `main` |
| `politica` | El paquete es de `main` y está firmado, pero no cumple una norma | Se arregla en `app`, o se añade una **excepción con fecha** en `politicas/excepciones.yaml`, por merge request |

En ningún caso se toca la puerta. La excepción es la vía urgente: se fusiona en minutos, tiene dueño y caduca sola. Un `allow_failure` no hace ninguna de las tres cosas.

### 2.5 `production`

`infra-production` dispara el mismo pipeline con `entorno: production` (Semana 14). Pasa por los mismos `verificar-firma` y `politica`, con la misma clave y la misma política. Si `production` necesitara una norma más estricta, sería otra regla en `paquete.rego` que mira `data.despliegue.entorno`. No sería otra puerta.

---

## 3. Cómo se configura

Lo esencial del `.gitlab-ci.yml` de `infra/entornos` (completo en la práctica 04). El `workflow:` de la Semana 14, que solo deja crear el pipeline cuando lo dispara `app`, sigue arriba del archivo y aquí no se repite:

```yaml
stages: [verificar, desplegar]

verificar-firma:
  stage: verificar
  tags: [deploy]   # el runner protegido de infra (Semana 15): es el único que coge jobs aquí
  script:
    - 'wget -q --header "JOB-TOKEN: $CI_JOB_TOKEN" -O app.tgz "$BASE/app.tgz"'
    - 'wget -q --header "JOB-TOKEN: $CI_JOB_TOKEN" -O app.sbom.bundle "$BASE/app.sbom.bundle"'
    - cosign verify-blob-attestation --key politicas/cosign.pub --insecure-ignore-tlog=true
      --type spdxjson --bundle app.sbom.bundle app.tgz
  artifacts:
    paths: [app.tgz, app.sbom.bundle]

desplegar:
  stage: desplegar
  tags: [deploy]
  needs:
    - job: verificar-firma
      artifacts: true
    - job: politica
      artifacts: false
```

Las líneas de `wget` van entre comillas simples porque llevan `: ` dentro (`JOB-TOKEN: …`). Sin ellas, YAML las lee como un mapa y el pipeline ni se crea.

---

## 4. Antipatrones

- **Descargar dos veces.** Apartado 2.1.
- **`allow_failure` en la puerta.** Apartado 2.4.
- **La puerta solo en `production`.** `staging` es donde se descubre que la puerta funciona. Si solo existe en `production`, la primera vez que salte será con prisa.
- **Verificar en `app` antes de disparar.** `app` comprobando su propia firma no protege de nada: el que controle `app` controla la comprobación.

---

## 5. Trucos

- Reintentar el job puente `infra` de un pipeline de `app` (`POST /projects/:id/jobs/:id/retry`) crea un pipeline nuevo en `infra/entornos` con **su configuración actual**. Es la forma de probar un cambio en la puerta sin reconstruir `app`.
- `GET /projects/:id/packages/:package_id/package_files` con `| jq -r '.[] | "\(.file_name) \(.file_sha256[0:12]) \(.created_at)"'` enseña si una versión tiene más de un `app.tgz`.

---

## 📚 Recursos Adicionales

- [GitLab: `needs:artifacts`](https://docs.gitlab.com/ci/yaml/#needsartifacts) — qué artefactos recibe un job
- [GitLab: delete a package file](https://docs.gitlab.com/api/packages/#delete-a-package-file) — borrar el archivo falso de una versión
- [SLSA: verifying artifacts](https://slsa.dev/spec/v1.0/verifying-artifacts) — qué debe comprobar quien consume un artefacto

---

## ✅ Checklist de Verificación

- [ ] Sabes por qué `desplegar` usa el artefacto de `verificar-firma` y no descarga
- [ ] Sabes por qué `cosign.pub` vive en `infra/entornos` y con `CODEOWNERS`
- [ ] Puedes contar la rotación de clave en cinco pasos y qué pasa con los *rollback*
- [ ] Sabes qué hacer en cada uno de los tres fallos de la puerta sin tocar la puerta
