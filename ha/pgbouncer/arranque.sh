#!/bin/sh
# Genera la configuración de PgBouncer a partir del entorno (S23).
# PRIMARIO es el nodo de PostgreSQL que acepta escrituras: cambiarlo y recrear el
# contenedor es la segunda mitad de una conmutación.
set -eu
umask 077

cat > /tmp/userlist.txt <<EOF
"praefect" "$PRAEFECT_SQL_PASSWORD"
EOF

cat > /tmp/pgbouncer.ini <<EOF
[databases]
; Consultas normales: una conexión del servidor se comparte entre transacciones.
praefect_production = host=$PRIMARIO port=5432 pool_mode=transaction
; LISTEN/NOTIFY necesita conservar su conexión: modo session.
praefect_production_direct = host=$PRIMARIO port=5432 dbname=praefect_production pool_mode=session

[pgbouncer]
listen_addr = 0.0.0.0
listen_port = 6432
auth_type = scram-sha-256
auth_file = /tmp/userlist.txt
admin_users = praefect
default_pool_size = 10
max_client_conn = 100
max_prepared_statements = 200
server_connect_timeout = 5
server_login_retry = 2
ignore_startup_parameters = extra_float_digits
EOF

exec pgbouncer /tmp/pgbouncer.ini
