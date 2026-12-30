# Lo que se mira cada noche

> Una auditoría es una foto. Lo que no puede fallar necesita una cámara.

## 🎯 Objetivos

- Elegir qué comprobaciones merecen correr a diario
- Dar tres resultados, no dos
- Comprobar que dos sistemas dicen lo mismo

---

## 1. Qué problema resuelve

La auditoría completa tiene más de cuatrocientas comprobaciones, necesita un token de administración y a alguien que lea el resultado. No se puede correr cada noche, ni hace falta: que exista un ADR no cambia de un día para otro.

De todo eso se separan los **invariantes**: las pocas cosas que tienen que ser ciertas *siempre*, y que si dejan de serlo te hacen levantarte de la silla.

---

## 2. Cómo se eligen

Una comprobación entra en la lista diaria si contesta que sí a las tres preguntas:

1. **¿Puede cambiar sola?** Un respaldo que deja de correr, sí. Un documento, no.
2. **¿Harías algo hoy si falla?** Si la respuesta es «ya lo miraré», no es un invariante.
3. **¿Se puede leer con pocos permisos?** El bot `auditor` de la Semana 17 es Reporter con `read_api`. No se le sube el rol para mirar más cosas.

La tercera deja cosas fuera, y es un buen trato. Con ese rol, `GET /projects/:id/protected_tags`, las variables y los *deploy tokens* devuelven `403`. Un token que lo ve todo, guardado en un pipeline que corre solo, es un riesgo mayor que lo que vigila.

---

## 3. Fechas, no solo colores

Un pipeline programado en verde puede ser de hace un mes: si la programación se quedó sin dueño, el último resultado sigue siendo «éxito».

```ts
const programado = (r, ahora) => r[0][0]?.status === 'success' && reciente(r[0][0].created_at, 36, ahora);
```

Por eso todo lo periódico se comprueba con **estado y fecha**. 36 horas dan margen a una noche con la máquina apagada, y no a dos.

---

## 4. Tres resultados

| Resultado | Qué significa |
|:--:|---|
| ✓ | Lo he leído y se cumple |
| ✗ | Lo he leído y no se cumple |
| ? | No lo he podido leer |

GitLab contesta `404` tanto a lo que no existe como a parte de lo que no te deja ver. Si el auditor contase ese `404` como «no hay problemas», quitarle permisos lo pondría en verde. Lo que no se puede leer **no se da por bueno**: también hace fallar el job.

---

## 5. Que dos sistemas digan lo mismo

Las comprobaciones de cada semana miran una pieza. Las averías que quedan a estas alturas viven entre dos piezas que, por separado, están bien:

| Una dice | La otra dice | La pregunta |
|---|---|---|
| La última release es `v1.0.0` | `rollout.yaml` pide un SHA | ¿Es el SHA de esa release? |
| El respaldo de anoche acabó bien | La última restauración fue en diciembre | ¿Alguien ha probado uno reciente? |
| `main` está protegida | El bot de Terraform puede fusionar | ¿Quién puede usar ese bot? |

La primera la automatizas esta semana. Las otras dos necesitan una persona.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Vigilarlo todo | Siempre hay algo en rojo, y se deja de mirar | Diez reglas que importen |
| Un token de administración en el pipeline | Quien toque ese proyecto controla la instancia | Reporter con `read_api` |
| Tratar un error de lectura como «sin hallazgos» | Un fallo de permisos se ve verde | El tercer resultado |

---

## 📚 Para seguir

- [Roles y permisos](https://docs.gitlab.com/user/permissions/)
- [SRE Workbook — Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/)

[← Volver a la Semana 26](../README.md)
