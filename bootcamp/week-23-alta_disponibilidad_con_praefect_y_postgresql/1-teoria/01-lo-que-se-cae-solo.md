# Lo que se cae solo

> Alta disponibilidad es que un fallo no lo note nadie. Se consigue pieza a pieza, y cada pieza tiene un precio.

## 🎯 Objetivos

- Hacer la lista de puntos únicos de fallo de tu plataforma
- Traducir un porcentaje de disponibilidad a minutos
- Distinguir qué fallos cubre una réplica y cuáles solo cubre un respaldo

---

## 1. Qué problema resuelve

En la Semana 22 perdiste la instancia y volviste en unos minutos, con los datos del último respaldo. Dos cosas quedaron sin resolver: durante esos minutos nadie trabajó, y lo posterior al respaldo desapareció.

Un respaldo responde a "¿cómo vuelvo?". La alta disponibilidad responde a "¿cómo hago para no irme?".

---

## 2. El punto único de fallo

Un componente es un **punto único de fallo** (*single point of failure*, SPOF) si su caída para el servicio y no hay otro que ocupe su sitio. En tu instalación, hoy:

| Componente | Qué se para si muere | Dónde está el dato |
|---|---|---|
| Puma y Workhorse | La web, la API y el Git por HTTP | No guardan nada |
| Sidekiq | Pipelines, correos, webhooks | En Redis: la cola |
| Redis | Sesiones, colas y caché | En memoria, con copia en disco |
| PostgreSQL | Todo | En disco |
| Gitaly | Clonar, empujar, ver código, lanzar pipelines | En disco |
| La máquina | Todo lo anterior a la vez | — |

Los componentes **sin estado** (Puma, Workhorse) se duplican con facilidad: dos iguales y un balanceador delante. Los que tienen **estado** cuestan más, porque duplicarlos obliga a mantener dos copias iguales mientras cambian. Esta semana trata de los dos con más estado: los repositorios y una base de datos.

---

## 3. Los nueves

La disponibilidad se expresa en porcentaje, y cada nueve cuesta mucho más que el anterior:

| Objetivo | Parada permitida al mes (30 días) |
|---|---|
| 99 % | 7 h 12 min |
| 99,9 % | 43 min 12 s |
| 99,99 % | 4 min 19 s |

Una persona que recibe un aviso, se conecta y entiende el problema necesita más de cuatro minutos. Con 99,99 % no hay margen para que intervenga nadie: la conmutación tiene que ser automática. Con 99,9 % cabe un procedimiento manual ensayado, si no ocurre todos los meses.

Compara esa tabla con el presupuesto de `docs/slo.md` antes de decidir cuánta redundancia quieres.

### 3.1 Los componentes en serie se multiplican

Si una petición necesita cuatro piezas y cada una está disponible el 99,9 % del tiempo, el conjunto lo está el 99,9 % elevado a 4: un 99,6 %. Añadir piezas a un camino lo empeora, salvo que cada una esté duplicada. Praefect es una pieza más en el camino: si pones tres Gitaly detrás de **un** Praefect, has cambiado un punto único por otro. La teoría 08 vuelve sobre esto.

---

## 4. Réplica y respaldo

| Fallo | ¿Lo cubre la réplica? | ¿Lo cubre el respaldo? |
|---|:--:|:--:|
| Muere un disco | Sí, en segundos | Sí, en minutos y con pérdida |
| Muere la máquina que lo aloja todo | No, si las réplicas están en ella | Sí, si la copia está fuera |
| Alguien borra un proyecto | No: el borrado se replica | Sí |
| Una migración corrompe la base | No: se replica | Sí |
| Un `git push --force` equivocado | No: se replica | Sí |

La réplica copia **todo lo que ocurre**, también los errores, y lo hace al momento. El respaldo guarda un instante anterior. Por eso ninguno sustituye al otro.

La segunda fila describe tu laboratorio: los tres Gitaly son contenedores de la misma máquina. Aquí ensayas el mecanismo. En producción, cada nodo va en una máquina distinta, y mejor en zonas distintas de un mismo centro de datos.

---

## 5. El precio

- **Memoria y disco.** Tres copias de cada repositorio ocupan el triple.
- **Latencia.** Cada escritura espera a varios nodos.
- **Complejidad.** Más piezas, más configuración, más formas nuevas de fallar. Un cluster mal entendido cae más que un servidor solo.

La última fila es la que se olvida. GitLab recomienda a las instalaciones de menos de 3.000 usuarios quedarse con un buen respaldo antes que montar alta disponibilidad. Lo decidirás tú en el proyecto, con tus números.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| "Tenemos réplica, quitamos el respaldo" | El primer borrado accidental no tiene vuelta | Los dos |
| Duplicar lo fácil y no lo que tiene estado | Dos Puma sobre un único PostgreSQL caen a la vez | Empezar por la lista de SPOF |
| Prometer 99,99 % con conmutación manual | Una sola noche agota el año | Objetivo acorde con quién responde |
| No probar nunca la conmutación | El día que hace falta, falla | Ensayos con fecha, como en la S22 |

---

## 📚 Para seguir

- [Reference architectures — High Availability](https://docs.gitlab.com/administration/reference_architectures/#high-availability-ha)
- [SRE Book — Embracing Risk](https://sre.google/sre-book/embracing-risk/)

[← Volver a la Semana 23](../README.md)
