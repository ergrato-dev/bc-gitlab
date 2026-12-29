# Volver atrás

> El clúster se protege en un minuto. Git tarda lo que tardes tú en decirle la verdad.

## 🎯 Objetivos

- Separar el aborto de la reversión
- Volver atrás sin saltarse Git
- Situar Auto DevOps frente a lo que has montado

---

## 1. Qué problema resuelve

A las tres de la mañana nadie quiere pensar el procedimiento. Hay dos acciones distintas y conviene no mezclarlas:

| | Aborto | Reversión |
|---|---|---|
| Quién | Argo Rollouts | Una persona, con una MR |
| Qué cambia | Los pods | Git |
| Cuándo | Al segundo fallo del análisis | Cuando se confirma |
| Qué deja | Usuarios a salvo, `main` pidiendo la versión mala | `main` y clúster de acuerdo |

---

## 2. Por qué no basta con el aborto

Tras el aborto, el `Rollout` queda `Degraded` y no reintenta. Parece estable, pero:

- La siguiente persona que publique partirá de un `main` que describe algo que no corre.
- Si reconstruyes el clúster, la primera versión será la mala. Y la primera **no hace canario**.

La reversión cierra ese hueco. Como la versión estable sigue corriendo, el `Rollout` la reconoce y vuelve a `Healthy` sin repetir los pasos.

---

## 3. Lo que no se hace

`kubectl rollout undo`, `kubectl set image` y el botón de la herramienta de turno cambian el clúster, no Git. Flux lo deshace en un minuto, y habrás hecho dos despliegues en plena avería.

En GitLab, el botón *Rollback* de un entorno **vuelve a ejecutar el job** de aquel despliegue. En la Semana 14 eso volvía a desplegar. Aquí el job solo comprueba, así que no devuelve nada: con GitOps, volver atrás es *Revert*.

---

## 4. Si no se puede volver

Revertir recupera el código, no los datos. Si la versión mala escribió mal, el revert no lo corrige. Por eso el canario importa: con un pod de cuatro durante menos de un minuto, hay poco que reparar.

---

## 5. ¿Y Auto DevOps?

Auto DevOps (**Free**) trae todo esto montado: construye, prueba, escanea y despliega en Kubernetes con un chart, a partir de una plantilla. Se activa con una casilla.

| | Auto DevOps | Lo que tienes |
|---|---|---|
| Puesta en marcha | Minutos | 25 semanas |
| Quién aplica | El pipeline, a través del agente (*push*) | Flux (*pull*) |
| Permiso del agente | Escribir en el clúster | Leer |
| Despliegue por fases | Por tiempo, sin análisis | Con análisis |
| Escáneres | Las plantillas; parte de los informes son **Ultimate** | Los tuyos, con puerta |
| Entender un fallo | Leer una plantilla ajena | Leer tu YAML |

Es una buena opción para muchos proyectos parecidos y un equipo que no quiere operar esto. Ahora puedes decidir sabiendo qué hay detrás de la casilla.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Dar el incidente por cerrado al abortar | `main` sigue pidiendo la versión mala | Revert, y después el arreglo |
| Arreglar hacia delante con prisa | Una segunda versión sin probar en plena avería | Primero volver, después corregir |
| Volver a publicar sin una prueba nueva | El mismo error, con otro SHA | Una prueba que lo habría parado |

---

## 📚 Para seguir

- [Revertir una MR](https://docs.gitlab.com/user/project/merge_requests/revert_changes/)
- [Auto DevOps](https://docs.gitlab.com/topics/autodevops/)
- [Entornos y despliegues](https://docs.gitlab.com/ci/environments/)

[← Volver a la Semana 25](../README.md)
