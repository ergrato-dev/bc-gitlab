# El agente

> Un programa dentro del clúster que llama a GitLab y deja la línea abierta. Nadie tiene que entrar desde fuera.

## 🎯 Objetivos

- Explicar qué hacen `agentk` y KAS
- Separar los tres permisos que intervienen
- Saber qué hacía antes el agente y ya no hace

---

## 1. Qué problema resuelve

Para mirar un clúster desde un pipeline hacían falta dos cosas incómodas: su API abierta a la red y un `kubeconfig` guardado como variable. El agente quita las dos. La conexión la abre él, de dentro hacia fuera, y el pipeline usa una credencial que dura lo que el job.

---

## 2. Las dos mitades

| Pieza | Dónde está | Qué hace |
|---|---|---|
| **KAS** | Dentro de GitLab, activo por defecto en Omnibus | Recibe las conexiones y reparte las peticiones |
| **`agentk`** | Un pod en tu clúster | Llama a KAS, mantiene la conexión y ejecuta lo que le llega |

Un job habla con la API de Kubernetes en la dirección de KAS. KAS pasa la petición por el túnel, y `agentk` la hace dentro.

El agente es **Free**: registro, túnel, `ci_access` y `user_access`.

---

## 3. Tres permisos distintos

Se confunden, y cada uno contesta a una pregunta:

| Pregunta | Dónde se decide |
|---|---|
| ¿Quién puede ser el agente? | El token, guardado solo en el clúster |
| ¿Qué proyectos y personas pueden usarlo? | `ci_access` y `user_access`, en `.gitlab/agents/<nombre>/config.yaml` |
| ¿Qué puede hacer dentro? | El RBAC de Kubernetes sobre su `ServiceAccount` |

El último es el que limita el daño. Por defecto, el chart enlaza el agente a `cluster-admin`. Con `rbac.useExistingRole=view` puede leerlo casi todo, excepto los Secret.

En CE, todo el que usa el agente actúa **como el agente**. Que cada persona o cada job lleve su propia identidad (`access_as: user`, `ci_job`, `ci_user`) es **Premium**. La consecuencia en CE: dale al agente solo lo que darías a cualquiera de los proyectos autorizados.

---

## 4. Lo que el agente ya no hace

Verás tutoriales con esto en `config.yaml`:

```yaml
gitops:
  manifest_projects:
    - id: grupo/proyecto
```

Era la sincronización propia del agente. Se marcó como obsoleta en GitLab 16.2 y se retiró en la 17.0. GitLab recomienda Flux, y el agente se queda con lo suyo: el túnel, los permisos y el panel.

---

## 5. En el laboratorio, sin TLS

Tu GitLab va por HTTP, y eso se nota en dos sitios:

- El agente usa `ws://` en lugar de `wss://`.
- `kubectl` no envía credenciales por HTTP. Los jobs hablan con la API con `curl`, que obedece.

La API de Kubernetes es HTTP con JSON: `kubectl get pods` es un `GET` a `/api/v1/namespaces/…/pods`. Con TLS usarías `kubectl` y el resto sería igual.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Dejar el `cluster-admin` del chart | Un pipeline comprometido se lleva el clúster | Un rol existente, el mínimo |
| Guardar un `kubeconfig` en una variable | No caduca y viaja a cada job | `ci_access` |
| Autorizar al grupo entero en `ci_access` | Cualquier proyecto nuevo hereda el acceso | Proyecto a proyecto |
| Copiar un tutorial con `manifest_projects` | GitLab lo ignora sin avisar | Flux |

---

## 📚 Para seguir

- [Instalar el agente](https://docs.gitlab.com/user/clusters/agent/install/)
- [Usar el agente desde CI/CD](https://docs.gitlab.com/user/clusters/agent/ci_cd_workflow/)
- [Dar acceso a personas](https://docs.gitlab.com/user/clusters/agent/user_access/)
- [Pasar a Flux](https://docs.gitlab.com/user/clusters/agent/gitops/migrate_to_flux/)

[← Volver a la Semana 25](../README.md)
