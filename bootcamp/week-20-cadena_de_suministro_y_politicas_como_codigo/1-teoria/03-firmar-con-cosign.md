# Firmar con Cosign

> Una firma es una promesa que se puede comprobar sin fiarse de quien la trae: "este digest salió de `main` de `app`". Cosign la pone sobre una imagen del registry o sobre un archivo suelto, con una clave que solo existe en una variable protegida. Lo difícil no es firmar: es que la clave no llegue a donde no debe, y que Cosign no publique tus digests en un registro público por defecto.

---

## 🎯 Objetivos

- Firmar una imagen **por digest** y un archivo con `sign-blob`, y verificar los dos
- Saber dónde guarda GitLab la firma de una imagen y qué pasa con ella en la limpieza
- Guardar la clave privada y su contraseña en variables que solo llegan a `main` y a los tags protegidos
- Desactivar el Sigstore público en Cosign 3 y saber qué deja de comprobarse

---

## 1. Qué problema resuelve

`infra/entornos` necesita saber, de un archivo que acaba de descargar, si salió del pipeline de `main` de `app`. Un hash publicado al lado no sirve: el que puede cambiar el archivo puede cambiar el hash. Hace falta algo que **solo** pueda producir `main`, y que cualquiera pueda comprobar sin poder producirlo. Eso es una firma asimétrica: la clave privada firma, la pública verifica, y la pública no sirve para firmar.

---

## 2. Cómo funciona

### 2.1 Qué se firma

Cosign firma un **digest**, nunca un nombre:

| Comando | Firma | Dónde deja la firma |
|---|---|---|
| `cosign sign <registro>/<ruta>@sha256:…` | El manifiesto de la imagen | En el mismo repositorio del registry |
| `cosign sign-blob --bundle x.bundle app.tgz` | El `sha256` del archivo | En `x.bundle`, un JSON que guardas tú |

Si le pasas una etiqueta (`…/app:47b75751`), Cosign la resuelve a digest en ese momento y avisa. Entre la resolución y la firma, la etiqueta puede moverse. El componente `imagen` deja `imagen.ref` con el digest exacto que acaba de subir (práctica 02), y `firmar` firma eso.

### 2.2 Dónde queda la firma de una imagen

El registro de GitLab 19.2 guarda la firma como una **etiqueta más** del repositorio, con el digest de la imagen en el nombre:

```
47b75751    a605c2b9    sha256-6f649fac51ad2b449a59c2f12a9419d23d096368e545cacc54195baba3eb3dd6
```

Es el respaldo de OCI 1.1 para los registries que no sirven la API de *referrers*. Tiene tres consecuencias:

- **La ves en `Deploy → Container registry`** y en `GET …/registry/repositories/:id/tags`. No es basura: no la borres a mano.
- **La política de limpieza de la Semana 13 no la toca.** `name_regex_delete: [0-9a-f]{8}` exige el nombre entero, y `sha256-…` no lo cumple. Si borras la imagen, la firma queda huérfana y hay que borrarla aparte.
- **La protección de etiquetas aplica.** Una regla `sha256-.*` con `minimum_access_level_for_push: maintainer` impide que un Developer suba una firma falsa. No le serviría de nada sin la clave, pero así ni siquiera ensucia el repositorio.

### 2.3 La clave

`cosign generate-key-pair` escribe `cosign.key` (la privada, cifrada con una contraseña) y `cosign.pub`. En el pipeline, la privada va en una **variable de tipo archivo** y la contraseña en otra:

| Variable | Tipo | Protegida | Enmascarada | Por qué |
|---|---|---|---|---|
| `COSIGN_PRIVATE_KEY` | Archivo | Sí | No (es multilínea) | El job recibe una ruta; `--key "$COSIGN_PRIVATE_KEY"` |
| `COSIGN_PASSWORD` | Variable | Sí | Sí, y oculta | Cosign la lee del entorno sin que la pases |

"Protegida" es lo que hace que una rama de feature no pueda firmar: la variable solo llega a los pipelines de ramas y tags protegidos. La clave cifrada sola no sirve sin la contraseña, y la contraseña sola no sirve sin la clave. Se guardan en variables distintas para que un error de configuración en una no exponga las dos.

Cosign tiene un atajo, `cosign generate-key-pair gitlab://<proyecto>`, que crea las tres variables (`COSIGN_PRIVATE_KEY`, `COSIGN_PASSWORD`, `COSIGN_PUBLIC_KEY`) directamente en el proyecto. En 19.2.4 las crea **sin proteger y sin enmascarar**: la contraseña llega en claro a cualquier pipeline de cualquier rama. Por eso la práctica 01 genera el par en tu máquina y sube cada variable con la API, con sus atributos.

### 2.4 Sin Sigstore público

Cosign 3 está pensado para el Sigstore público. Si no le dices otra cosa:

1. Descarga por TUF la configuración de firma de `tuf-repo-cdn.sigstore.dev`.
2. Sube cada firma al registro de transparencia público, Rekor.
3. Al verificar, exige que la firma esté en Rekor.

En tu laboratorio, el paso 1 falla sin internet. El paso 2 publicaría para siempre el nombre de tu registry y los digests de tus artefactos (teoría 01, apartado 2.4). Así que se desactivan los tres:

```bash
cosign sign-blob --key cosign.key --use-signing-config=false --tlog-upload=false -y --bundle app.tgz.bundle app.tgz
cosign verify-blob --key cosign.pub --insecure-ignore-tlog=true --bundle app.tgz.bundle app.tgz
```

| Flag | Qué desactiva |
|---|---|
| `--use-signing-config=false` | La configuración por TUF |
| `--tlog-upload=false` | La subida a Rekor |
| `-y` | La pregunta interactiva de "¿aceptas publicar en un registro público?" |
| `--insecure-ignore-tlog=true` | Al verificar, la búsqueda en Rekor |

Cosign 3.1.4 marca los dos primeros como *deprecated* y lo avisa en cada firma. Anuncia un flag de firma *offline* que los sustituirá. Cuando llegue, se cambian en el componente y en ningún sitio más.

Lo que pierdes sin Rekor: una marca de tiempo independiente. Sin ella, una firma hecha con una clave robada después del robo es indistinguible de una hecha antes. Lo compensas rotando la clave si se filtra (teoría 06) y con el registro de `infra/entornos`, que dice qué se desplegó y cuándo.

### 2.5 Llegar al registry desde el job

Es la trampa del *realm* de la Semana 13: el registry pide autenticarse en `http://localhost:8888/jwt/auth`, que desde un job no existe. El arreglo es el mismo que en `imagen`: pedir el token a `$CI_SERVER_URL/jwt/auth` con el `CI_JOB_TOKEN` y escribirlo como `registrytoken` en un `config.json`. Cosign lee la misma configuración de Docker que kaniko. Y en el laboratorio, `--allow-http-registry`, porque el registry no tiene TLS.

---

## 3. Cómo se configura

Las imágenes oficiales de Cosign no traen shell; la variante `-dev` añade busybox y corre como el usuario `65532`:

```yaml
firmar:
  image:
    name: ghcr.io/sigstore/cosign/cosign:v3.1.4-dev@sha256:8af1a2cf9fba903fdfc6bdafdc25f7b13ef34ad722095543ea787fb96f7240c1
    entrypoint: [""]
  rules:
    - if: $CI_COMMIT_REF_PROTECTED != "true"
      when: never
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
    - if: $CI_COMMIT_TAG
  script:
    - ': "${COSIGN_PRIVATE_KEY:?La clave no ha llegado: firmar solo corre en ramas y tags protegidos}"'
    - cosign sign --key "$COSIGN_PRIVATE_KEY" --use-signing-config=false --tlog-upload=false -y "$(cat imagen.ref)"
```

La primera regla repite lo que ya hace la variable protegida. Así, si mañana alguien desprotege la variable por error, el job sigue sin correr en ramas que no deben firmar. La línea `: "${…:?…}"` falla con un mensaje legible en vez de con el `no such file` de Cosign.

---

## 4. Antipatrones

- **Firmar una etiqueta.** `cosign sign …/app:latest` firma lo que la etiqueta apunte en ese segundo. Se firma el digest que salió del build.
- **La clave en el repositorio**, aunque esté cifrada. La contraseña acaba en el mismo sitio tarde o temprano. En el repositorio solo va `cosign.pub`.
- **Una clave para toda la plataforma.** Si `app` y `ci/componentes` firman con la misma, una filtración en cualquiera de los dos obliga a rotarla en todos, y `infra/entornos` no puede distinguir quién firmó. Un par por proyecto que firma.
- **`gitlab://` y a otra cosa.** Ver el apartado 2.3: revisa siempre los atributos de las variables que crea una herramienta.

---

## 5. Trucos

- `cosign tree --allow-http-registry <imagen>@sha256:…` lista lo que cuelga de una imagen: firmas y atestaciones.
- `cosign verify … -o json | jq '.[0].critical'` muestra lo que se firmó de verdad: `docker-manifest-digest` y el tipo.
- Una firma hecha con otra clave da `accepted signatures do not match threshold, Found: 0, Expected 1`. No dice "clave equivocada": lo dice así.

---

## 📚 Recursos Adicionales

- [Cosign: signing containers](https://docs.sigstore.dev/cosign/signing/signing_with_containers/) — `sign` y sus opciones
- [Cosign: signing blobs](https://docs.sigstore.dev/cosign/signing/signing_with_blobs/) — `sign-blob` y el formato *bundle*
- [Cosign: key management](https://docs.sigstore.dev/cosign/key_management/overview/) — `generate-key-pair` y los proveedores (`gitlab://` entre ellos)
- [GitLab: CI/CD variables, protected and masked](https://docs.gitlab.com/ci/variables/) — protegida, enmascarada, oculta

---

## ✅ Checklist de Verificación

- [ ] Sabes por qué se firma un digest y de dónde lo saca `firmar`
- [ ] Sabes dónde aparece la firma de una imagen en el registry y por qué la limpieza no la borra
- [ ] Puedes explicar qué hace cada uno de los cuatro flags que apagan el Sigstore público
- [ ] Sabes qué atributos llevan `COSIGN_PRIVATE_KEY` y `COSIGN_PASSWORD`, y por qué no usas `gitlab://`
