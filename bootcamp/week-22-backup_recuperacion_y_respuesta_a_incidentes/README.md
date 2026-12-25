# Semana 22 — Backup, recuperación y respuesta a incidentes

> Esta semana pierdes la instancia a propósito. Antes haces inventario, arreglas un respaldo que terminaba en verde y estaba incompleto, lo automatizas y lo ensayas en una copia. Después borras los volúmenes de verdad, vuelves con el reloj en marcha y escribes un postmortem que cambia algo.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Fijar un RPO y un RTO con motivos, y medir tu tiempo de recuperación real
- Decir qué guarda `gitlab-backup`, qué no, y conseguir que incluya la base del registry
- Guardar los secretos cifrados y aparte, y colocarlos en el momento correcto al restaurar
- Automatizar el respaldo fuera de GitLab y vigilarlo desde dentro
- Distinguir una restauración que responde de una que funciona
- Recuperar la instancia completa tras perder sus volúmenes
- Llevar una incidencia con papeles, mensajes y línea de tiempo
- Escribir un postmortem sin culpables, con acciones que se cierran

---

## 📋 Prerrequisitos

- **Semana 21 completada**: la integración HTTP de alertas de `infra/plataforma`, su pipeline programado y `docs/slo.md`
- **Semana 18 completada**: `infra/plataforma` con `main` protegida, y el perfil `ensayo`, que aquí se reutiliza
- **Semana 20 completada**: la clave de Cosign, que entra en el inventario
- **Semana 16 completada**: el clúster k3d, que se para para hacer sitio a las restauraciones
- **Semana 15 completada**: el `config.toml` del runner, que entra en el sobre
- **Semana 14 completada**: `destino` y sus claves
- **Semana 13 completada**: imágenes con etiquetas en el registry de `app`, y los paquetes genéricos
- **Semana 10 completada**: `docs/secretos.md`, el inventario de credenciales
- **Perfil `base`**, y `ensayo` en la práctica 03. Los dos no caben a la vez en 16 GB: ver [perfiles](../../docs/perfiles-de-laboratorio.md)
- **Unos 25 GB de disco libres**, `gpg`, `jq` y `cron`
- Un gestor de contraseñas para la clave del sobre

---

## 🗂️ Estructura de la Semana

```
week-22-backup_recuperacion_y_respuesta_a_incidentes/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 15 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 8 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre tu instancia
├── 3-proyecto/                # La capa 22 de tu plataforma
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — Qué puedes perder](1-teoria/01-que-puedes-perder.md) | RPO, RTO y MTTR, el inventario, lo que no es un respaldo | 15 min |
| [02 — Qué guarda `gitlab-backup`](1-teoria/02-que-guarda-gitlab-backup.md) | El contenido del `.tar`, las opciones y la base del registry que falta | 15 min |
| [03 — Los secretos van aparte](1-teoria/03-los-secretos-van-aparte.md) | `gitlab-secrets.json`, el sobre cifrado, `gitlab:doctor:secrets` | 15 min |
| [04 — El respaldo automático](1-teoria/04-el-respaldo-automatico.md) | Dónde corre, el manifiesto, quién lo vigila y con qué umbral | 15 min |
| [05 — Restaurar](1-teoria/05-restaurar.md) | Las condiciones, el orden, las comprobaciones y el aislamiento | 15 min |
| [06 — El ensayo de desastre](1-teoria/06-el-ensayo-de-desastre.md) | Tres niveles, la red de seguridad, qué se mide | 15 min |
| [07 — Responder a un incidente](1-teoria/07-responder-a-un-incidente.md) | Fases, papeles, comunicación, la línea de tiempo de GitLab | 15 min |
| [08 — El postmortem](1-teoria/08-el-postmortem.md) | Sin culpables, causa y condiciones, acciones que se cierran | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — Inventario y primer respaldo](2-practicas/01-inventario-y-primer-respaldo.md) | El inventario, un respaldo incompleto, la base del registry y la línea base | 50 min |
| [02 — El respaldo automático](2-practicas/02-el-respaldo-automatico.md) | El script, el sobre cifrado, `cron`, la vigilancia y su simulacro | 60 min |
| [03 — Restaurar en otra instancia](2-practicas/03-restaurar-en-otra-instancia.md) | Una restauración con secretos ajenos, y la buena, con tiempos | 50 min |
| [04 — El desastre](2-practicas/04-el-desastre.md) | Borrar los volúmenes, recuperar la instancia y contarlo en una incidencia | 55 min |

### Proyecto

La **capa 22** de tu plataforma: `docs/recuperacion.md` completo y corregido con lo aprendido, el postmortem del ensayo y sus acciones. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (8 archivos) | 2 h 00 |
| Prácticas (50 + 60 + 50 + 55 min) | 3 h 35 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 45 min |
| **Total** | **8 h 00** |

> [!WARNING]
> La práctica 04 **borra los volúmenes de tu instancia**. Se hace con un respaldo ensayado y una copia de seguridad previa, y en ese orden. Hazla con tiempo por delante, no al final de la noche.

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 22 | Después |
|---|---|---|
| No perder más de un día | Respaldo diario: RPO de 24 h | Una réplica de PostgreSQL y de Gitaly (Semana 23), además del respaldo |
| Que la caída de un nodo no se note | Aquí se nota: se restaura | Alta disponibilidad (Semana 23) |
| La copia fuera de la máquina | Se decide y se escribe en el proyecto | Almacenamiento de objetos o un disco externo |
| Réplica en otra región | Respaldo frío | *Geo*: Premium |
| Recrear grupos, permisos y ajustes sin restaurar | Vienen en el respaldo | Terraform (Semana 24) |
| Guardias y escalado | Una tabla de responsables | *On-call schedules*: Premium |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| Saber en un segundo si el respaldo lleva la base del registry | `tar -tf <respaldo>.tar \| grep '^db/'`: tiene que salir `registry_database.sql.gz` |
| Qué secretos no se pueden descifrar, fila a fila | `gitlab-rake gitlab:doctor:secrets VERBOSE=1` |
| Poner un archivo en un volumen antes del primer arranque | `docker compose create <servicio>`, `docker cp`, y después `start` |
| Copiar un directorio de un contenedor sin pasar por disco | `docker cp <contenedor>:/ruta - \| gpg --symmetric …`: con `-`, `docker cp` escribe un `tar` |
| Mirar dentro de un `tar` cifrado sin descifrarlo en disco | `gpg -d sobre.tar.gpg \| tar -tf -` |
| Que dos `cron` no se pisen | `exec 9> .cerrojo; flock -n 9 \|\| exit 1`: se suelta solo |
| El fin real del arranque de GitLab en Docker | La línea `gitlab Reconfigured!` del log; `healthy` puede llegar antes |
| Apuntar en una incidencia algo que pasó hace horas | `timelineEventCreate` en GraphQL, con `occurredAt` |
| Restaurar otra versión sin tocar `.env` | `export ENSAYO_VERSION=…`: la terminal gana al archivo |

---

## 📌 Entregables

1. `respaldo/respaldar.sh` y `respaldo/vigilar.mjs` en `infra/plataforma`
2. Un respaldo diario por `cron`, con la base del registry y el sobre cifrado, y sus manifiestos publicados con un *deploy token* mínimo
3. `vigilar-respaldo` en el pipeline programado, con su alerta probada y resuelta
4. La instancia recuperada tras perder sus volúmenes, con cero secretos ilegibles y las etiquetas del registry
5. La incidencia `desastre` cerrada, con su línea de tiempo
6. `docs/recuperacion.md` con inventario, objetivos, procedimiento y ensayos (proyecto)
7. El postmortem y sus acciones como issues con responsable y fecha (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 22
```

Las 15 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es que la clave del sobre esté fuera de la máquina, que otra persona pueda seguir tu manual, ni que el postmortem llegue a las condiciones en lugar de quedarse en el error. Lo evalúa la rúbrica.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 21 — Observabilidad, SLO y troubleshooting](../week-21-observabilidad_slo_y_troubleshooting/README.md) | **Semana 22** | [Semana 23 — Alta disponibilidad con Praefect y PostgreSQL](../week-23-alta_disponibilidad_con_praefect_y_postgresql/README.md) |

[← Volver al inicio del bootcamp](../README.md)
