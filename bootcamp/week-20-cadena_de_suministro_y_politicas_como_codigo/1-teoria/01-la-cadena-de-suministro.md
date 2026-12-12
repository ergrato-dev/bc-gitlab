# La cadena de suministro

> La Semana 19 cerró la puerta de la fusión: nada llega a `main` sin pasar cuatro escáneres. Pero el escaneo pasa en un pipeline y el despliegue en otro, días después, con un archivo descargado de un registro donde cualquier Developer puede subir. Entre los dos no hay nada que diga que lo que llega a producción es lo que se escaneó. Esta semana pone ese algo: un inventario de cada artefacto, una firma que solo puede poner `main`, y una política que `infra/entornos` comprueba antes de desplegar.

---

## 🎯 Objetivos

- Recorrer el camino de un artefacto desde el commit hasta el destino y señalar dónde se puede cambiar sin que nadie lo vea
- Distinguir las cuatro piezas de la semana (inventario, firma, atestación, política) y qué pregunta responde cada una
- Situar tu plataforma en los niveles de SLSA y explicar por qué no llega al 3
- Saber qué ofrece GitLab y en qué tier, y con qué lo sustituyes en CE

---

## 1. Qué problema resuelve

Sigue el `.tgz` de `app` desde la Semana 14:

1. Un merge request pasa los cuatro escáneres y se fusiona.
2. El pipeline de `main` ejecuta `npm pack` y sube `app.tgz` al registro de paquetes con el SHA como versión.
3. `app` dispara `infra/entornos` con `APP_SHA`.
4. `infra/entornos` descarga `app/<SHA>/app.tgz` y lo lleva al destino por SSH.

En el paso 4, `infra/entornos` sabe un **nombre** (`app/<SHA>/app.tgz`), no un **contenido**. Cualquiera con permiso de escritura en el registro de paquetes de `app` puede subir otro archivo con ese nombre, y un Developer lo tiene. La Semana 13 dejó las versiones por SHA abiertas a duplicados (un reintento del job vuelve a subir el mismo), y la descarga devuelve **el último** archivo subido. El paquete que se despliega puede no haber pasado por el paso 2, ni por los escáneres del paso 1.

Hay más sitios por donde entrar:

| Dónde | Qué cambia | Quién lo para hoy |
|---|---|---|
| Una dependencia | Una versión comprometida que se publica y se retira en días | Nadie, salvo la regla de no fijar versiones de menos de 7 días |
| El job de construcción | Un script que añade algo al `.tgz` después del escaneo | La revisión del `.gitlab-ci.yml` y CODEOWNERS (Semana 07) |
| El registro | Un segundo `app.tgz` subido a mano a la versión de un SHA bueno | Nadie |
| El despliegue | Un `APP_SHA` de una rama que nunca pasó los escáneres | Las reglas de `publicar-paquete` (solo `main`, `release/*` y tags) |

La tercera fila es la grave. Todas las defensas que llevas construidas miran el código o el pipeline, y el registro está fuera de los dos.

---

## 2. Cómo funciona

### 2.1 Cuatro preguntas, cuatro piezas

![El camino del artefacto](../0-assets/01-el-camino-del-artefacto.svg)

| Pregunta | Pieza | Herramienta |
|---|---|---|
| ¿Qué lleva dentro? | **SBOM** (*software bill of materials*): la lista de paquetes, versiones y licencias | Syft |
| ¿Lo hice yo? | **Firma**: un hash del artefacto cifrado con una clave privada que solo tiene `main` | Cosign |
| ¿Lo hice yo **y** lleva esto? | **Atestación**: una afirmación sobre el artefacto (su SBOM, por ejemplo), firmada | Cosign |
| ¿Lo acepto? | **Política**: reglas escritas que el despliegue evalúa | Conftest |

Las tres primeras se producen en el pipeline de `app`, una vez. La cuarta se evalúa en `infra/entornos`, cada vez que se despliega. Si el archivo cambió un solo byte desde que se firmó, la verificación falla. Da igual quién lo subió y cómo se llame.

### 2.2 Firmar no es escanear

Una firma dice **quién** produjo un artefacto, no **si es bueno**. Si firmas lo que acaba de salir de un pipeline rojo, la firma es válida y el artefacto sigue roto. Por eso el orden importa:

1. Se construye.
2. Se escanea (Semana 19).
3. Solo si todo pasa, y solo en `main` o en un tag protegido, se firma.

La firma pasa a significar "este artefacto salió de `main` después de pasar los escáneres". El despliegue no necesita volver a escanear: le basta con comprobar la firma.

### 2.3 SLSA: hasta dónde llegas

[SLSA](https://slsa.dev/spec/v1.0/levels) (*Supply-chain Levels for Software Artifacts*) gradúa la confianza en cómo se construyó un artefacto. La versión 1.0 tiene un camino de construcción con cuatro niveles:

| Nivel | Qué exige | Tu plataforma |
|---|---|---|
| 0 | Nada | Antes de esta semana |
| 1 | Existe una **procedencia**: un documento que dice cómo se construyó (qué fuente, qué plataforma, qué parámetros) | Sí: la atestación del SBOM y el registro de `infra/entornos` |
| 2 | La procedencia la genera y la firma una **plataforma de construcción alojada**, no el desarrollador en su portátil | Sí: la firma el runner en `main`, con una clave que ningún Developer puede leer |
| 3 | La plataforma está **endurecida**: los pasos que escribe el usuario no pueden tocar la clave de firma ni influirse entre ejecuciones | No |

No llegas al 3 porque la clave está en una variable CI/CD y el job de firma es un script que tú escribes: si alguien con permiso para fusionar en `main` cambia ese script, puede usar la clave para firmar otra cosa. Las protecciones de la Semana 07 (CODEOWNERS sobre `.gitlab-ci.yml`, aprobación obligatoria) lo hacen difícil, pero no imposible. Llegar al nivel 3 exige que la firma la haga algo fuera del job: un servicio de firma propio o el *keyless* de Sigstore con un emisor OIDC en el que confíe.

### 2.4 Por qué no *keyless*

Sigstore permite firmar sin gestionar claves: el job presenta un token OIDC, la autoridad pública (Fulcio) emite un certificado de diez minutos para esa identidad, y la firma queda en un registro de transparencia público (Rekor). GitLab lo documenta y funciona en GitLab.com.

En tu instancia no:

- Fulcio solo acepta tokens de emisores que conoce, y `http://localhost:8888` no es uno de ellos.
- Rekor es **público**. Cada firma publicaría el nombre de tu registry, el de tus proyectos y el digest de cada artefacto, sin forma de borrarlos.
- El laboratorio no necesita salir a internet para desplegar, y no tiene por qué empezar ahora.

Así que firmas con un par de claves: la privada en una variable protegida de `app`, la pública versionada en `infra/entornos`. Es el modelo de las claves SSH de despliegue de la Semana 14, y se rota igual.

---

## 3. Qué ofrece GitLab, y en qué tier

| Función | Tier | En CE |
|---|---|---|
| Firma *keyless* con Sigstore e `id_tokens` | Free, pero solo con el Fulcio público, que no confía en tu instancia | Cosign con par de claves (esta semana) |
| Procedencia de artefactos del runner (`RUNNER_GENERATE_ARTIFACTS_METADATA`) | Free | La ves en la teoría 04 |
| Lista de dependencias y exportación del SBOM | Ultimate | Syft, con el SBOM como artefacto y como atestación |
| Políticas de seguridad (ejecución de escaneos, aprobaciones por hallazgos) | Ultimate | Las `rules` del componente `seguridad` (Semana 19) y Conftest en el despliegue |
| *Compliance frameworks* y *pipelines* de cumplimiento | Ultimate | Conftest como gate de `infra/entornos` |

---

## 4. Antipatrones

- **Firmar en cada rama.** Si una rama de feature puede firmar, la firma deja de distinguir lo que pasó por `main`. La clave va en una variable **protegida**: solo llega a las ramas y tags protegidos.
- **Verificar por nombre.** `curl …/app/$APP_SHA/app.tgz` y `sha256sum` comparan el archivo consigo mismo. Un hash solo protege si viene de una fuente en la que confías más que en el archivo, y eso es la firma.
- **Política en un wiki.** "No desplegamos nada sin licencia declarada" no para un despliegue. Una regla en Rego que hace fallar el job sí.
- **Mirar solo la imagen.** `infra/entornos` despliega el `.tgz`, no la imagen. Firmar solo la imagen deja sin firmar lo único que llega al destino.

---

## 5. Trucos

- El SHA del commit no identifica el **contenido** de un paquete: dos `npm pack` del mismo commit pueden dar archivos distintos (fechas, orden). Lo que se firma es el **digest** del archivo, `sha256sum app.tgz`. El SHA es la etiqueta.
- `GET /projects/:id/packages/:package_id/package_files` lista **todos** los archivos de una versión, con su `file_sha256` y su `created_at`. Dos `app.tgz` en la misma versión por SHA es la huella del ataque de la sección 1.

---

## 📚 Recursos Adicionales

- [SLSA v1.0: Security levels](https://slsa.dev/spec/v1.0/levels) — los cuatro niveles del camino de construcción
- [SLSA v1.0: Threats](https://slsa.dev/spec/v1.0/threats) — de dónde sale la tabla de la sección 1
- [GitLab: Use Sigstore for keyless signing](https://docs.gitlab.com/ci/yaml/signing_examples/) — el modelo *keyless* en GitLab.com, para comparar

---

## ✅ Checklist de Verificación

- [ ] Puedes señalar en el camino del `.tgz` el punto que ninguna defensa de las semanas 07 a 19 cubre
- [ ] Sabes qué pregunta responde el SBOM, la firma, la atestación y la política
- [ ] Puedes explicar por qué tu plataforma está en SLSA 2 y qué haría falta para el 3
- [ ] Sabes por qué no usas Sigstore *keyless* en una instancia propia
