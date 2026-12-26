# Rúbrica de Evaluación — Semana 23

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
| 💪 Desempeño | 40% | Las 4 prácticas, 10 pts cada una | La API de tu instancia y tus notas |
| 📦 Producto | 30% | La capa 23 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Con tres copias de cada repositorio, alguien borra un proyecto por error. ¿De qué te sirven, y qué te devuelve el proyecto? |
| 2 | Un `push` falla durante la conmutación y otro termina bien un segundo antes de que muera el nodo. ¿Dónde está cada commit? |
| 3 | Con dos Gitaly caídos de tres, el cluster acepta escrituras. ¿Por qué es cómodo y por qué es peligroso? |
| 4 | Dos nodos sanos tienen el repositorio y Praefect contesta `404`. ¿Por qué se niega, y qué haces antes de pensar en `accept-dataloss`? |
| 5 | ¿Por qué Praefect espera diez comprobaciones fallidas en lugar de una? |
| 6 | Pones la réplica de PostgreSQL en modo síncrono para tener "más disponibilidad". ¿Qué has conseguido en realidad con dos nodos? |
| 7 | Promueves `pg-2` y, una hora después, alguien arranca `pg-1`. ¿Qué puede pasar y qué paso faltó? |
| 8 | ¿Por qué hay dos entradas en PgBouncer hacia la misma base, y qué deja de funcionar con una sola en modo `transaction`? |
| 9 | Restauras en una copia, la salida es `0` y todos los proyectos dan `500`. ¿Qué falta en la copia? |
| 10 | Una empresa de 200 personas, con un respaldo ensayado que vuelve en 12 minutos, quiere montar alta disponibilidad completa. ¿Qué le preguntas? |

<details>
<summary><strong>Respuestas</strong></summary>

**1.** De nada: el borrado es una operación más y se aplica a las tres. La réplica protege de que se rompa una máquina, no de una orden equivocada. El proyecto vuelve con el respaldo, o con el periodo de borrado aplazado si aún está dentro de él.

**2.** El del `push` fallido está en el clon de quien empujaba, y el siguiente `push` se lo lleva. El confirmado está en las copias que votaron: Praefect no contesta hasta que confirman, así que otro nodo lo tiene.

**3.** Es cómodo porque nadie nota nada. Es peligroso por lo mismo: lo que se escribe está en un solo disco y no hay ningún síntoma. Solo se ve preguntando, con `dataloss -partially-unavailable` o `ha/estado.sh`.

**4.** Porque a esas dos copias les faltan cambios que se confirmaron a un usuario, y servirlas sería dar por bueno un estado viejo sin avisar. Primero se intenta recuperar el nodo que tiene la copia al día. `accept-dataloss` sobrescribe esa copia: solo se usa cuando el disco está perdido y comprobado.

**5.** Porque lento no es muerto. Una pausa de un segundo provocaría una conmutación innecesaria, con su propio corte. Diez segundos es el equilibrio entre reaccionar tarde y reaccionar de más.

**6.** Más seguridad en los datos y **menos** disponibilidad para escribir: ahora dependes de los dos nodos, y si muere la réplica el primario no confirma. Para tener las dos cosas hacen falta dos réplicas y que baste la confirmación de una.

**7.** Que haya dos primarios. Quien siga apuntando a `pg-1` escribirá en una historia que no se puede unir con la otra. Faltó aislar el nodo antes de promover, y rehacerlo como réplica en vez de arrancarlo.

**8.** Porque Praefect usa `LISTEN`/`NOTIFY` para invalidar su caché de lecturas, y eso necesita conservar la misma conexión. En modo `transaction`, PgBouncer la entrega a otro cliente al terminar cada transacción y los avisos se pierden.

**9.** Un almacenamiento con el mismo nombre que en el origen, `cluster`. La base restaurada dice que los proyectos viven ahí. No hacen falta tres nodos: basta con que el nombre exista antes de restaurar.

**10.** Cuántas veces al año caen, cuánto cuesta cada minuto, qué objetivo tienen escrito, y quién va a mantener y arreglar el cluster. Con 12 minutos y pocas caídas, un 99,9 % cabe sin nada más. GitLab recomienda empezar a plantearlo hacia los 3.000 usuarios.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — Levantar el cluster](2-practicas/01-levantar-el-cluster.md) | El respaldo previo comprobado; las siete claves fuera de Git; la réplica en `streaming`; los tres caminos en `OK` | 10 |
| [02 — Mover los repositorios](2-practicas/02-mover-los-repositorios.md) | `app` movida y comprobada antes que el resto; las sumas iguales en los tres nodos; el inventario sin diferencias; el hook en los tres nodos | 10 |
| [03 — Matar un nodo](2-practicas/03-matar-un-nodo.md) | El primario correcto; el corte medido; ningún hueco en la rama; el `(unavailable)` resuelto sin `accept-dataloss`; la incidencia con cifras | 10 |
| [04 — La base que decide](2-practicas/04-la-base-que-decide.md) | El bloqueo de la réplica síncrona visto; la promoción en orden; `pg-1` rehecho; `ha/estado.sh` probado con algo roto | 10 |

---

## 📦 Producto (30%)

### Verificable por API — 60 puntos

| Requisito | Comprobación | Puntos |
|---|---|:--:|
| La instancia crea los repositorios nuevos en el almacenamiento cluster | `cluster-registrado` | 4 |
| El repositorio de app vive en el cluster | `app-en-el-cluster` | 5 |
| El repositorio de infra/plataforma vive en el cluster | `plataforma-en-el-cluster` | 4 |
| No queda ningun proyecto en el almacenamiento default | `nada-en-default` | 4 |
| El movimiento de app al cluster termino bien | `movimiento-terminado` | 4 |
| La rama ensayo-ha conserva todos los commits escritos durante la caida | `sin-commits-perdidos` | 6 |
| La incidencia de la caida del nodo esta cerrada | `incidencia-del-nodo` | 4 |
| docs/alta-disponibilidad.md describe la arquitectura y los puntos unicos de fallo | `arquitectura-escrita` | 4 |
| docs/alta-disponibilidad.md tiene los procedimientos de los dos fallos | `procedimientos-escritos` | 4 |
| docs/alta-disponibilidad.md registra dos ensayos con sus segundos | `ensayos-con-tiempos` | 5 |
| docs/alta-disponibilidad.md decide si la plataforma necesita alta disponibilidad | `decision-escrita` | 4 |
| docs/recuperacion.md explica como restaurar con el cluster | `recuperacion-al-dia` | 4 |
| infra/plataforma versiona el script que comprueba el cluster | `estado-versionado` | 4 |
| El ultimo pipeline de main en infra/plataforma esta en verde | `main-de-plataforma-verde` | 4 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| Los puntos únicos de fallo | La lista completa, con lo añadido esta semana y con quién cubre cada uno | 8 |
| Los procedimientos | Cómo se reconoce, comandos en orden, cómo se sabe que ha terminado; `accept-dataloss` con sus condiciones | 14 |
| La decisión | Usa los tiempos medidos, el presupuesto y el coste; dice qué la cambiaría | 12 |
| La recuperación | `docs/recuperacion.md` serviría hoy para volver, con el cluster y sin él | 6 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| Una clave `HA_*` en un repositorio, issue o log | −30 |
| `accept-dataloss` ejecutado con el nodo recuperable | −15 |
| Los puertos de Gitaly, Praefect o PostgreSQL publicados en el host | −10 |
| Cifras copiadas del material como si fueran propias | −10 |
| Dar la semana por cerrada con `ha/estado.sh` en rojo | −5 |

---

[← Volver a la Semana 23](README.md)
