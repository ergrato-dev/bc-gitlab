# Quién aplica

> Hasta hoy, tu pipeline entraba en el destino y dejaba algo. Esta semana nadie entra: el destino mira qué debería tener y se corrige solo.

## 🎯 Objetivos

- Distinguir un despliegue que empuja de uno que tira
- Reconocer los cuatro principios de GitOps
- Decidir cuándo compensa cada modelo

---

## 1. Qué problema resuelve

En la Semana 14, un job entraba por SSH en el destino y copiaba una versión. Funciona, y tiene tres costes:

- El pipeline guarda una llave que abre producción.
- Entre dos despliegues, nadie sabe si el destino sigue como quedó.
- Para saber qué corre hay que preguntarle al destino, o fiarse del último job verde.

---

## 2. Empujar y tirar

| | Empujar (*push*) | Tirar (*pull*) |
|---|---|---|
| Quién aplica | Un job del pipeline | Un controlador dentro del clúster |
| Quién tiene la llave | GitLab, con permiso de escritura en el destino | El clúster, con permiso de lectura en Git |
| Qué ocurre entre despliegues | Nada | Se compara y se corrige |
| Si el destino se pierde | Hay que relanzar los jobs, en orden | Se apunta un clúster nuevo al repositorio |
| Cómo sabes si acabó bien | El job lo dice | Hay que preguntarlo |

La última fila es el precio. Con *pull*, el pipeline termina antes que el despliegue. Por eso en la práctica 03 escribes un job que espera.

---

## 3. Los cuatro principios

[OpenGitOps](https://opengitops.dev/) los resume así. Lo que describes es:

1. **Declarativo**: dices qué quieres, no qué pasos dar.
2. **Versionado e inmutable**: cada estado es un commit.
3. **Traído automáticamente**: un agente lo recoge, sin que nadie lo empuje.
4. **Reconciliado sin parar**: se compara y se corrige, también cuando nadie ha cambiado nada.

En la Semana 24 cumplías los dos primeros. Terraform se aplicaba con un botón, y la deriva se investigaba antes de tocarla. Los dos últimos son lo nuevo.

---

## 4. Un repositorio para el código y otro para el estado

`app` dice **cómo se construye**; `infra/gitops`, **qué versión corre**. Separarlos permite:

- volver a una versión anterior sin tocar el código
- dar permiso para publicar a quien no escribe código, o al revés
- leer el historial de producción sin los commits de desarrollo

El enlace entre los dos es el SHA de la imagen. Lo cambia una MR, así que cada publicación tiene autor, fecha y revisión.

![El camino de una versión: de la imagen a Git y de Git al clúster](../0-assets/01-el-camino-de-una-version.svg)

---

## 5. Cuándo no

GitOps necesita algo que reconcilie. Para una máquina con un servicio, el job de la Semana 14 es más simple y basta. Tu `destino` sigue desplegándose así, y no pasa nada: son dos modelos en la misma plataforma.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un pipeline con `cluster-admin` «porque es interno» | Quien edita `.gitlab-ci.yml` controla el clúster | Que tire el clúster, o un permiso mínimo |
| Llamar GitOps a `kubectl apply` desde un job | Nadie corrige lo que pasa después | Un controlador que reconcilie |
| Manifiestos dentro del repositorio de la aplicación, con el SHA que se cambia solo | Cada publicación crea un commit que lanza otro pipeline | Un repositorio para el estado |

---

## 📚 Para seguir

- [Principios de OpenGitOps](https://opengitops.dev/)
- [GitOps en GitLab](https://docs.gitlab.com/user/clusters/agent/gitops/)
- [Teoría 02 — El agente](02-el-agente.md)

[← Volver a la Semana 25](../README.md)
