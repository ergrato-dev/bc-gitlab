# Documentación que no miente

> La documentación no se queda vieja porque nadie escriba. Se queda vieja porque nadie se entera.

## 🎯 Objetivos

- Reunir documentos de varios repositorios sin copiarlos
- Decidir qué se genera y qué se escribe
- Elegir quién puede leer el resultado

---

## 1. Qué problema resuelve

Tu plataforma está documentada en cinco repositorios y una wiki. Cada documento está donde debe: junto al código que describe, y cambia en la misma MR. Pero alguien que llega nuevo no sabe ni que existen.

La salida fácil es copiarlo todo a un repositorio `documentacion`. A la semana siguiente, la copia y el original dicen cosas distintas, y nadie sabe cuál manda.

---

## 2. Reunir, no copiar

El sitio se **construye** cada noche leyendo los originales por la API. Nadie edita el sitio. Si algo está mal, se corrige en su repositorio y mañana aparece bien.

Cada página acaba con su origen:

```text
Fuente: infra/plataforma/docs/recuperacion.md, commit 00cbd45d.
```

Con eso, quien lee sabe dónde corregir y de qué momento es lo que está leyendo.

Un documento que falta hace fallar el job. Que un enlace muera en silencio es lo que mata estos sitios.

---

## 3. Qué se genera y qué se escribe

| Pregunta | Quién la contesta | Dónde |
|---|---|---|
| ¿Cómo está la plataforma **ahora**? | Una máquina | `estado.md`, de la auditoría |
| ¿Qué proyectos hay y con qué ajustes? | Una máquina | Terraform |
| ¿Cómo se vuelve atrás? | Una persona | El `README` de `infra/gitops` |
| ¿**Por qué** es así? | Una persona | Los ADR |

La regla: si una máquina puede saberlo, que no lo escriba una persona. Las personas escriben motivos y procedimientos.

Por eso la portada del sitio es el resultado de la auditoría, y se publica **también cuando está en rojo**. Un estado que solo se enseña cuando es bueno no es un estado.

---

## 4. Quién lo lee

El sitio junta en un solo lugar documentos de proyectos con permisos distintos. Quien pueda leer el sitio los lee todos, aunque no sea miembro del proyecto de origen.

Dos decisiones salen de ahí:

- El acceso a Pages, *Only project members* (**Free**, Semana 14).
- El sitio vive en `ci/automatizacion`: su bot ya lee todo el grupo con `read_api`, y no hace falta otro token.

Antes de publicar, repasa la lista: el procedimiento de recuperación dice dónde está guardada la clave del respaldo. ¿Quieres que lo lean todos los miembros de ese proyecto?

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un repositorio con copias | Dos versiones, y ninguna manda | Construir desde el original |
| Capturas de pantalla de la interfaz | Caducan con cada versión de GitLab | El comando o la llamada a la API |
| Documentar qué hace cada línea | El código ya lo dice | Documentar por qué |

---

## 📚 Para seguir

- [Diátaxis](https://diataxis.fr/): tutorial, guía, referencia y explicación no son lo mismo
- [Control de acceso en Pages](https://docs.gitlab.com/user/project/pages/pages_access_control/)

[← Volver a la Semana 26](../README.md)
