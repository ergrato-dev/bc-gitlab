# El día después

> Construirla ha llevado seis meses. Mantenerla no tiene fecha de fin.

## 🎯 Objetivos

- Hacer el calendario de lo que caduca
- Repartir el mantenimiento en semana, mes y trimestre
- Reconocer cuándo no te compensa operar tu GitLab

---

## 1. Qué problema resuelve

Lo que has montado está lleno de fechas, y las pusiste tú: tokens de 90 días, excepciones de seguridad, membresías con caducidad. Hiciste bien. Pero si nadie las apunta, dentro de tres meses la plataforma empezará a pararse por partes, cada una con un error distinto.

---

## 2. Lo que caduca

| Qué | Semana | Qué se rompe al caducar |
|---|:--:|---|
| Token `gobernanza-ci` | 09 | Todas las MR, en rojo |
| Token de grupo `auditor` | 17 | La auditoría diaria y el sitio |
| Excepciones de Trivy | 19 | El pipeline de `app` |
| Token de la cuenta `terraform` | 24 | El plan, la aplicación y la búsqueda de deriva |
| *Deploy tokens* de Flux y del registry, si les pusiste fecha | 25 | El clúster deja de sincronizar |
| Clave de firma de Cosign | 20 | No caduca. Se rota igualmente, con el ensayo que ya hiciste |

Un token de grupo o de proyecto se **rota** por API antes de que venza: el nuevo hereda permisos y el viejo queda revocado. No esperes al último día: si algo falla al rotar, quieres que el viejo siga valiendo.

---

## 3. El mantenimiento

| Cada cuánto | Qué | Por qué no más tarde |
|---|---|---|
| Semana | Mirar la auditoría y las incidencias abiertas | Un ✗ de una semana ya es normalidad |
| Mes | Subir el parche de GitLab, con respaldo antes | Las CVE de GitLab se explotan pronto |
| Mes | Caducidades de los próximos 30 días | Después ya es una avería |
| Trimestre | Restaurar un respaldo en la instancia de ensayo | Un respaldo sin restaurar es una esperanza |
| Trimestre | Repasar quién tiene acceso | La gente cambia de sitio; sus permisos, no |
| Año | Volver a leer los ADR | El contexto que los justificaba puede haber cambiado |

GitLab publica una versión menor cada mes y da parches de seguridad a las tres últimas. Dejarla quieta seis meses no es estabilidad: es quedarse sin parches y con varias paradas de actualización por delante.

---

## 4. ¿Compensa?

Ahora puedes contestar con datos.

| A favor de operarla | En contra |
|---|---|
| Los datos no pueden salir de tu red | Eres un equipo pequeño y nadie está de guardia |
| Integraciones que un servicio no permite | Solo usas repositorio, issues y pipelines |
| Muchos usuarios y poco presupuesto de licencias | Tus horas de mantenimiento cuestan más que la licencia |

Con lo que apuntaste en `docs/finops.md` y las horas del calendario de arriba tienes los dos lados de la cuenta. Decidir que **no** compensa, sabiendo por qué, también es trabajo de ingeniería de plataformas.

---

## 5. Lo que esta plataforma no tiene

Dilo antes de que te lo pregunten:

- Todo corre en **una máquina**. Las réplicas cubren un proceso muerto, no un disco roto.
- HTTP en el laboratorio. Fuera de aquí, TLS es lo primero.
- Aprobaciones obligatorias por regla, informe de vulnerabilidades y eventos de auditoría con API son de pago (**Premium** o **Ultimate**). Los has sustituido, y cada sustituto lo mantienes tú.
- El correo saliente y el soporte a usuarios no se han tocado.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Tokens sin caducidad «para no tener que rotar» | Una filtración vale para siempre | Un calendario |
| Actualizar cuando haya tiempo | No lo habrá, y el salto crece | Una fecha al mes |
| Que solo lo sepas tú | Eres el punto único de fallo que no sale en el diagrama | El sitio, y otra persona que lo haya leído |

---

## 📚 Para seguir

- [Política de mantenimiento de GitLab](https://docs.gitlab.com/policy/maintenance/)
- [Rotar un token de grupo por API](https://docs.gitlab.com/api/group_access_tokens/#rotate-a-group-access-token)

[← Volver a la Semana 26](../README.md)
