# Proyecto — Semana 22: la plataforma sabe volver

> Has perdido la instancia y la has recuperado. Lo que falta es que pueda hacerlo otra persona, un día que no elija nadie, y que lo aprendido cambie la plataforma.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Dejar en pie la **capa 22** de tu plataforma: `docs/recuperacion.md` corregido con lo que le faltó durante el desastre, un postmortem en `docs/postmortems/` y al menos dos acciones con responsable y fecha.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Se usa a partir de |
|---|---|
| El respaldo diario y su vigilancia | S23 (antes de tocar la arquitectura), S24 (el estado de Terraform entra en él), S26 |
| `docs/recuperacion.md` | S23 (qué fallos cubre ya la alta disponibilidad y cuáles siguen siendo suyos), S26 |
| El formato de postmortem | S23 (el fallo de un nodo de Gitaly), S26 (la auditoría revisa que las acciones se cerraron) |
| `gitlab-ensayo` con tus datos | Antes de cada actualización: el ensayo de la S18 deja de usar datos inventados |

Se apoya en la Semana 21: la alerta del respaldo entra por la integración HTTP del escaneo, y el impacto del desastre se mide contra `docs/slo.md`.

Lo que esta semana deja a medias, a propósito: el respaldo está en la misma máquina que la instancia, y volver cuesta minutos de parada. Lo primero se decide en el paso 1. Lo segundo es la Semana 23.

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 22` contra la API de tu instancia.

1. infra/plataforma versiona el script de respaldo y el de vigilancia
2. El script de respaldo falla si falta la base de metadatos del registry
3. Un deploy token activo publica los manifiestos y no puede hacer nada mas
4. Hay al menos dos manifiestos de respaldo publicados
5. El ultimo respaldo tiene menos de dos dias
6. El pipeline programado de infra/plataforma vigila el respaldo
7. El ultimo pipeline de main en infra/plataforma esta en verde
8. El ultimo pipeline programado de infra/plataforma esta en verde
9. La alerta de respaldo viejo salto en el simulacro y se resolvio
10. El registry de app conserva sus etiquetas
11. La incidencia del ensayo de desastre esta cerrada
12. docs/recuperacion.md tiene inventario, objetivos y procedimiento
13. docs/recuperacion.md registra al menos un ensayo con su tiempo medido
14. Hay un postmortem en docs/postmortems
15. Las acciones del postmortem son issues con responsable y fecha

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **El inventario tiene los "no".** Lo que no se respalda aparece con su motivo.
- **RPO y RTO tienen un porqué.** El RPO no es menor que el intervalo entre respaldos, y el RTO sale de una medida con margen.
- **El procedimiento son comandos.** Completos, en orden, con el tiempo esperado de cada paso y qué hacer si falla.
- **El manual se puede leer sin GitLab.** Dice dónde están su copia, el respaldo y la clave del sobre.
- **El postmortem no nombra culpables** y separa desencadenante, condiciones y lo que funcionó.
- **Las acciones habrían cambiado algo.** Cada una habría hecho el incidente más corto, más leve o imposible.
- **Ningún secreto en Git.** Ni la clave del sobre, ni `.env`, ni `gitlab-secrets.json`, ni el *deploy token*.

---

## 💡 Adaptación a tu dominio

El procedimiento es el mismo para todos. Lo que cambia es cuánto duele perder un día, y eso decide el RPO.

| Dominio | Qué se pierde con un RPO de 24 h | Cuándo no se puede estar parado |
|---|---|---|
| 📖 Biblioteca | La corrección de las multas que se revisó por la mañana | La semana de devoluciones de fin de curso |
| 🏋️ Gimnasio | El cambio del cupo de clases, con su discusión en la MR | El primer lunes de enero |
| 🎥 Cine | El parche de la doble reserva | El viernes de estreno |
| 💊 Farmacia | La trazabilidad de quién aprobó el cambio de los lotes | Nunca: es el dominio con el RPO más exigente |

---

## 🚦 Cómo entregarlo

### Paso 1: `docs/recuperacion.md`

En `infra/plataforma`, por merge request. Parte del inventario de la práctica 01 y del borrador de la 03, y complétalo con estos títulos exactos, que son los que busca la comprobación:

```markdown
# Recuperación de la plataforma

Dónde está la copia de este documento, el respaldo y la clave del sobre.
Quién puede ejecutar esto.

## Inventario

## Objetivos

RPO y RTO, cada uno con su porqué. Condición de aborto.

## Procedimiento

Los comandos de la práctica 04, corregidos con lo que tuviste que buscar fuera.

## Comprobaciones

## Copia fuera de la máquina

## Ensayos

| Fecha | Nivel | Tiempo de recuperación | Qué se cambió después |
|---|---|---|---|
| 2026-12-24 | Real | 9 min | … |
```

La fila del ensayo lleva la fecha en formato `AAAA-MM-DD` y el tiempo en minutos (`9 min`).

En **Copia fuera de la máquina**, decide dónde iría la tercera copia: un disco externo, otra máquina o almacenamiento de objetos. Explica por qué puede salir de casa: los datos del `.tar` **no** van cifrados, así que habría que cifrarlos también antes de sacarlos. Hacerlo es opcional; decidirlo, no.

### Paso 2: El postmortem

`docs/postmortems/AAAA-MM-DD-perdida-de-los-volumenes.md`, en la misma merge request:

```markdown
# Pérdida de los volúmenes de GitLab

Fecha, duración, severidad e incidencia (#N).

## Resumen
## Impacto
## Línea de tiempo
## Causa
### Desencadenante
### Condiciones
## Qué funcionó y qué no
## Acciones
```

Escríbelo como si el borrado hubiera sido un accidente: un `docker compose down -v` en la carpeta equivocada. En **Impacto**, resta los minutos del presupuesto de disponibilidad de `docs/slo.md` y razona si el panel de la Semana 21 lo habría reflejado (teoría 08, apartado 4.1). No hace falta levantar el perfil.

### Paso 3: Las acciones

Al menos dos issues con la etiqueta `postmortem`, responsable y fecha:

```bash
source ~/.bc-gitlab
PP=$(printf '%s' "<grupo>/infra/plataforma" | jq -sRr @uri)
YO=$(glab api user | jq .id)
glab api --method POST "projects/$PP/labels" -f name=postmortem -f color="#554488" > /dev/null
glab api --method POST "projects/$PP/issues" -f title="<acción que se puede cerrar>" \
  -f labels=postmortem -F "assignee_ids[]=$YO" -f due_date="$(date -d '+14 days' +%F)" | jq '{iid, due_date}'
```

Enlázalos desde la sección *Acciones*.

### Paso 4: Que lo lea otra persona

Pide a alguien que lea `docs/recuperacion.md` y te diga en qué paso se quedaría. Si trabajas sin compañía, léelo tú mañana, en voz alta. Corrige lo que salga antes de fusionar.

### Paso 5: Verificar y cerrar

```bash
./scripts/verificar-semana.sh 22
```

Con todo en verde, retira la red de seguridad (práctica 04, paso 8) y copia la versión final del manual a `~/bc-respaldo/`.

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `ensayos-registrados` en rojo con la tabla escrita | La fecha no es `AAAA-MM-DD` o falta `min` | El formato del paso 1 |
| `postmortem-escrito` en rojo | El nombre no empieza por la fecha | `2026-12-24-titulo.md` |
| `acciones-del-postmortem` en rojo con dos issues | Alguno no tiene responsable o fecha | Todos los que lleven la etiqueta necesitan las dos cosas |
| `respaldo-reciente` en rojo días después | `cron` no corre: la máquina estaba apagada a esa hora | Cambia la hora, o lanza `bc-respaldar` antes de verificar |
| `respaldo-reciente` en rojo justo tras el desastre | El manifiesto se publicó después del respaldo que restauraste | `bc-respaldar` |
| El RTO es menor que el tiempo medido | Se escribió antes del ensayo | Corrígelo, o cambia lo que lo hace lento |

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 21](../../week-21-observabilidad_slo_y_troubleshooting/3-proyecto/README.md) | **Proyecto Semana 22** | [Proyecto Semana 23](../../week-23-alta_disponibilidad_con_praefect_y_postgresql/3-proyecto/README.md) |

[← Volver a la Semana 22](../README.md)
