# Conmutar la base

> Promover una réplica es una función de SQL. Lo difícil es asegurarse de que el primario anterior no vuelva a aceptar escrituras.

## 🎯 Objetivos

- Ordenar los pasos de una conmutación y justificar el orden
- Explicar qué es *split-brain* y cómo se evita
- Decir para qué sirve PgBouncer aquí y qué no hace

---

## 1. Qué problema resuelve

Praefect cambia de Gitaly solo. PostgreSQL no: si muere el primario, la réplica sigue siendo réplica hasta que alguien la **promueve**. En el laboratorio ese alguien eres tú, y mientras tanto el cluster entero está parado: Praefect no puede decidir nada sin su base.

---

## 2. El orden

1. **Confirmar que el primario está muerto**, y no solo aislado.
2. **Asegurar que no vuelve** (*fencing*): contenedor parado, máquina apagada o red cortada.
3. **Promover** la réplica: `SELECT pg_promote();`
4. **Dirigir a los clientes** al nuevo primario.
5. **Rehacer** el antiguo como réplica del nuevo.

### 2.1 Dos primarios

Si te saltas el paso 2 y el primario vuelve, tienes dos servidores que aceptan escrituras con historias distintas. Es el **split-brain**, y no hay comando que las una: hay que elegir una y tirar la otra.

PostgreSQL marca la separación con un número de **línea temporal** (*timeline*), que sube con cada promoción. Un nodo de la 1 no puede seguir sin más a uno de la 2. Por eso el paso 5 es rehacerlo.

Rehacer es volver a copiar con `pg_basebackup`. Con bases grandes existe `pg_rewind`, que solo copia lo que cambió desde la separación, y exige `wal_log_hints` o sumas de verificación activadas antes del fallo. El laboratorio lo deja activado. Con esta base, de unos megabytes, copiarla entera tarda segundos.

---

## 3. PgBouncer

**PgBouncer** es un intermediario ligero entre las aplicaciones y PostgreSQL. Se usa para dos cosas:

- **Compartir conexiones.** Cada conexión de PostgreSQL es un proceso con su memoria. PgBouncer acepta cientos de clientes y los reparte entre unas pocas.
- **Un punto fijo.** Los clientes apuntan a `pgbouncer`. Para cambiar de primario se cambia PgBouncer, no cada cliente.

Aquí importa la segunda. Praefect abre muy pocas conexiones, y la documentación dice que para él PgBouncer es opcional.

### 3.1 Los modos

| Modo | La conexión se devuelve… | Qué se rompe |
|---|---|---|
| `session` | al desconectar el cliente | Nada, y casi no ahorra |
| `transaction` | al terminar cada transacción | Lo que dura más que ella: `LISTEN`, `SET`, bloqueos de sesión |

Praefect usa `LISTEN` para invalidar su caché de lecturas (teoría 03), que no funciona en `transaction`. Por eso hay **dos entradas** hacia la misma base:

```ini
praefect_production        = host=pg-1 pool_mode=transaction
praefect_production_direct = host=pg-1 dbname=praefect_production pool_mode=session
```

El registro de Praefect confirma que la segunda funciona: `reads distribution caching is enabled by configuration`.

### 3.2 Lo que no hace

PgBouncer **no detecta** que el primario ha muerto ni promueve nada. Es un cartel que alguien tiene que girar. Y es, él mismo, un punto único de fallo: en producción se ponen dos detrás de una dirección compartida.

---

## 4. Automático o manual

| | Manual, como aquí | Patroni |
|---|---|---|
| Detecta y promueve | Una persona | Él, en segundos |
| Evita dos primarios | Tu disciplina | Un registro con consenso (etcd, Consul) |
| Piezas de más | Ninguna | Un consenso de tres nodos |
| Riesgo propio | Tardar | Conmutar cuando no tocaba |

**Patroni** es libre. Lo que cambia con la licencia es la receta de GitLab: la configuración de replicación y conmutación de su base con Patroni y Consul que trae el paquete Linux está documentada para **Premium**. Para la base de Praefect, GitLab 19 describe cómo apuntarlo a un cluster de Patroni montado por ti, y advierte que no lo ha probado en sus propios entornos. En ese caso Praefect se conecta directamente a todos los nodos y busca el que acepta escrituras: **sin PgBouncer en medio**, que le escondería los nodos.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Promover por un corte de red de segundos | El primario seguía vivo: dos primarios | Confirmar y aislar antes |
| Arrancar el primario viejo "a ver qué tiene" | Acepta escrituras de quien siga apuntando a él | Rehacerlo desde cero, o arrancarlo aislado |
| Un único modo `transaction` para todo | Fallos raros en lo que usa la sesión | Dos entradas |
| Promoción automática con dos nodos | Sin tercero, ninguno sabe quién está aislado | Tres votos, o que decida una persona |

---

## 📚 Para seguir

- [PgBouncer — Features](https://www.pgbouncer.org/features.html): qué rompe cada modo
- [Praefect — Use PgBouncer](https://docs.gitlab.com/administration/gitaly/praefect/configure/#use-pgbouncer)
- [Patroni](https://patroni.readthedocs.io/en/latest/)

[← Volver a la Semana 23](../README.md)
