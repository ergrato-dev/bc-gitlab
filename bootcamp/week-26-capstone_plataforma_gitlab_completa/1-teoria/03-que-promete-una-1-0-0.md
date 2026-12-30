# Qué promete una 1.0.0

> Mientras la primera cifra es un cero, puedes romperlo todo sin avisar. Hoy renuncias a ese derecho.

## 🎯 Objetivos

- Decir qué cambia al pasar de `0.x` a `1.0.0`
- Delimitar qué cubre la promesa y qué no
- Cambiar las reglas de numeración del ADR-006

---

## 1. Qué problema resuelve

`1.0.0` suele leerse como «está terminado» o «ya no tiene errores». No significa ninguna de las dos cosas. En SemVer, la serie `0.y.z` es desarrollo inicial: cualquier cosa puede cambiar en cualquier momento. `1.0.0` **define la interfaz pública**, y desde ahí romperla obliga a subir MAYOR.

Es un compromiso con quien usa tu software, no una medalla.

---

## 2. Cómo cambia la numeración

Tu ADR-006 (Semana 08) decía qué sube mientras MAYOR es cero. Desde hoy:

| Cambio | Con `0.x` | Desde `1.0.0` |
|---|---|---|
| Rompe a quien lo usa (`!`, `BREAKING CHANGE:`) | MENOR | **MAYOR** |
| Función nueva compatible (`feat`) | MENOR | MENOR |
| Arreglo (`fix`, `perf`) | PARCHE | PARCHE |

Solo cambia una fila, y es la que cuesta dinero.

---

## 3. Qué entra en la promesa

Una promesa sin límites no se puede cumplir. En `app`, quien la usa ve tres superficies:

| Superficie | ¿Cubierta? | Romperla es… |
|---|:--:|---|
| Las funciones que exporta el paquete | Sí | Cambiar un parámetro o la unidad del resultado |
| Las rutas HTTP y su JSON | Sí | Quitar un campo de `/multa` |
| Las variables de entorno | Sí | Cambiar el nombre de `TARIFA_DIARIA`, o volverla obligatoria |
| El texto de los logs | No | — |
| Los archivos internos de `src/` | No | — |

Mira la tercera. El error de la Semana 25 fue justo ese: una variable nueva sin valor por defecto. Con la `1.0.0` publicada, además de un fallo habría sido una ruptura de contrato.

---

## 4. ¿Y la versión de la plataforma?

La plataforma son varios repositorios, y cada uno tiene su ritmo: `ci/componentes` publica sus versiones desde la Semana 12, y `infra/gitops` no tiene ninguna, porque su versión es el commit que corre.

Podrías poner un `v1.0.0` a todos el mismo día. No serviría: el siguiente cambio en uno los dejaría distintos otra vez. Lo que se versiona es lo que otro consume fijando una versión. Lo demás se describe con su commit.

---

## 5. Cuándo **no** publicarla

- Hay un cambio que rompe y ya sabes que lo quieres hacer. Hazlo antes: ahora es gratis.
- Nadie la usa y no sabes qué interfaz quieres. `0.x` es un sitio honrado.
- La auditoría ha encontrado algo crítico sin corregir en `app`.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Quedarse en `0.x` para siempre | Lo usan en producción y nadie sabe qué puede romperse | Prometer poco, pero prometer |
| Una `2.0.0` cada mes | La promesa no vale nada | Agrupar rupturas y avisar con `deprecated` |
| Llamar «interno» a lo que otros ya usan | Rompes a gente que no sabía que no debía | Decir qué cubre, antes |

---

## 📚 Para seguir

- [Semantic Versioning 2.0.0, puntos 4 y 5](https://semver.org/lang/es/)
- [Changelogs en GitLab](https://docs.gitlab.com/user/project/changelogs/)

[← Volver a la Semana 26](../README.md)
