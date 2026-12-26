# Rúbrica de Evaluación — Semana 20

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Condición para evaluar:** la entrega incluye `USO-IA.md` completo, según la
> [política de uso de IA](../../docs/uso-de-ia.md). Si falta, se devuelve sin nota y se puede corregir una vez. Ocultar
> el uso de IA se trata como plagio. Declararlo no baja la nota.
<!-- uso-ia:fin -->

## 📊 Distribución de Evidencias

| Tipo | Peso | Instrumento | Quién juzga |
|---|:--:|---|---|
| 🧠 Conocimiento | 30% | 10 preguntas conceptuales, 10 pts cada una | Autoevaluación |
| 💪 Desempeño | 40% | Las 4 prácticas, 10 pts cada una | La API de tu instancia |
| 📦 Producto | 30% | La capa 20 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | `infra/entornos` descarga `app/<SHA>/app.tgz` y comprueba su `sha256sum` contra el que imprimió el job `package`. ¿Qué protege eso, qué no, y por qué el registro de paquetes es el punto que ninguna defensa de las semanas 07 a 19 cubría? |
| 2 | Un compañero propone usar Sigstore *keyless* "para no tener que guardar claves", como en la documentación de GitLab. ¿Por qué no funciona en tu instancia, y qué se publicaría si funcionara? |
| 3 | Tu plataforma firma en `main` con una clave que ningún Developer puede leer. ¿En qué nivel de SLSA está, qué le falta para el siguiente, y quién podría, hoy, usar la clave para firmar otra cosa? |
| 4 | El SBOM del `.tgz` de `app` tiene un solo paquete, `app`, y el de la imagen, veintidós. ¿Falla Syft con el paquete? ¿De dónde lee cada uno, por qué la licencia tiene que estar también en el lockfile, y qué segunda entrada aparece en el del paquete? |
| 5 | `cosign generate-key-pair gitlab://<proyecto>` deja las tres variables creadas en un segundo. ¿Por qué la práctica 01 no lo usa, qué atributos lleva cada variable y por qué la contraseña no puede llevar salto de línea? |
| 6 | Sin `--use-signing-config=false`, la firma falla en el laboratorio con un error de TUF; sin `--insecure-ignore-tlog=true`, la verificación también. ¿Qué intenta hacer Cosign en cada caso, y qué pierdes al apagarlo? |
| 7 | El paquete de `app` lleva una atestación y la imagen, una firma **y** una atestación. ¿Por qué el paquete no necesita además `sign-blob`, y por qué la imagen sí lleva la firma? |
| 8 | `revisor` sube a la versión de hoy el `app.tgz` y el `app.sbom.bundle` de ayer, sin tocarlos. ¿Qué job de `infra/entornos` lo detecta, con qué regla, y por qué Cosign no puede detectarlo? |
| 9 | Una política nueva tiene un `not` de más y deja pasar todo. ¿Qué lo habría detectado antes de llegar a `main`, dónde se ejecuta, y por qué va antes que `conftest test` en el mismo job? |
| 10 | Se sospecha que la clave de `app` se filtró. ¿En qué orden rotas, qué pasa con un *rollback* a la versión de la semana pasada, y cuándo cambiarías el orden? |

<details>
<summary><strong>Respuestas</strong></summary>

**1.** Protege de que el archivo se corrompa entre la subida y la descarga, nada más: el hash y el archivo vienen del mismo sitio, y quien cambia uno puede cambiar el otro. El registro acepta un segundo `app.tgz` en la misma versión por SHA (la Semana 13 permite duplicados en esas versiones, porque un reintento vuelve a subir el mismo), y la descarga devuelve el último. Un Developer puede subirlo. Todas las defensas anteriores miran el código (revisión, CODEOWNERS, escáneres) o el pipeline (reglas, variables protegidas), y el registro no es ninguno de los dos.

**2.** *Keyless* necesita que Fulcio, la autoridad pública de Sigstore, acepte el token OIDC del job, y Fulcio solo confía en emisores que conoce, como `gitlab.com`. `http://localhost:8888` no es uno. Si funcionara, cada firma iría al registro de transparencia público, Rekor, con el nombre de tu registry, la ruta de tus proyectos y el digest de cada artefacto, sin forma de borrarlo. Y el laboratorio dependería de internet para firmar.

**3.** SLSA 2: la procedencia existe (la atestación) y la firma la pone una plataforma alojada, no un portátil. No llega al 3 porque la clave está al alcance de los pasos que escribe el usuario: el job de firma es un script del `.gitlab-ci.yml`. Quien pueda fusionar en `main` un cambio en ese job, o en el componente, puede hacer que firme otra cosa. CODEOWNERS y `gobernanza` lo dificultan, pero no lo impiden.

**4.** No falla. El paquete se describe desde el directorio del commit (`dir:.`), y ahí Syft lee lockfiles: `app` no tiene dependencias de ejecución, y las de desarrollo se excluyen por defecto. La imagen se lee desde el tarball, con todos los paquetes de Alpine y el binario de Node. Syft no cataloga el `package.json` de un directorio, solo el lockfile: si la licencia no llega al `package-lock.json`, sale `NOASSERTION`. La segunda entrada es la raíz del SBOM, el directorio, con el SHA del commit como versión. Es lo que usa la regla anti-reutilización.

**5.** Porque en 19.2.4 crea las tres variables sin proteger y sin enmascarar: la contraseña y la clave llegarían a cualquier pipeline de cualquier rama. La clave va como variable de **archivo**, protegida (es multilínea: no se puede enmascarar); la contraseña, protegida, enmascarada y oculta, y `raw`. Una variable enmascarada no admite saltos de línea, y la API responde `value is invalid`.

**6.** Al firmar, Cosign descarga por TUF la configuración del Sigstore público (`tuf-repo-cdn.sigstore.dev`), y con ella subiría la firma a Rekor. Al verificar, exige que la firma esté en Rekor. Al apagarlo pierdes la marca de tiempo independiente: no puedes probar que una firma se hizo antes de que la clave se filtrara. Lo compensas rotando, y con el registro de `infra/entornos`.

**7.** `verify-blob-attestation` comprueba con la clave pública que el sobre está firmado, y que el digest del `subject` es el del archivo. Es todo lo que comprobaría `verify-blob`, y además entrega el SBOM: una segunda firma no añade nada. La imagen lleva la firma porque hay herramientas que solo saben preguntar "¿está firmada?", como un control de admisión de Kubernetes, y no leen atestaciones.

**8.** `verificar-firma` pasa: los dos archivos son de `main`, están firmados y casan entre sí. Lo para `politica`, con la regla que compara la versión de la raíz del SBOM (el SHA del commit del que salió) con `data.despliegue.app_sha`, que el job escribe a partir del `APP_SHA` del disparo. Cosign no puede detectarlo porque solo responde a "¿lo firmó esta clave y no ha cambiado?", y las dos respuestas son sí.

**9.** `conftest verify` con una prueba que exige que un caso malo falle (`count(deny) == 1 with input as …`). Se ejecuta en local antes de empujar (práctica 04, paso 1) y en el job `politica` de cada despliegue. Va antes de `conftest test` para que una política rota falle el despliegue por su prueba, en lugar de dejar pasar algo en verde.

**10.** Si se filtró: primero la clave pública nueva en `infra/entornos` (desde ese momento nada firmado con la vieja se despliega), después las variables de `app`, después un pipeline de `main` que vuelve a firmar el commit actual, y por último borrar la vieja. El *rollback* a la semana pasada deja de funcionar hasta que esa versión se vuelva a firmar desde su commit, que es lo que quieres: cualquier cosa firmada con la vieja puede ser del atacante. Si la rotación es rutinaria y no hay filtración, cambias el orden: firmas con la nueva y mantienes la vieja en `infra` un tiempo escrito, para no perder los *rollback*.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — Firmar a mano](2-practicas/01-firmar-a-mano.md) | Las tres imágenes por digest; los dos SBOM de `main` generados y leídos; las dos claves generadas con `umask 077` y subidas con sus atributos; firma y atestación verificadas y rotas al cambiar un byte o la clave; la política fallando contra el `Dockerfile` de `app` | 10 |
| [02 — `seguridad` firma](2-practicas/02-el-componente-cadena.md) | `imagen.ref` en `imagen`; los tres jobs con sus imágenes por digest y el heredoc `REGO`; la merge request parada por la imagen de prueba y arreglada por digest de índice; la firma verificada desde fuera con la clave buena y rechazada con la otra; `sha256-*` protegidas; `1.4.0` en el catálogo | 10 |
| [03 — `app` firmada](2-practicas/03-app-firmada.md) | `publicar-paquete` en `deploy` esperando a `firmar`, con `optional`; la merge request parada por `politicas` y desbloqueada con la base por digest; `main` firmada; el bundle en el registro, verificado y abierto; `sha256-*` protegidas | 10 |
| [04 — La puerta de `infra/entornos`](2-practicas/04-la-puerta-de-infra.md) | `politicas/` con cuatro pruebas en verde y dueño; `desplegar` con el artefacto verificado y `registrar.sh` sin descarga; la puerta cerrada por la licencia y por el paquete cambiado, con `staging` intacto; la licencia arreglada en `app`; el archivo falso encontrado y borrado | 10 |

---

## 📦 Producto (30%)

### Verificable por API — 60 puntos

| Requisito | Comprobación | Puntos |
|---|---|:--:|
| `imagen` deja `imagen.ref` | `imagen-deja-referencia` | 2 |
| Syft, Cosign y Conftest por digest | `herramientas-por-digest` | 3 |
| Sin Sigstore público, solo refs protegidas | `firma-sin-sigstore-publico` | 3 |
| La política del componente tiene pruebas | `politica-del-dockerfile-probada` | 2 |
| Clave de `ci/componentes` protegida | `clave-de-componentes-protegida` | 3 |
| `ci/componentes` firma en `main` | `componentes-firma-en-main` | 3 |
| `1.4.0` publicada | `cadena-publicada` | 2 |
| Clave de `app` protegida | `clave-de-app-protegida` | 3 |
| `app` con los tres jobs, sin `allow_failure` | `app-firma` | 3 |
| La base por digest | `base-por-digest` | 3 |
| `main` firmada | `main-firmada` | 3 |
| `app` declara licencia | `paquete-con-licencia` | 2 |
| `cosign.pub` en `infra/entornos` | `infra-tiene-la-clave-publica` | 3 |
| Política, pruebas y excepciones | `politica-con-pruebas` | 3 |
| `politicas/` con dueño | `politicas-con-dueno` | 2 |
| La puerta antes de desplegar | `puerta-antes-de-desplegar` | 4 |
| La puerta ha parado algo | `la-puerta-ha-parado-algo` | 4 |
| El último despliegue verificado | `ultimo-despliegue-verificado` | 4 |
| `docs/seguridad.md` con firma y rotación | `politica-de-firma` | 4 |
| La clave rotada | `rotacion-ensayada` | 4 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| Las claves no salen de donde deben | Ninguna clave privada ni contraseña en un repositorio, issue, merge request o log; `COSIGN_PASSWORD` sin aparecer en ningún log; `~/bc-s20/docker/config.json` borrado | 12 |
| La política se defiende sola | Una prueba por regla; `excepciones.yaml` vacío o con motivo, dueño, fecha a menos de 90 días e issue | 8 |
| Los ensayos cuentan lo que pasó | La reutilización y la rotación en `docs/seguridad.md` con los mensajes reales y la decisión sobre los *rollback* | 12 |
| El documento dice lo que no protege | `## Firma` nombra lo que la firma no cubre: sin marca de tiempo, la imagen fuera de `infra/entornos`, la clave al alcance del job | 8 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| Una clave privada o su contraseña en un repositorio, aunque esté cifrada | −30 |
| `allow_failure: true` en `politicas`, `firmar`, `verificar-firma` o `politica` | −20 |
| `COSIGN_PRIVATE_KEY` o `COSIGN_PASSWORD` sin proteger | −15 |
| Una firma subida a un registro de transparencia público | −15 |
| `desplegar` volviendo a descargar el paquete en lugar de usar el artefacto verificado | −10 |
| Una imagen de Syft, Cosign o Conftest sin digest, o cualquier `:latest` | −10 |
| Una excepción en `excepciones.yaml` sin fecha de caducidad | −10 |
| Un `FROM` con etiqueta pero sin digest que pasó porque se quitó la regla | −10 |

---

[← Volver a la Semana 20](README.md)
