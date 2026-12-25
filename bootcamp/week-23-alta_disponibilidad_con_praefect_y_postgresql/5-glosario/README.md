# 📖 Glosario — Semana 23

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## A

**`accept-dataloss`** (**Free**) — Orden de Praefect que declara buena una copia atrasada y la replica encima de las demás. Es firmar una pérdida, no recuperarse de ella.

**Almacenamiento** (*repository storage*, **Free**) — Nombre con el que GitLab conoce un sitio donde guardar repositorios.

**Almacenamiento virtual** (*virtual storage*, **Free**) — El que ofrece Praefect. Para GitLab es uno; por debajo son varios discos.

**Alta disponibilidad** (*high availability*, HA) — Que el fallo de un componente no pare el servicio.

## C

**Conmutación** (*failover*) — El paso del trabajo de un nodo caído a otro. Automática en Gitaly, manual en el PostgreSQL de esta semana.

**Consistencia fuerte** (*strong consistency*, **Free**) — La escritura no se confirma hasta que las copias sanas y al día la han aceptado.

## D

**`dataloss`** (**Free**, beta) — Orden de Praefect que lista los repositorios sin una copia válida disponible. Con `-partially-unavailable`, también los que tienen menos copias de las debidas.

## F

**Factor de replicación** (*replication factor*, **Free**) — Cuántas copias se guardan de cada repositorio. Aquí, tres.

**Fencing** — Asegurar que un nodo dado por muerto no puede volver a escribir.

## G

**Generación** (*generation*) — Contador que sube con cada escritura de un repositorio. La copia con el número más alto es la buena.

**Geo** (**Premium**) — Réplica de una instancia entera en otro sitio.

**Gitaly Cluster** (**Free**) — Varios Gitaly coordinados por Praefect.

## L

**Línea temporal** (*timeline*) — Número que PostgreSQL aumenta en cada promoción, para distinguir historias que se separaron.

## P

**Patroni** — Herramienta libre que automatiza la conmutación de PostgreSQL con un consenso externo. La configuración que documenta GitLab para su base es **Premium**.

**PgBouncer** — Intermediario de conexiones para PostgreSQL. Comparte conexiones y da una dirección fija.

**Praefect** (**Free**) — Coordinador de Gitaly Cluster: reparte, cuenta votos y elige primario.

**Primario** — En Gitaly, el nodo que dirige las escrituras de un repositorio. En PostgreSQL, el único que las acepta.

**Promoción** — Convertir una réplica en primario: `pg_promote()`.

**Punto único de fallo** (*single point of failure*, SPOF) — Componente cuya caída para el servicio sin que otro lo sustituya.

## R

**Reconciliación** (*reconciliation*, **Free**) — Proceso de Praefect que pone al día las copias atrasadas.

**Replica path** — Directorio real de un repositorio en los discos del cluster, `@cluster/…`. Distinto de la ruta `@hashed/…` que usa GitLab.

**Réplica síncrona** — La que el primario espera antes de confirmar. No pierde datos, y bloquea las escrituras si desaparece.

## S

**Slot de replicación** (*replication slot*) — Marca que impide al primario borrar el WAL que una réplica no ha leído.

**Split-brain** — Dos nodos que se creen primarios a la vez.

## W

**WAL** (*write-ahead log*) — Diario de cambios de PostgreSQL. La réplica lo recibe y lo aplica.

---

[← Volver a la Semana 23](../README.md)
