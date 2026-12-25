# Hasta dónde llega

> Has quitado dos puntos únicos de fallo. Quedan otros, y el siguiente paso no siempre es quitarlos.

## 🎯 Objetivos

- Nombrar lo que sigue siendo único en tu instalación
- Decidir con números si la alta disponibilidad compensa
- Saber qué parte de esta historia es de pago y con qué se sustituye

---

## 1. La lista, otra vez

| Componente | Antes | Ahora | Qué haría falta |
|---|---|---|---|
| Repositorios | Un disco | Tres copias, conmutación automática | — |
| Base de Praefect | No existía | Dos copias, conmutación manual | Patroni con tres nodos |
| **Praefect** | No existía | **Uno** | Tres Praefect y un balanceador TCP |
| **PgBouncer** | No existía | **Uno** | Dos con dirección compartida |
| Base de GitLab | Una | Una | Patroni y Consul |
| Redis | Uno | Uno | Sentinel, con tres nodos |
| Puma, Sidekiq | Uno | Uno | Dos nodos y un balanceador |
| Archivos (artefactos, LFS, paquetes) | Un disco | Un disco | Almacenamiento de objetos |
| La máquina | Una | Una | Varias |

Tres de las filas no existían antes de esta semana: has añadido piezas que pueden caer. Es el efecto de los componentes en serie (teoría 01).

---

## 2. ¿Compensa?

GitLab publica **arquitecturas de referencia** por tamaño. Su recomendación es clara: por debajo de unos **3.000 usuarios o 60 peticiones por segundo**, una instalación sencilla con buenos respaldos suele ser preferible. La primera arquitectura con alta disponibilidad completa reparte los servicios en más de una docena de máquinas.

Haz la cuenta con lo tuyo:

| Pregunta | De dónde sale el dato |
|---|---|
| ¿Cuánto tardas en recuperarte sin HA? | `docs/recuperacion.md`, tabla de ensayos |
| ¿Cuántas veces al año esperas necesitarlo? | Tu historial de incidencias |
| ¿Cuánto margen queda en el presupuesto? | `docs/slo.md` |
| ¿Cuántas personas saben arreglar un cluster a las tres de la mañana? | Pregunta en voz alta |

Si la recuperación tarda 10 minutos, ocurre dos veces al año y el objetivo es 99,9 %, caben. La respuesta honrada es "no lo necesitamos", y es una buena respuesta para el proyecto.

---

## 3. Lo que sí se gana aunque no haga falta

**Mantenimiento sin corte.** Con tres Gitaly se puede parar uno, actualizarlo y devolverlo, sin que los usuarios lo noten. La actualización sin parada (*zero-downtime upgrade*, **Free**) es la versión completa, con condiciones: varios nodos de cada componente, y subir **una versión menor cada vez**. En tu laboratorio no se cumple, porque hay un solo nodo de Rails: sigues con el procedimiento de la Semana 18.

El orden al actualizar un cluster importa. Los nodos de Gitaly y Praefect van **antes** que GitLab, y se espera a `fully available` entre uno y otro. En el compose todos leen `GITLAB_VERSION`: se levantan por nombre y en ese orden, no con un `up` general.

---

## 4. Lo que es de pago

| Función | Tier | Qué resuelve | Sustituto en CE |
|---|---|---|---|
| Gitaly Cluster | **Free** | Repositorios replicados | — |
| Reparto de lecturas de la base entre réplicas | **Free** | Carga de lectura | — |
| Replicación y conmutación de la base de GitLab con el Patroni del paquete Linux | **Premium** | El primario de `gitlabhq_production` | PostgreSQL externo con tu propio Patroni, o un buen respaldo |
| Geo | **Premium** | Otra región, con lectura local | Respaldo fuera de la máquina (Semana 22) |
| *Maintenance mode* | **Premium** | Dejar la instancia en solo lectura | Avisar y parar Puma y Sidekiq |
| *Pull mirroring* | **Premium** | Traer repositorios de otra instancia | *Push mirroring* desde el origen |

Comprobado en diciembre de 2026 contra la documentación de GitLab 19.5.

---

## 5. Vigilarlo

La redundancia se pierde en silencio: con un nodo menos, nadie se queja. Tres cosas que mirar:

- `praefect dataloss -partially-unavailable`, que es lo que hace `ha/estado.sh`
- `gitaly_praefect_replication_jobs` y `gitaly_praefect_transactions_total`, en el puerto 9652 de Praefect
- `pg_stat_replication`: que exista la fila

Si levantas el perfil de observabilidad, el Prometheus de la Semana 21 puede raspar `praefect:9652` y `gitaly-N:9236`. Los dos perfiles caben juntos en 16 GB si no está el clúster k3d.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| "Tenemos HA" porque un componente está replicado | El primer Redis caído lo desmiente | Decir qué fallo concreto se cubre |
| Los tres nodos en el mismo host físico | Un fallo los tira a los tres | Reglas de antiafinidad |
| Montarla sin que nadie sepa operarla | Más incidentes, y más largos | Primero respaldo y ensayos |
| Actualizar los tres nodos a la vez | Corte asegurado | De uno en uno |

---

## 📚 Para seguir

- [Reference architectures](https://docs.gitlab.com/administration/reference_architectures/)
- [Zero-downtime upgrades](https://docs.gitlab.com/update/zero_downtime/)
- [Geo](https://docs.gitlab.com/administration/geo/)

[← Volver a la Semana 23](../README.md)
