# Del tag a la release

> El tag construye, el canario decide y la release anuncia. En ese orden.

## 🎯 Objetivos

- Separar tag, imagen y release
- Explicar por qué no se publica el SHA antes de etiquetar
- Enumerar qué demuestra cada firma

---

## 1. Qué problema resuelve

En la Semana 08 el tag y la release salían casi a la vez: `app` era una librería y no había nada que desplegar. Ahora hay un clúster, un canario que puede decir que no, y una imagen firmada. El orden importa.

![Del tag a la release](../0-assets/01-del-tag-a-la-release.svg)

---

## 2. El tag vuelve a construir

El componente `imagen` corre en `main` y también en los tags. El commit es el mismo; la imagen, no. Medido en la instancia del bootcamp, con el mismo commit:

| Pipeline | Etiquetas que escribe | Digest |
|---|---|---|
| `main` | `1918539d` | `sha256:00242d3d…` |
| `v1.0.0` | `1918539d` y `1.0.0` | `sha256:ce3b0763…` |

Cada construcción guarda sus propias fechas, así que el digest cambia. Y el segundo pipeline **pisa** la etiqueta `1918539d` del primero.

Si publicas el SHA en el clúster y etiquetas después, los nodos que ya tenían la imagen siguen con la antigua y los que la bajen de nuevo reciben la otra. Mismo nombre, dos contenidos. Las dos están firmadas y nada se queja.

La solución es el orden:

1. El CHANGELOG entra en `main`.
2. El tag firmado construye, escanea y firma.
3. Cuando ese pipeline acaba, se publica su SHA en `infra/gitops`.
4. El canario llega al 100 %.
5. Se crea la release.

---

## 3. ¿Y si el canario dice que no?

El tag `v1.0.0` existe, está protegido y no se mueve. Lo que **no** existe es la release: nadie ha recibido el anuncio. Reviertes en `infra/gitops`, arreglas en `main` y la siguiente es la `v1.0.1`.

Un número gastado no cuesta nada. Un tag que se mueve cuesta la confianza en todos los demás.

---

## 4. Qué demuestra cada firma

| Firma | Quién la pone | Qué demuestra | Qué no demuestra |
|---|---|---|---|
| Del commit (SSH) | Tú | Que el cambio es tuyo | Que esté revisado |
| Del tag (SSH) | Tú | Que tú decidiste que esto es la `1.0.0` | Que la imagen salga de ahí |
| De la imagen (Cosign) | El pipeline | Que pasó por tu pipeline, con todas sus puertas | Que no tenga errores |
| SBOM atestado (Cosign) | El pipeline | Qué llevaba dentro ese día | Que siga sin vulnerabilidades |

Ninguna sustituye a otra. Juntas permiten a alguien de fuera ir de la imagen que corre hasta la persona que lo decidió.

Por API, `GET /projects/:id/repository/tags/:tag/signature` dice de qué tipo es la firma de un tag, y da `404` si no la tiene. Con SSH solo devuelve `{"signature_type":"SSH"}`: que sea **válida** lo comprueba `git tag -v`.

---

## 5. La evidencia

Al crear una release, GitLab guarda una **evidencia** (**Free**): un JSON con el estado de la release, sus hitos y sus issues en ese momento. Es la foto de lo que se prometió. Si después alguien edita las notas, la evidencia no cambia.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Publicar en el clúster y etiquetar después | Una etiqueta de imagen, dos contenidos | Etiquetar primero |
| Crear la release al empujar el tag | Anuncias algo que el canario puede rechazar | La release, al final |
| Borrar y repetir `v1.0.0` | Quien ya lo bajó tiene otra cosa con el mismo nombre | `v1.0.1` |

---

## 📚 Para seguir

- [Releases y evidencias](https://docs.gitlab.com/user/project/releases/release_evidence/)
- [SLSA — niveles de la cadena de suministro](https://slsa.dev/spec/v1.0/levels)

[← Volver a la Semana 26](../README.md)
