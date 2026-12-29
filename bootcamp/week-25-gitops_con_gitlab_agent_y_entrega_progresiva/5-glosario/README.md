# 📖 Glosario — Semana 25

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## A

**Aborto** (*abort*) — Retirada automática de un canario que no pasa el análisis. No cambia Git.

**Agente** (*GitLab agent for Kubernetes*, **Free**) — Conexión permanente del clúster a GitLab, abierta desde dentro. El programa se llama `agentk`.

**Análisis** (`AnalysisTemplate`, `AnalysisRun`) — La pregunta que se hace al canario, y cada vez que se ha hecho.

**Auto DevOps** (**Free**) — Pipeline completo de GitLab, de la construcción al despliegue, que se activa con una casilla.

**Azul/verde** (*blue/green*) — Dos entornos completos y un cambio de golpe entre ellos.

## C

**Canario** (*canary*) — Versión nueva que atiende a una parte pequeña del tráfico mientras se decide.

**`ci_access`** (**Free**) — Lista de proyectos cuyos jobs pueden usar el agente. Que cada job lleve su identidad es **Premium**.

## D

***Deploy token*** (**Free**) — Credencial de un proyecto, sin persona detrás. Aquí, siempre de solo lectura.

## E

**Entrega progresiva** (*progressive delivery*) — Publicar por fases, midiendo antes de pasar a la siguiente.

## F

**Flux** — Conjunto de controladores que mantienen un clúster igual que un repositorio.

## G

**GitOps** — Forma de operar en la que Git declara el estado y un agente lo reconcilia sin parar.

**`GitRepository`** — Recurso de Flux que dice de dónde leer y cada cuánto.

## K

**KAS** (**Free**) — Parte de GitLab que recibe a los agentes y les pasa las peticiones.

**`Kustomization`** — En Flux, la orden de aplicar una carpeta. En Kustomize, el archivo que lista los manifiestos.

## P

***Prune*** — Borrar del clúster lo que se ha borrado de Git.

***Pull* y *push*** — Que el destino traiga el estado, o que un pipeline se lo mande.

## R

**Reconciliar** — Comparar lo que hay con lo declarado y corregir la diferencia, una y otra vez.

**Reversión** (*revert*, **Free**) — MR que deshace otra. En GitOps, es la forma de volver atrás.

**`Rollout`** — Recurso de Argo Rollouts que sustituye al `Deployment` y añade pasos.

## S

***Server-side apply*** — Modo de aplicar en el que Kubernetes apunta quién es dueño de cada campo.

## U

**`user_access`** (**Free**) — Quién puede ver el clúster desde GitLab. Con la identidad de cada persona es **Premium**.

---

[← Volver a la Semana 25](../README.md)
