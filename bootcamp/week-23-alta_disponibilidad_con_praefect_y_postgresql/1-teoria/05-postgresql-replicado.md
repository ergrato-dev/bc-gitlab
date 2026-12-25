# PostgreSQL replicado

> Los discos de Git tienen tres copias. La base que dice cuál es la buena tiene que tener, por lo menos, dos.

## 🎯 Objetivos

- Explicar cómo una réplica sigue al primario
- Leer `pg_stat_replication` y los slots
- Elegir entre réplica síncrona y asíncrona sabiendo qué pierde cada una

---

## 1. Qué problema resuelve

El Gitaly Cluster depende de su base de datos en cada operación. Si es una sola, tienes tres discos redundantes colgando de un punto único.

Hay dos bases en juego, y conviene no mezclarlas:

| Base | Qué contiene | Esta semana |
|---|---|---|
| `gitlabhq_production` | Usuarios, proyectos, issues, pipelines | Sigue dentro del contenedor `gitlab`; la cubre el respaldo |
| `praefect_production` | Qué repositorios hay y qué copias valen | Replicada: `pg-1` y `pg-2` |

GitLab pide **no** guardarlas en el mismo servidor. La técnica que aprendes con la pequeña es la misma que necesitarías para la grande.

---

## 2. Cómo se replica

PostgreSQL escribe cada cambio en un diario, el **WAL** (*write-ahead log*), antes de tocar las tablas. Si se va la luz, lo relee y se pone al día.

La **replicación en streaming** aprovecha ese diario: la réplica se conecta al primario, recibe el WAL según se escribe y lo aplica. Es una copia exacta del servidor entero, bloque a bloque.

- La réplica acepta **lecturas** (`hot_standby`). Una escritura da `cannot execute … in a read-only transaction`.
- Nace con `pg_basebackup`, que copia los datos del primario en marcha.
- Sabe que es réplica porque en su directorio hay un archivo `standby.signal`.

### 2.1 El slot

El primario borra el WAL que ya no necesita. Si la réplica estuvo parada dos horas, puede faltarle justo ese tramo, y entonces hay que rehacerla. Un **slot de replicación** le dice al primario: "no borres nada que yo no haya leído".

Tiene un reverso. Una réplica que no vuelve nunca hace que el primario acumule WAL hasta **llenar el disco**, y una réplica muerta acaba tirando el primario. Por eso el laboratorio pone un tope con `max_slot_wal_keep_size=1GB`: a partir de ahí, se sacrifica el slot.

---

## 3. Síncrona o asíncrona

| | Asíncrona | Síncrona |
|---|---|---|
| El primario confirma cuando… | lo ha escrito él | lo ha escrito él **y** la réplica |
| Si muere el primario | Puedes perder las últimas transacciones | No pierdes nada confirmado |
| Si muere la réplica | Nadie lo nota | **Las escrituras se quedan esperando** |
| Coste por escritura | Ninguno | Un viaje de red |

La penúltima fila es la trampa. Con un primario y **una** réplica síncrona, cualquiera de los dos que caiga para las escrituras. Has reducido la disponibilidad para ganar seguridad en los datos. En la práctica 04 lo ves: con `pg-2` parado, un `push` que tardaba medio segundo no termina en un minuto.

Se resuelve con dos réplicas y `ANY 1 ("pg-2", "pg-3")`: basta con que confirme una. Con dos nodos, hay que elegir.

Para la base de Praefect, GitLab recomienda **síncrona**. El motivo es el de siempre: una base que "olvida" una generación puede dar por buena una copia vieja.

---

## 4. Cómo se configura

En el primario, en caliente:

```sql
ALTER SYSTEM SET synchronous_standby_names = '*';
SELECT pg_reload_conf();
```

Y se comprueba:

```sql
SELECT application_name, state, sync_state, replay_lag FROM pg_stat_replication;
--  pg-2 | streaming | sync | 00:00:00.0008
SELECT slot_name, active, wal_status FROM pg_replication_slots;
--  pg_2 | t | reserved
```

| Columna | Qué mirar |
|---|---|
| `state` | `streaming`. Si falta la fila, la réplica no está conectada |
| `sync_state` | `sync` o `async` |
| `replay_lag` | El retraso. Con la base en reposo sale vacío: es normal |
| `wal_status` | `reserved` es bueno; `lost` significa réplica por rehacer |

`ALTER SYSTEM` escribe en `postgresql.auto.conf`, dentro de los datos **de ese nodo**. No viaja por el WAL: tras una promoción, el primario nuevo no lo tiene, y hay que volver a ponerlo.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Slots sin límite y sin vigilar | La réplica muerta llena el disco del primario | `max_slot_wal_keep_size` y mirar `wal_status` |
| Una sola réplica síncrona creyendo que suma disponibilidad | Dos piezas de las que dependes, no una | Dos réplicas con `ANY 1`, o asíncrona y asumirlo |
| Usar la réplica como respaldo | Repite cada error en milisegundos | `pg_dump` o el respaldo de GitLab |

---

## 📚 Para seguir

- [PostgreSQL 17 — High Availability, Load Balancing, and Replication](https://www.postgresql.org/docs/17/high-availability.html)
- [PostgreSQL 17 — Synchronous replication](https://www.postgresql.org/docs/17/warm-standby.html#SYNCHRONOUS-REPLICATION)

[← Volver a la Semana 23](../README.md)
