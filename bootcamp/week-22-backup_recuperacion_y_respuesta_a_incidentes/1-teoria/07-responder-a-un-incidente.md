# Responder a un incidente

> Durante una incidencia se hacen dos trabajos a la vez: arreglar y contar. Si solo se arregla, nadie sabe qué pasa. Si solo se cuenta, no se arregla.

## 🎯 Objetivos

- Distinguir mitigar de resolver, y hacerlo en ese orden
- Repartir los papeles, también cuando estás solo
- Usar las incidencias de GitLab y su línea de tiempo

---

## 1. Qué problema resuelve

Con la plataforma caída, lo natural es que tres personas prueben tres cosas a la vez, que nadie lo anote y que alguien pregunte cada cinco minutos cuánto falta. Un proceso mínimo evita las tres.

---

## 2. Las fases

| Fase | Pregunta | Termina cuando |
|---|---|---|
| **Detectar** | ¿Pasa algo? | Existe una incidencia abierta |
| **Valorar** | ¿A quién afecta y cuánto? | Tiene severidad |
| **Mitigar** | ¿Cómo dejo de hacer daño? | La gente puede trabajar |
| **Resolver** | ¿Cuál era la causa? | No va a volver mañana |
| **Aprender** | ¿Qué cambiamos? | Hay acciones con dueño y fecha |

**Mitigar va antes que resolver.** Volver a la versión anterior sin saber por qué falló la nueva es una buena respuesta. Investigar la causa con la plataforma parada, no.

### 2.1 Severidad

Se decide por impacto, no por dificultad:

| Severidad | En esta plataforma | Reacción |
|---|---|---|
| **S1** | Nadie puede trabajar, o hay pérdida de datos | Se deja todo |
| **S2** | Una función importante no va: pipelines, registry | Hoy |
| **S3** | Molesta y tiene rodeo | Entra en la planificación |

---

## 3. Los papeles

| Papel | Qué hace | Qué no hace |
|---|---|---|
| **Coordina** | Decide, reparte, lleva el reloj | No escribe comandos |
| **Opera** | Ejecuta y dice en voz alta lo que ejecuta | No responde preguntas de fuera |
| **Comunica** | Informa a intervalos fijos | No promete horas |

Si estás solo, los papeles siguen existiendo y te turnas. Cada cierto tiempo suelta el teclado, mira el reloj, revisa la condición de aborto y escribe una línea.

### 3.1 Un mensaje que sirve

> **12:10** — GitLab no está disponible desde las 12:02. No se puede hacer push ni ver issues. Estamos restaurando el respaldo de las 12:00 de ayer: **lo hecho después de esa hora habrá que repetirlo**. Próxima actualización a las 12:30.

Dice el impacto, qué se hace, qué se pierde y cuándo se volverá a informar. No dice cuándo estará arreglado.

---

## 4. Las incidencias de GitLab

Una **incidencia** (*incident*, **Free**) es un tipo de elemento de trabajo, como los issues de la Semana 5. Aparece en `Monitor → Incidents` y se abre de tres formas: desde una alerta (Semana 21), a mano o por API.

```bash
glab api --method POST "projects/$PP/issues" \
  -f title="GitLab no disponible: volúmenes perdidos" \
  -f issue_type=incident -f labels=desastre
```

### 4.1 La línea de tiempo

La pestaña **Timeline** guarda eventos con su propia hora, distinta de la hora a la que los escribes. Es justo lo que hace falta aquí: durante el desastre no hay GitLab donde escribir. **Se toman notas en un archivo local y se pasan después.**

La API REST no la cubre. GraphQL sí:

```graphql
mutation {
  timelineEventCreate(input: {
    incidentId: "gid://gitlab/Issue/<id>"
    note: "Volúmenes borrados"
    occurredAt: "2026-12-24T12:02:00Z"
    timelineEventTagNames: ["Start time"]
  }) { errors timelineEvent { id occurredAt } }
}
```

Las etiquetas vienen dadas: `Start time`, `End time`, `Impact detected`, `Response initiated`, `Impact mitigated` y `Cause identified`. Con ellas, los intervalos de la teoría 06 salen de restar horas.

### 4.2 Qué es de pago

| Función | Tier | Sustituto del bootcamp |
|---|---|---|
| Incidencias, alertas y línea de tiempo | **Free** | — |
| *On-call schedules* y *escalation policies* | Premium | Una tabla de responsables en `docs/recuperacion.md` |
| Cuenta atrás de SLA | Premium | La condición de aborto escrita |
| *Status page* | Ultimate | Un mensaje en el canal del equipo |

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Reiniciar antes de mirar | Borra la evidencia y a veces "lo arregla" sin explicación |
| Dos personas cambiando cosas a la vez | Nadie sabe qué cambio hizo efecto |
| Reconstruir la línea de tiempo al día siguiente | La memoria ordena los hechos a su gusto |
| Prometer una hora de vuelta | La primera promesa rota resta crédito a las demás |

---

## 📚 Para seguir

- [Incidents](https://docs.gitlab.com/operations/incident_management/incidents/)
- [Timeline events](https://docs.gitlab.com/operations/incident_management/incident_timeline_events/)
- [Google SRE — Managing incidents](https://sre.google/sre-book/managing-incidents/)

[← Volver a la Semana 22](../README.md)
