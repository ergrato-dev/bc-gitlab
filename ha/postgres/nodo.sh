#!/usr/bin/env bash
# Arranque de un nodo de PostgreSQL del perfil ha (S23).
#
#   PRIMARIO vacío    -> el nodo nace como primario y crea los usuarios y la base de Praefect
#   PRIMARIO=<nodo>   -> el nodo nace como réplica, copiando los datos de ese nodo
#
# Solo decide la primera vez, con el volumen vacío. Después manda lo que haya en el
# volumen: un nodo no cambia de papel por cambiar la variable.
set -euo pipefail

if [ ! -s "$PGDATA/PG_VERSION" ] && [ -n "${PRIMARIO:-}" ]; then
  mkdir -p "$PGDATA" && chown postgres:postgres "$PGDATA" && chmod 0700 "$PGDATA"
  export PGPASSWORD="$REPLICA_PASSWORD"
  until pg_isready -q -h "$PRIMARIO" -U replicador -d postgres; do echo "esperando a $PRIMARIO"; sleep 2; done
  # -R escribe standby.signal y primary_conninfo. -C -S crea en el primario el slot
  # que guarda el WAL que esta réplica aún no ha leído.
  gosu=$(command -v gosu || command -v su-exec)
  "$gosu" postgres pg_basebackup -D "$PGDATA" -X stream -R -C -S "${NODO//-/_}" \
    -d "host=$PRIMARIO user=replicador application_name=$NODO"
  unset PGPASSWORD
fi

exec docker-entrypoint.sh postgres \
  -c shared_buffers=64MB -c max_connections=50 \
  -c wal_level=replica -c max_wal_senders=5 -c max_replication_slots=5 \
  -c max_slot_wal_keep_size=1GB -c hot_standby=on -c wal_log_hints=on \
  -c cluster_name="$NODO"
