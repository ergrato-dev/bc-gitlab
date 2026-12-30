# Auditar lo construido

> Cada semana comprobaste que algo funcionaba ese día. Hoy preguntas si sigue funcionando.

## 🎯 Objetivos

- Distinguir una comprobación que ha caído de una que ha quedado superada
- Decidir qué hacer con cada hallazgo, y dejarlo escrito
- Reconocer lo que una auditoría no ve

---

## 1. Qué problema resuelve

En la Semana 22 el respaldo corría cada noche. Hace cinco días que apagas el portátil antes de la hora, y nadie te lo ha dicho. Todo lo demás parece normal: la instancia responde, los pipelines pasan.

Una plataforma no se rompe de golpe. Se aleja poco a poco de lo que dijiste que era. A esa distancia se le llama **deriva**, y ya la mediste en dos sitios: Terraform compara lo declarado con lo real (Semana 24) y Flux corrige el clúster (Semana 25). El resto de la plataforma no tenía a nadie mirando.

---

## 2. Cuatro explicaciones para un ❌

Las comprobaciones de las 25 semanas siguen en el repositorio del bootcamp. Ejecutarlas todas lleva un par de minutos. Lo que cuesta es leer el resultado, porque un ❌ no siempre es un fallo:

| Tipo | Qué ha pasado | Ejemplo | Qué haces |
|---|---|---|---|
| **Caída** | Se cumplía y ya no | El último respaldo tiene cinco días | Arreglarlo |
| **Superada** | Una semana posterior lo cambió a propósito | «app tiene una sola rama»: desde la Semana 08 existe `release/0.1` | Anotar qué semana la sustituye |
| **Sin entorno** | El servicio que la sostiene está parado | El runner de Kubernetes, con el clúster apagado | Levantarlo y repetir |
| **Nunca** | Te la saltaste | No hay hito con fecha | Hacerla, o aceptar que falta |

El error habitual es tratar las cuatro igual. Si «arreglas» una comprobación superada, deshaces una decisión buena.

---

## 3. Tres salidas para un hallazgo

Una lista de problemas sin decisión es ruido. Cada hallazgo sale por una puerta, y solo una:

| Salida | Cuándo | Qué queda escrito |
|---|---|---|
| **Corregido** | Cuesta menos arreglarlo que explicarlo | Un issue cerrado, con el cambio |
| **Con plazo** | Importa, pero hoy no cabe | Un issue con dueño y fecha |
| **Aceptado** | El arreglo cuesta más que el riesgo | El motivo, quién lo acepta y cuándo se revisa |

Es el mismo trato que diste a las excepciones de Trivy en la Semana 19: con dueño y con fecha. Un riesgo aceptado sin fecha es un riesgo olvidado.

---

## 4. Lo que la auditoría no ve

Las comprobaciones leen estados. No leen intenciones:

- Ven que hay un postmortem, no si sus acciones evitarían la próxima avería.
- Ven que tres réplicas existen, no si contienen lo mismo. Para eso está `ha/estado.sh`, que pregunta a Praefect.
- Ven que un token es de solo lectura, no si alguien lo sigue necesitando.

Por eso la auditoría tiene una parte a mano: accesos, tokens y réplicas. Y por eso no basta con que todo salga verde.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Arreglar hasta que todo esté verde | Deshaces decisiones posteriores | Clasificar antes de tocar |
| Cambiar la comprobación para que pase | El problema sigue ahí, sin nadie que avise | Arreglar, o aceptar por escrito |
| Auditar solo antes de enseñarlo | Descubres en la víspera lo que llevaba meses caído | Que lo esencial se compruebe cada noche ([teoría 02](02-lo-que-se-mira-cada-noche.md)) |

---

## 📚 Para seguir

- [SRE Book — Production Readiness Review](https://sre.google/sre-book/evolving-sre-engagement-model/)
- [Autograding del bootcamp](../../../docs/autograding.md)

[← Volver a la Semana 26](../README.md)
