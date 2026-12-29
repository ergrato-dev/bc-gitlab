# Lo que no va en Git

> «Todo está en Git» es una buena meta y una mala descripción. Quedan fuera unas pocas cosas, y conviene tenerlas en una lista.

## 🎯 Objetivos

- Decidir qué queda fuera del repositorio y por qué
- Repartir credenciales de solo lectura
- Poner una puerta delante de lo que sí entra

---

## 1. Qué problema resuelve

Si el repositorio manda en el clúster, dos cosas pasan a importar mucho: que no contenga secretos, y que no entre en él cualquier cosa. La primera es una lista; la segunda, una política.

---

## 2. Un Secret de Kubernetes no está cifrado

El campo `data` va en base64, que es una forma de escribir, no de proteger. Un `Secret` en Git es un secreto publicado, en el historial de cada clon.

| Opción | Qué supone |
|---|---|
| Crearlo a mano, fuera de Git | Lo más simple. Hay que apuntar cómo se repone. Es lo que haces aquí |
| SOPS, que Flux sabe descifrar | El secreto va cifrado en Git, y la clave queda en el clúster |
| Un gestor externo, con un operador que lo trae | Lo habitual en empresas. Una pieza más que operar |

Con tres secretos en un laboratorio, la primera basta si el README dice dónde están y cómo se reponen.

---

## 3. Tres credenciales, tres lecturas

| Quién | Para qué | Alcance |
|---|---|---|
| Flux | Leer `infra/gitops` | *Deploy token*, `read_repository` |
| Los nodos | Bajar la imagen de `app` | *Deploy token*, `read_registry` |
| El agente | Hablar con GitLab | Token del agente |

Ninguna escribe. Quien entre en el clúster podrá leer un repositorio y una imagen, y no podrá cambiar el código ni publicar. Compáralo con un token personal con `api`.

---

## 4. El huevo y la gallina

| Pieza | Por qué no se instala sola |
|---|---|
| Flux | Nadie aplica el primer manifiesto |
| Los tres secretos | No pueden estar donde Flux los leería |
| El agente | Su token se crea en GitLab |

Es la misma pregunta de la Semana 24: ¿qué haces si solo te queda el repositorio? Aquí la respuesta cabe en una tabla del README, y es corta a propósito.

---

## 5. La puerta

Con *pull*, lo que llega a `main` llega al clúster. La revisión es la última barrera, y una persona cansada aprueba un `:latest`. Conftest, que ya usas desde la Semana 20, lee los manifiestos antes:

```rego
deny contains "un Deployment en apps/ se salta el canario: usa Rollout" if input.kind == "Deployment"
```

Las reglas útiles protegen lo que has construido. Un canario que se puede esquivar cambiando una palabra no protege a nadie.

La política actúa en el pipeline. Quien tenga `kubectl` con permisos puede saltársela, y Flux solo corrige lo que está en Git. Para impedirlo en el propio clúster existen los controladores de admisión, como Kyverno; esta semana no lo instalas.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Un `Secret` en base64 dentro de Git | Cualquiera con lectura lo tiene | Fuera de Git, o cifrado con SOPS |
| Un único token para todo | Una fuga abre las tres puertas | Uno por uso, solo lectura |
| No apuntar lo que falta en Git | Lo descubres al reconstruir | Tabla «Qué no está en Git» |

---

## 📚 Para seguir

- [*Deploy tokens*](https://docs.gitlab.com/user/project/deploy_tokens/)
- [Secretos en Flux con SOPS](https://fluxcd.io/flux/guides/mozilla-sops/)
- [Buenas prácticas con Secret](https://kubernetes.io/docs/concepts/security/secrets-good-practices/)

[← Volver a la Semana 25](../README.md)
