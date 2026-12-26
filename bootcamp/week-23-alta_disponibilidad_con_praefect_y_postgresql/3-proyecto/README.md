# Proyecto — Semana 23: la plataforma aguanta un golpe

> Has matado servidores y has contado los commits. Falta dejarlo escrito para quien esté de guardia, y contestar a una pregunta incómoda: ¿necesitabas todo esto?

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 23** de tu plataforma: `docs/alta-disponibilidad.md` con arquitectura, puntos únicos de fallo, procedimientos, ensayos y una decisión; `ha/estado.sh` en `main`; y el manual de recuperación puesto al día.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| El almacenamiento `cluster` | Todas: tus proyectos viven ahí. El perfil `ha` pasa a levantarse junto a `base` |
| `ha/estado.sh` | S26 (la auditoría lo ejecuta) |
| `docs/alta-disponibilidad.md` | S26 (la defensa empieza por la decisión) |
| El apartado nuevo de `docs/recuperacion.md` | El próximo ensayo de restauración |

Se apoya en la Semana 22 para lo que la réplica no cubre, y en `docs/slo.md` de la 21 para decidir.

Desde ahora, el arranque del laboratorio es:

```bash
docker compose --profile base --profile ha up -d
```

> [!IMPORTANT]
> Sin el perfil `ha`, GitLab arranca y ningún proyecto enseña su código. Si más adelante necesitas la memoria, el paso 5 explica cómo volver a `default`.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 23` contra la API de tu instancia.

1. La instancia crea los repositorios nuevos en el almacenamiento cluster
2. El repositorio de app vive en el cluster
3. El repositorio de infra/plataforma vive en el cluster
4. No queda ningun proyecto en el almacenamiento default
5. El movimiento de app al cluster termino bien
6. La rama ensayo-ha conserva todos los commits escritos durante la caida
7. La incidencia de la caida del nodo esta cerrada
8. docs/alta-disponibilidad.md describe la arquitectura y los puntos unicos de fallo
9. docs/alta-disponibilidad.md tiene los procedimientos de los dos fallos
10. docs/alta-disponibilidad.md registra dos ensayos con sus segundos
11. docs/alta-disponibilidad.md decide si la plataforma necesita alta disponibilidad
12. docs/recuperacion.md explica como restaurar con el cluster
13. infra/plataforma versiona el script que comprueba el cluster
14. El ultimo pipeline de main en infra/plataforma esta en verde

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **Los puntos únicos de fallo están todos**, también los que has añadido esta semana.
- **Los procedimientos son comandos**, en orden, con la comprobación que dice si puedes pasar al siguiente.
- **`accept-dataloss` aparece con sus condiciones**, no como solución al `404`.
- **Las cifras son las tuyas**, con su fecha, y no las de la documentación.
- **La decisión tiene números**: tiempo de recuperación, frecuencia, presupuesto y coste.
- **Ninguna clave `HA_*`** en un repositorio, una issue o un log.

---

## 💡 Adaptación a tu dominio

| Dominio | Qué cambia en la decisión |
|---|---|
| 📖 Biblioteca | Equipo pequeño y horario de oficina: 10 minutos de restauración se toleran |
| 🏋️ Gimnasio | Los cambios se concentran antes de enero: quizá solo compensa esas semanas |
| 🎥 Cine | Los viernes hay parches urgentes: importa más desplegar que clonar |
| 💊 Farmacia | Perder un commit de trazabilidad es inaceptable: pesa la consistencia, no los segundos |

---

## 🚦 Cómo entregarlo

### Paso 1: `docs/alta-disponibilidad.md`

En la rama `alta-disponibilidad` de `infra/plataforma`, con estos títulos exactos:

```markdown
# Alta disponibilidad

## Arquitectura

Las piezas, qué guarda cada una y cómo se levanta. Quién es hoy el primario de PostgreSQL.

## Puntos únicos de fallo

| Componente | ¿Duplicado? | Qué se para | Qué lo cubre |
|---|---|---|---|

## Procedimientos

### Cae un Gitaly
### Un repositorio sale como unavailable
### Cae el primario de PostgreSQL
### Cae la réplica síncrona

## Ensayos

| Fecha | Fallo | Corte | Hasta recuperar la redundancia |
|---|---|---|---|
| 2026-12-28 | Primario de `app` en Gitaly | 14 s | 22 s |
| 2026-12-28 | Primario de PostgreSQL | 95 s | 180 s |

## Decisión
```

Los cuatro procedimientos salen de las prácticas 03 y 04. Cada uno empieza por **cómo se reconoce** y termina por **cómo sabes que has acabado**, que no es "el servicio responde" sino "vuelve a haber tres copias" o "la réplica está en `streaming`". Cita `praefect dataloss` y `pg_promote()` donde toque.

Las filas de la tabla llevan la fecha en formato `AAAA-MM-DD` y los tiempos en segundos (`14 s`). Las de arriba son un ejemplo.

### Paso 2: La decisión

Media página, en `## Decisión`. Responde con tus cifras:

1. ¿Cuánto dura una caída con el respaldo de la Semana 22, y cuánto con esto?
2. ¿Cuántas veces al año tendría que ocurrir para que compense?
3. ¿Qué cuesta? Memoria, disco, y horas de quien lo mantiene.
4. ¿Se queda, se quita o se amplía? Con qué condición cambiarías de opinión.

"No compensa" es una respuesta correcta si los números la sostienen.

### Paso 3: `docs/recuperacion.md`

Tu manual de la Semana 22 restauraría hoy una instancia sin código (teoría 07, apartado 5). Añade:

```markdown
## Con el cluster

Qué hay que levantar antes de restaurar, y con qué variables.
Cómo se ensaya en gitlab-ensayo.
Cómo se comprueba que los repositorios han vuelto.
```

El orden es el del procedimiento que ya tienes, con dos cambios: `docker compose --profile ha up -d` antes de arrancar `gitlab`, con las claves `HA_*` del sobre en `.env`; y en `gitlab-ensayo`, `ENSAYO_CLUSTER=true`. Actualiza también el inventario: los volúmenes `bc-gitlab-ha-*` **no** se respaldan, y el motivo se escribe.

### Paso 4: Fusionar

Los dos documentos y `ha/estado.sh` van en la misma merge request, con la salida del script pegada en la descripción. Fusiona cuando el pipeline esté en verde.

```bash
./scripts/verificar-semana.sh 23
```

### Paso 5 (opcional): Volver a `default`

Si tu decisión es quitarlo, hazlo **después** de verificar la semana, y en este orden:

```bash
glab api --method PUT "application/settings?repository_storages_weighted%5Bcluster%5D=0&repository_storages_weighted%5Bdefault%5D=100" > /dev/null
glab api --method POST project_repository_storage_moves -f source_storage_name=cluster -f destination_storage_name=default
glab api --method POST snippet_repository_storage_moves -f source_storage_name=cluster -f destination_storage_name=default
until [ "$(glab api 'projects?repository_storage=cluster&per_page=100' | jq length)" = 0 ]; do sleep 3; done; echo "nada en cluster"
for t in project snippet; do
  glab api "${t}_repository_storage_moves?per_page=100" | jq -r --arg t "$t" 'group_by(.state)[] | "\($t) \(.[0].state): \(length)"'
done
```

Solo cuando todos estén en `finished`:

```bash
docker compose --profile ha stop
```

Deja `HA_ENABLED=true` y los volúmenes hasta haber hecho un respaldo nuevo.

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `sin-commits-perdidos` en rojo | Menos de 40 commits, o un hueco en la numeración | Práctica 03, paso 4: `git push` final |
| `ensayos-con-tiempos` en rojo | Falta una fila, la fecha o la `s` tras un espacio | El formato del paso 1 |
| Todo en rojo con `500` o `404` | El perfil `ha` no está levantado | `docker compose --profile ha up -d` |
| `nada-en-default` en rojo | Un proyecto creado antes de cambiar los pesos | Práctica 02, paso 5 |
| La decisión dice "sí, porque es mejor" | No se han usado las cifras | Paso 2 |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 22](../../week-22-backup_recuperacion_y_respuesta_a_incidentes/3-proyecto/README.md) | **Proyecto Semana 23** | [Proyecto Semana 24](../../week-24-terraform_y_estado_remoto_en_gitlab/3-proyecto/README.md) |

[← Volver a la Semana 23](../README.md)
