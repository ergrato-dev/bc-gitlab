# Semana 23 — Alta disponibilidad con Praefect y PostgreSQL

> Esta semana matas un servidor mientras alguien hace `git push`, y no se pierde un solo commit. Después matas la base de datos que lo hacía posible, y aprendes que la alta disponibilidad siempre deja algo sin cubrir.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Encontrar los puntos únicos de fallo de una instalación y decidir cuáles merece la pena quitar
- Montar un Gitaly Cluster con Praefect y tres nodos, y mover a él repositorios en uso
- Explicar por qué una escritura confirmada sobrevive a la muerte de un nodo
- Medir una conmutación en lugar de creerte la documentación
- Leer `praefect dataloss` y saber cuándo **no** ejecutar `accept-dataloss`
- Replicar PostgreSQL, elegir entre réplica síncrona y asíncrona, y promover la réplica sin acabar con dos primarios
- Mantener el respaldo de la Semana 22 útil con la arquitectura nueva

---

## 📋 Prerrequisitos

- **Semana 22 completada**: un respaldo de hoy, ensayado, y `docs/recuperacion.md`. Aquí se cambia dónde viven los repositorios
- **Semana 21 completada**: `docs/slo.md`, contra el que se mide cada corte
- **Semana 18 completada**: `infra/plataforma` con `main` protegida
- **Semana 07 completada**: el hook `pre-receive` de `app`, que hay que seguir manteniendo
- **Perfiles `base` y `ha`**: el segundo añade alrededor de 1 GB. Ver [perfiles](../../docs/perfiles-de-laboratorio.md)
- Unos 5 GB de disco libres y `jq`
- `GITLAB_TOKEN` vigente con `api` y `admin_mode` (Semana 18, práctica 01, paso 0): caduca a la semana

---

## 🗂️ Estructura de la Semana

```
week-23-alta_disponibilidad_con_praefect_y_postgresql/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 14 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 8 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia
├── 3-proyecto/                # La capa 23 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — Lo que se cae solo](1-teoria/01-lo-que-se-cae-solo.md) | Puntos únicos de fallo, los nueves y por qué esto no es un respaldo | 15 min |
| [02 — Gitaly Cluster por dentro](1-teoria/02-gitaly-cluster-por-dentro.md) | Almacenamiento virtual, Praefect, réplicas y generaciones | 15 min |
| [03 — Escribir en tres sitios](1-teoria/03-escribir-en-tres-sitios.md) | La transacción de una escritura y el reparto de lecturas | 15 min |
| [04 — Cuando cae un nodo](1-teoria/04-cuando-cae-un-nodo.md) | Detección, primario nuevo, reconciliación y `dataloss` | 15 min |
| [05 — PostgreSQL replicado](1-teoria/05-postgresql-replicado.md) | WAL, slots, réplica síncrona y asíncrona | 15 min |
| [06 — Conmutar la base](1-teoria/06-conmutar-la-base.md) | Promover, evitar dos primarios, y qué pinta PgBouncer | 15 min |
| [07 — Mover y respaldar un cluster](1-teoria/07-mover-y-respaldar-un-cluster.md) | Movimientos, hooks y qué cambia en la recuperación | 15 min |
| [08 — Hasta dónde llega](1-teoria/08-hasta-donde-llega.md) | Lo que sigue siendo único, cuándo compensa y qué es de pago | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — Levantar el cluster](2-practicas/01-levantar-el-cluster.md) | Las claves, los siete contenedores y el segundo almacenamiento | 50 min |
| [02 — Mover los repositorios](2-practicas/02-mover-los-repositorios.md) | `app` primero, el resto después, y las réplicas comprobadas | 45 min |
| [03 — Matar un nodo](2-practicas/03-matar-un-nodo.md) | Un `push` por segundo mientras cae el primario; después, dos nodos | 60 min |
| [04 — La base que decide](2-practicas/04-la-base-que-decide.md) | Réplica síncrona, promoción, PgBouncer y el nodo rehecho | 60 min |

### Proyecto

La **capa 23** de tu plataforma: `docs/alta-disponibilidad.md`, con la arquitectura, los procedimientos, los ensayos medidos y una decisión argumentada. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (8 archivos) | 2 h 00 |
| Prácticas (50 + 45 + 60 + 60 min) | 3 h 35 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 45 min |
| **Total** | **8 h 00** |

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 23 | Fuera de aquí |
|---|---|---|
| Que muera un disco de Git sin perder nada | Tres Gitaly con Praefect: **Free** | — |
| Que muera la base de Praefect | Réplica y promoción a mano | Patroni, con promoción automática |
| Que muera la base de GitLab | Sigue siendo única: la cubre el respaldo | La configuración con Patroni que documenta GitLab es **Premium** |
| Que muera el servidor web | Sigue siendo único | Varios nodos de Rails, balanceador, Redis con Sentinel y almacenamiento de objetos |
| Que arda el edificio | El respaldo fuera de la máquina (Semana 22) | *Geo*: **Premium** |
| Recrear todo esto desde código | A mano, con el compose | Terraform (Semana 24) para lo que vive dentro de GitLab |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| Un alias para no escribir la ruta de Praefect cada vez | `pf() { docker exec -u git praefect /opt/gitlab/embedded/bin/praefect -config /var/opt/gitlab/praefect/config.toml "$@"; }` |
| Todo lo que puede estar mal en el cluster, de una vez | `pf check`: migraciones, nodos, base de datos y repositorios no disponibles |
| Qué nodos van atrasados y por cuántos cambios | `pf dataloss -partially-unavailable` |
| Comparar las tres copias de un proyecto por su contenido | `gitlab-rake "gitlab:praefect:replicas[<id>]"` |
| Proyectos que siguen en un almacenamiento | `GET /projects?repository_storage=default` (administrador) |
| La ruta `@hashed` de un proyecto sin calcular el SHA-256 | `select disk_path from project_repositories where project_id = <id>` en `gitlab-psql` |
| Que un contenedor muerto no resucite solo | `docker kill`: Docker lo trata como parada manual y `restart: unless-stopped` no actúa |
| Hacia qué PostgreSQL apunta PgBouncer ahora mismo | `show databases` en su consola, la base `pgbouncer` |
| `invalid config: not set` en Gitaly al pasarlo a TCP | Omnibus deja de deducir `storage`: hay que escribirlo en `gitaly['configuration']` |

---

## 📌 Entregables

1. El perfil `ha` en marcha y registrado en GitLab como almacenamiento `cluster`
2. Todos los proyectos en el cluster, con tres copias cada uno
3. La rama `ensayo-ha` de `app`, con los commits escritos mientras caía un nodo
4. La incidencia `alta-disponibilidad`, cerrada
5. La réplica de PostgreSQL promovida, y el primario antiguo rehecho como réplica
6. `ha/estado.sh` en `infra/plataforma`
7. `docs/alta-disponibilidad.md` y el apartado nuevo de `docs/recuperacion.md` (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 23
```

Las 14 comprobaciones tienen que pasar, **con el perfil `ha` levantado**: los repositorios viven en él.

Lo que el script **no** puede comprobar es el estado de la réplica de PostgreSQL ni la salida de `praefect dataloss`, porque no salen por la API de GitLab. Las evalúa la rúbrica, con la salida de `ha/estado.sh`.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 22 — Backup, recuperación y respuesta a incidentes](../week-22-backup_recuperacion_y_respuesta_a_incidentes/README.md) | **Semana 23** | [Semana 24 — Terraform y estado remoto en GitLab](../week-24-terraform_y_estado_remoto_en_gitlab/README.md) |

[← Volver al inicio del bootcamp](../README.md)
