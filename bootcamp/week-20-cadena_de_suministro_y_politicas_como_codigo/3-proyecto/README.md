# Proyecto — Semana 20: solo se despliega lo firmado y con inventario

> Las prácticas dejaron la puerta cerrada y la vieron cerrarse dos veces: por una licencia y por un paquete cambiado a mano. Quedan dos cosas que una puerta no hace sola. Una es el ataque que una firma válida no para: el paquete bueno de ayer, subido como si fuera el de hoy. La otra es el día en que la clave deja de ser de fiar. Este proyecto ensaya las dos y lo pone por escrito en `docs/seguridad.md`, al lado del umbral y los plazos de la Semana 19.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 20** de tu plataforma: `seguridad` `1.4.0` firmando en `main` de `app` y de `ci/componentes`, `infra/entornos` desplegando solo lo que verifica, una clave rotada de verdad, y `docs/seguridad.md` diciendo qué se firma, con qué clave, quién puede hacerlo, qué comprueba la puerta y cómo se rota.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| Los jobs `politicas`, `sbom` y `firmar` de `seguridad` | S21 (el escaneo nocturno lee los SBOM guardados con `trivy sbom`, sin reconstruir imágenes), S24 (el token de Terraform sigue el mismo patrón de variable protegida), S26 (la `v1.0.0` sale firmada por el mismo job) |
| La puerta de `infra/entornos` | S21 (un despliegue parado es una alerta), S25 (las imágenes que despliega el agente son las firmadas por digest), S26 (la auditoría final) |
| `politicas/` con dueño y pruebas | S24 (el gate de Conftest sobre el plan de Terraform sigue el mismo modelo: regla, prueba, excepción con fecha) |
| Las etiquetas `sha256-*` protegidas | S24 (Terraform protege los repositorios de imágenes; esta regla de etiquetas sigue por API, porque el recurso del *provider* falla en CE) |
| `docs/seguridad.md` con firma y rotación | S22 (la clave de firma entra en el inventario de lo que hay que poder restaurar), S26 |

Lo que esta semana deja a medias, a propósito: la firma no tiene marca de tiempo independiente (no hay Rekor), así que una clave robada firma "en el pasado" sin que se note. La rotación lo compensa, pero solo si alguien sabe que tiene que rotar. Y la puerta solo está en `infra/entornos`: un `docker run` de la imagen de `app` en cualquier otro sitio no comprueba nada. Que el clúster se niegue a arrancar lo que no está firmado es otro control, en otro sitio.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 20` contra la API de tu instancia.

1. El componente imagen deja como artefacto la referencia por digest de lo que sube
2. Syft, Cosign y Conftest van fijadas por digest en el componente seguridad
3. El componente firma sin subir nada al Sigstore publico
4. La politica del Dockerfile del componente tiene pruebas y se prueba antes de evaluar
5. componentes guarda su clave de firma en variables protegidas, y la contrasena enmascarada y oculta
6. El ultimo pipeline de main en componentes firmo su imagen de prueba
7. Hay una version 1.4.0 o posterior de componentes en el catalogo
8. app guarda su clave de firma en variables protegidas, y la contrasena enmascarada y oculta
9. El pipeline de app tiene politicas, sbom y firmar, y ninguno admite fallo
10. Cada FROM del Dockerfile de app va fijado por digest
11. El ultimo pipeline de main en app esta en verde y paso politicas, sbom y firmar
12. app declara su licencia en package.json y en el lockfile
13. infra/entornos tiene versionada la clave publica con la que verifica
14. infra/entornos tiene la politica del paquete, sus pruebas y el archivo de excepciones
15. Las politicas y la clave de infra/entornos tienen dueno en CODEOWNERS
16. infra/entornos verifica la firma y la politica antes de desplegar, sin admitir fallo
17. La puerta de infra/entornos ha parado un despliegue por la firma y otro por la politica
18. El ultimo despliegue de infra/entornos paso la firma y la politica y llego al destino
19. docs/seguridad.md de app dice que se firma, con que clave y como se rota
20. La clave publica de infra/entornos se ha rotado al menos una vez

Las prácticas 01 a 04 dejan en verde los 18 primeros. El 19 y el 20 son este proyecto.

---

## 🛠️ Lo que haces en el proyecto

### 0. Preparar el terreno

Desde la terminal de las prácticas, con `HR`, `esperar`, `fusionar`, `cosign` e `infra_otra_vez` (práctica 04, paso 3) definidos. Si la cerraste, repite el paso 0 de la práctica 01 y pega `infra_otra_vez`. Y apunta el pipeline de `main` de `app` sobre el que vas a reintentar:

```bash
cd /ruta/a/tus/clones/app && git switch main && git pull --ff-only
PIPE=$(curl -s -H "$H" "$API/projects/$P/pipelines?ref=main&source=push&per_page=1" | jq -r '.[0].id')
SHA=$(git rev-parse HEAD); ANTERIOR=$(git rev-parse HEAD~1)
echo "$SHA $ANTERIOR"
curl -s -o /dev/null -w '%{http_code}\n' -H "$H" "$API/projects/$P/packages/generic/app/$ANTERIOR/app.sbom.bundle"
```

`200` al final: el commit anterior de `main` (el de la práctica 03, si no has fusionado nada más) también tiene su paquete firmado. Si da `404`, busca en `git log --first-parent` un commit de `main` posterior a la práctica 03 y úsalo como `ANTERIOR`.

### 1. El paquete bueno de ayer

Es el ataque que una firma válida no para (teoría 04, apartado 2.3). `revisor` sube a la versión de hoy el paquete y la atestación de `ANTERIOR`: los dos firmados por `main`, sin un byte cambiado.

```bash
mkdir -p ~/bc-s20/ayer && cd ~/bc-s20/ayer
for f in app.tgz app.sbom.bundle; do
  curl -s -H "$H" -o "$f" "$API/projects/$P/packages/generic/app/$ANTERIOR/$f"
  curl -s --request PUT -H "$HR" --upload-file "$f" "$API/projects/$P/packages/generic/app/$SHA/$f" | jq -c .
done
cd - > /dev/null
infra_otra_vez
for n in verificar-firma politica; do
  J=$(curl -s -H "$H" "$API/projects/$PI/pipelines/$DI/jobs" | jq -r ".[] | select(.name == \"$n\") | .id")
  curl -s -H "$H" "$API/projects/$PI/jobs/$J/trace" | grep -a 'Verified OK\|FAIL' | head -2
done
```

Lo que tiene que salir: `verificar-firma` pasa (`Verified OK`) y `politica` falla con `el SBOM es del commit <ANTERIOR> y se pide desplegar <SHA>`. Si `ANTERIOR` es de antes de la práctica 04, paso 4, sale además `app 0.2.0 no declara licencia`: el paquete de ayer tampoco la tenía. Sin la regla del commit, `staging` habría vuelto a la versión de ayer con todas las firmas en regla.

Cierra el incidente como en la práctica 04, paso 6, pero con **dos** archivos falsos: el `app.tgz` y el `app.sbom.bundle` más recientes de la versión. Después, `infra_otra_vez` en verde, y `rm -rf ~/bc-s20/ayer`.

### 2. Rotar la clave de `app`

Ensaya el procedimiento de la teoría 06 (apartado 2.3) como si la clave se hubiera filtrado: desde el paso 2, nada firmado con la vieja se despliega.

1. Par nuevo, en `~/bc-s20/claves/app-2`, con el mismo bloque de la práctica 01 (paso 2) cambiando la carpeta.
2. En `infra/entornos`, `politicas/cosign.pub` sustituida por la nueva, en un commit firmado a `main`. `infra_otra_vez`: `verificar-firma` falla. El paquete de `main` está firmado, pero con la clave que ya no vale.
3. En `app`, las dos variables sustituidas con `PUT …/variables/COSIGN_PRIVATE_KEY` y `PUT …/variables/COSIGN_PASSWORD`, con los mismos `--form` que el `POST`.
4. Un pipeline nuevo de `main` en `app`: `POST /projects/:id/pipeline` con `ref=main`. Firma otra vez el mismo commit, con la clave nueva, y sube la atestación a la misma versión. El disparo a `infra/entornos` sale en verde.
5. `~/bc-s20/claves/app` borrada, y `app-2` renombrada a `app`.

Apunta lo que pasa en cada paso, con los mensajes de error tal como salen: van a `docs/seguridad.md`.

### 3. `docs/seguridad.md`

El documento de la Semana 19 gana dos secciones, con estos títulos exactos (los busca el verificador):

- **`## Firma`**: qué se firma (imagen y paquete), dónde vive cada clave y con qué atributos, quién puede firmar (y por qué un Developer no), qué comprueba la puerta de `infra/entornos` y en qué orden, y qué no comprueba (sin Rekor, ni marca de tiempo; la imagen fuera de `infra/entornos`)
- **`## Rotación`**: cuándo se rota, el procedimiento en el orden en que lo hiciste, qué pasó con los *rollback* y qué decidiste: si la vieja se borra al momento o se mantiene un tiempo, y por qué

Y la sección `## Excepciones` de la Semana 19 gana una línea: las excepciones a la política de despliegue van en `politicas/excepciones.yaml` de `infra/entornos`, con `paquete`, `motivo`, `dueno` y `caduca`.

```bash
IID=$(curl -s --request POST "$API/projects/$P/issues" -H "$H" \
  --data-urlencode "title=docs: firma, puerta y rotación" --data-urlencode "description=Ver Semana 20." | jq -r .iid)
git switch -c "$IID-firma-y-rotacion"
"${EDITOR:-nano}" docs/seguridad.md
git add docs/seguridad.md && git commit -S -m "docs: qué se firma, qué comprueba la puerta y cómo se rota la clave"
git push -u origin HEAD -o merge_request.create -o merge_request.target=main \
  -o merge_request.title="docs: firma y rotación" -o merge_request.description="Closes #$IID"
MR=$(curl -s -H "$H" "$API/projects/$P/merge_requests?source_branch=$(git branch --show-current)&state=opened" | jq -r '.[0].iid')
fusionar "$P" "$MR"
```

### 4. Cerrar

```bash
curl -s --request DELETE "$API/personal_access_tokens/self" -H "$HR" -w '%{http_code}\n'
rm -f ~/bc-s20/docker/config.json ~/bc-s20/prueba.key ~/bc-s20/prueba.pub
ls ~/bc-s20/claves
```

`204`: el token de `revisor` de esta semana, revocado. `config.json` llevaba tu token, y el par de usar y tirar de la práctica 01 ya no sirve para nada. En `claves/` quedan `app` y `componentes`, las privadas de verdad: que no salgan de ahí.

---

## 🎨 Criterios de calidad

Lo que la API no ve y la rúbrica sí:

- Ninguna clave privada ni contraseña en un repositorio, un issue, una descripción de merge request ni un log
- `COSIGN_PASSWORD` no aparece en ningún log de job, ni enmascarada
- La política de `infra/entornos` tiene una prueba por regla, y las pruebas pasan antes de que la política se use
- `politicas/excepciones.yaml` está vacío, o cada excepción tiene motivo, dueño, una fecha a menos de 90 días y un issue que la sigue
- El ensayo de rotación cuenta lo que pasó, con los mensajes reales, no lo que debería pasar
- `docs/seguridad.md` lo entiende alguien que no ha hecho esta semana, y dice qué **no** protege la firma

---

## 💡 Adaptación a tu dominio

| Dominio | Qué cambia |
|---|---|
| Biblioteca (el del ejemplo) | `UNLICENSED`: el código es de la biblioteca. Si algún día se publica, la licencia cambia y la política sigue pidiendo que exista |
| Clínica veterinaria | Una regla más en `paquete.rego` para `production`: ningún paquete con `licenseDeclared` desconocido, ni siquiera con excepción. `data.despliegue` gana `entorno` |
| Tienda en línea | La rotación tiene fecha fija (cada 90 días) y un issue programado que la recuerda; la clave vieja se mantiene 7 días para poder volver atrás tras un despliegue de viernes |
| Gestión de incidencias | El paquete lo despliegan varios clientes: `cosign.pub` se publica en la documentación para que ellos también verifiquen, y la rotación se anuncia antes |

---

## 🚦 Cómo entregarlo

No hay nada que subir a ningún sitio. El entregable **es el estado de tu instancia**: `ci/componentes` en `1.4.0` con su clave, `app` firmando en `main` con su `docs/seguridad.md`, e `infra/entornos` con `politicas/` y la puerta.

```bash
cd /ruta/a/bc-gitlab
./scripts/verificar-semana.sh 20
```

```
20 de 20 verificaciones superadas.
```

---

## 🧯 Errores comunes

| Error | Cómo se detecta | Solución |
|---|---|---|
| En el paso 1, `politica` pasa | `ANTERIOR` y `SHA` son el mismo commit, o la regla del commit no está | `echo "$SHA $ANTERIOR"`; prueba `test_otro_commit_falla` de la práctica 04 |
| `ultimo-despliegue-verificado` en rojo tras el paso 1 | El último pipeline de `infra/entornos` es el del ataque | Borra los dos archivos falsos y `infra_otra_vez` |
| En el paso 2.4, `verificar-firma` sigue fallando | La versión tiene la atestación vieja más reciente que la nueva, o `firmar` usó la clave vieja | `package_files` de la versión; el log de `firmar` del pipeline nuevo |
| `rotacion-ensayada` en rojo | `politicas/cosign.pub` solo tiene un commit en `main` | El paso 2.2 no llegó a `main` |
| `politica-de-firma` en rojo | Faltan `## Firma` o `## Rotación` tal cual, o no está en `main` | Los dos títulos de segundo nivel, y la fusión |
| `main-firmada` en rojo tras el paso 3 | El pipeline de `main` del documento falló en `firmar` | Las variables del paso 2.3: `PUT` con `--form "value=<archivo"` para la clave |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 19](../../week-19-seguridad_del_pipeline_con_herramientas_oss/3-proyecto/README.md) | **Proyecto Semana 20** | [Proyecto Semana 21](../../week-21-observabilidad_slo_y_troubleshooting/3-proyecto/README.md) |

[← Volver a la Semana 20](../README.md)
