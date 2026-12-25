#!/usr/bin/env bash
# Corre una sola vez, al nacer el primario. La réplica lo recibe todo copiado.
set -euo pipefail

psql -v ON_ERROR_STOP=1 -U postgres \
  -v praefect="$PRAEFECT_SQL_PASSWORD" -v replica="$REPLICA_PASSWORD" <<'SQL'
CREATE ROLE praefect LOGIN PASSWORD :'praefect';
CREATE ROLE replicador LOGIN REPLICATION PASSWORD :'replica';
CREATE DATABASE praefect_production OWNER praefect ENCODING 'UTF8';
SQL

# La imagen solo abre conexiones normales; la replicación se autoriza aparte.
echo "host replication replicador all scram-sha-256" >> "$PGDATA/pg_hba.conf"
