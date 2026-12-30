# Defender una decisión

> Enseñar que funciona es la mitad. La otra mitad es decir cuánto cuesta y cuándo no lo harías.

## 🎯 Objetivos

- Construir una afirmación con prueba y límite
- Preparar una demostración que pueda fallar
- Contestar «no lo sé» sin perder la defensa

---

## 1. Qué problema resuelve

Tienes quince minutos y veinticinco semanas que contar. Si las recorres en orden, llegas a la nueve cuando se acaba el tiempo y has enseñado menús.

A quien te escucha no le interesa la lista de herramientas. Quiere saber si, cuando algo falle, tú sabrás qué hacer. Eso se demuestra con decisiones.

---

## 2. Afirmación, prueba, límite

![Una afirmación que se sostiene](../0-assets/02-afirmacion-prueba-limite.svg)

| Parte | Pregunta | Ejemplo |
|---|---|---|
| **Afirmación** | ¿Qué sostienes? | «Una versión mala no llega a todos los usuarios» |
| **Prueba** | ¿Dónde se ve? | El despliegue fallido de `k3d` y la MR `revert:` |
| **Límite** | ¿Cuándo deja de ser cierto? | «Solo si el análisis pregunta por lo que se ha roto. Este mira la multa» |

Sin prueba es una opinión. Sin límite suena a folleto, y la primera pregunta irá justo ahí. Es mejor que lo digas tú.

---

## 3. Los números, tuyos

Los has ido midiendo desde la Semana 08. No los redondees a favor:

| Tema | De dónde sale |
|---|---|
| Entrega: frecuencia, tiempo, fallos | `docs/metricas.md` |
| Cuánto cuesta un pipeline | `docs/finops.md` |
| Cuánto tarda en volver tras perderlo todo | `docs/recuperacion.md` |
| Cuánto dura el corte si muere un nodo | `docs/alta-disponibilidad.md` |
| Qué has prometido y si lo cumples | `docs/slo.md` |

Di siempre en qué condiciones se midió: una máquina, un usuario, una instancia casi vacía. Un RTO de laboratorio no es un RTO de producción, y decirlo te da más crédito que callarlo.

---

## 4. La demostración

Una demo en directo prueba más que diez capturas, y puede salir mal. Tres reglas:

1. **Una acción, un resultado visible.** Matar un nodo de Gitaly y empujar un commit cabe en un minuto. Un pipeline entero, no.
2. **Plan B a mano.** La salida del ensayo, guardada con su fecha.
3. **Deja la plataforma como estaba.** Ensaya también la vuelta.

Si falla en directo, no la escondas. Diagnosticar delante de alguien es la mejor prueba de que sabes operar esto.

---

## 5. Las preguntas

Las difíciles se parecen entre sí:

| Pregunta | Qué quieren saber |
|---|---|
| ¿Por qué no usas GitLab.com? | Si sabes lo que cuesta operar |
| ¿Qué quitarías? | Si distingues lo necesario de lo aprendido |
| ¿Qué pasa si se quema esta máquina? | Si conoces tus puntos únicos de fallo |
| ¿Esto lo has hecho tú o una IA? | Si puedes explicarlo sin leerlo |

La última tiene respuesta escrita: tu `USO-IA.md`. Lo que no sepas explicar, no lo pongas en la defensa.

«No lo sé, y lo miraría aquí» es una respuesta válida. Inventar no lo es, y se nota.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Contar las semanas en orden | Se acaba el tiempo antes de lo interesante | Cinco afirmaciones |
| «Alta disponibilidad» en una sola máquina | La primera pregunta lo tumba | Decir qué fallo cubre y cuál no |
| Improvisar la demo | Falla lo que nunca probaste | Ensayar con cronómetro |

---

## 📚 Para seguir

- [Documenting Architecture Decisions](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions)
- [DORA — las métricas de entrega](https://dora.dev/guides/dora-metrics/)

[← Volver a la Semana 26](../README.md)
