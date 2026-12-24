# El postmortem

> El incidente ya lo has pagado. El postmortem es lo que te llevas a cambio.

## 🎯 Objetivos

- Escribir un postmortem sin culpables y sin vaguedades
- Pasar de la causa inmediata a las condiciones que la permitieron
- Redactar acciones que se puedan cerrar

---

## 1. Qué problema resuelve

Sin postmortem, un incidente deja una anécdota y a menudo un culpable. A los seis meses se repite con otra persona delante del teclado. El documento guarda qué pasó, por qué era posible y qué ha cambiado para que ya no lo sea.

---

## 2. Sin culpables no significa sin causas

La persona que ejecutó `docker compose down -v` actuó con la información que tenía. "Fue un error humano" cierra la investigación justo donde empieza a ser útil. Las preguntas que siguen son sobre el sistema:

- ¿Por qué un solo comando podía borrarlo todo?
- ¿Por qué se parecía tanto al que sí quería ejecutar?
- ¿Qué habría avisado antes?

| En vez de | Escribe |
|---|---|
| "Alguien borró los volúmenes por descuido" | "`down` y `down -v` se diferencian en dos caracteres, y ninguno pide confirmación" |
| "No se revisó el respaldo" | "Nada comprobaba que el respaldo incluyera las etiquetas del registry" |
| "Hay que tener más cuidado" | "El script falla si falta `registry_database.sql.gz`" |

La prueba es sencilla: si la frase nombra a una persona o le pide que se esfuerce más, todavía no has llegado a la causa.

---

## 3. Causa y condiciones

Los incidentes casi nunca tienen una sola causa. Conviene separar:

- **Desencadenante**: lo que ocurrió ese día
- **Condiciones**: lo que llevaba tiempo ahí y lo permitió
- **Lo que funcionó**: lo que evitó que fuera peor. También se anota, para no quitarlo por error

"¿Por qué?" repetido varias veces ayuda a pasar de lo primero a lo segundo. Detente al llegar a algo que puedas cambiar.

---

## 4. La estructura

| Sección | Qué contiene |
|---|---|
| **Resumen** | Tres frases: qué pasó, a quién afectó y cuánto duró |
| **Impacto** | En números: minutos parados, trabajo perdido, presupuesto de error gastado |
| **Línea de tiempo** | Horas y hechos, sin interpretar. Sale de la incidencia |
| **Causa** | Desencadenante y condiciones |
| **Qué funcionó y qué no** | También lo que salió bien por suerte |
| **Acciones** | Enlaces a issues con dueño y fecha |

Vive en `docs/postmortems/AAAA-MM-DD-titulo.md` de `infra/plataforma`, y llega por merge request. La revisión es parte del trabajo: quien no estuvo hace las preguntas que faltan.

### 4.1 El impacto y los SLO

La Semana 21 declaró un SLO de disponibilidad del 99,5 % en 7 días, unos 50 minutos de presupuesto. Una caída completa de 20 minutos gasta el 40 %.

Hay una trampa. Con GitLab borrado no hay peticiones, y un SLI de "errores entre peticiones" no ve una caída total: sin peticiones no hay errores. Si tu panel dice que el presupuesto sigue intacto después de esto, ya tienes otra acción.

---

## 5. Acciones que se cierran

| Mala | Por qué | Buena |
|---|---|---|
| "Mejorar los respaldos" | No se sabe cuándo termina | "`respaldar.sh` copia el sobre a un disco externo" |
| "Vigilar más" | No tiene dueño | "Aviso fuera de GitLab si `/-/readiness` falla 5 min" |
| "Formar al equipo" | No cambia el sistema | "El siguiente ensayo lo ejecuta quien no escribió el manual" |

Cada acción es un issue con la etiqueta `postmortem`, un responsable y una fecha. Tres que se hacen valen más que doce que se quedan en el documento.

Una pregunta filtra bien: **si esta acción hubiera estado hecha, ¿el incidente habría sido más corto, más leve o imposible?** Si la respuesta es no, será una buena idea, pero no es una acción de este postmortem.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Escribirlo un mes después | Ya nadie recuerda las horas |
| Un postmortem solo para los desastres | Los casi-desastres enseñan lo mismo y salen gratis |
| Acciones sin issue | Se olvidan al fusionar el documento |
| Usarlo para evaluar a personas | El siguiente estará lleno de omisiones |

---

## 📚 Para seguir

- [Google SRE — Postmortem culture](https://sre.google/sre-book/postmortem-culture/)
- [Proyecto de la semana](../3-proyecto/README.md)

[← Volver a la Semana 22](../README.md)
