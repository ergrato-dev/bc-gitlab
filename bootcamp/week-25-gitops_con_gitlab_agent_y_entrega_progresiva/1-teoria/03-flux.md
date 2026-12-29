# Flux

> Dos controladores: uno baja el repositorio y el otro hace que el clúster se le parezca.

## 🎯 Objetivos

- Seguir un commit desde `main` hasta el clúster
- Leer el estado de Flux sin creerle más de lo que dice
- Entender quién manda cuando dos controladores tocan lo mismo

---

## 1. Qué problema resuelve

Reconciliar parece un `while` con un `kubectl apply` dentro. Hasta que borras un archivo y el recurso se queda, un manifiesto roto bloquea los demás, o dos procesos se pisan un campo. Flux es ese bucle con los casos difíciles resueltos.

---

## 2. Las piezas que usas

| Recurso | Controlador | Qué hace |
|---|---|---|
| `GitRepository` | `source-controller` | Cada minuto mira si `main` ha cambiado, y guarda una copia |
| `Kustomization` | `kustomize-controller` | Construye una carpeta, la compara con el clúster y aplica la diferencia |

Flux tiene más controladores: Helm, avisos y actualización de imágenes. Instalas dos porque usas dos.

> [!NOTE]
> Hay dos cosas llamadas `Kustomization`. La de `kustomize.config.k8s.io` es el archivo que lista manifiestos. La de `kustomize.toolkit.fluxcd.io` es la orden a Flux de aplicar una carpeta.

---

## 3. Los campos que cambian el comportamiento

| Campo | Qué decide |
|---|---|
| `interval` | Cada cuánto se corrige la deriva, aunque Git no cambie |
| `prune: true` | Borrar del clúster lo que se borra de Git |
| `wait: true` | No darse por listo hasta que lo aplicado funcione |
| `suspend: true` | Parar sin desinstalar: para investigar |

---

## 4. Qué significa `Ready`

Sin `wait`, `READY True` quiere decir **aplicado**: la API aceptó los manifiestos. Los pods pueden estar cayéndose en bucle. Es fácil fiarse de ese verde, y es el motivo de que el pipeline pregunte por el `Rollout` y no por la `Kustomization`.

---

## 5. Dos dueños para un campo

Flux aplica con *server-side apply*: Kubernetes apunta quién es dueño de cada campo. Si otro controlador cambia un campo que Flux declara, Flux lo devuelve a su sitio.

Con Argo Rollouts pasa justo eso. Para separar el tráfico, añade un hash al selector de dos Services. Flux ve un selector que no es el de Git y lo quita. En el ensayo, el hash faltaba en 21 de 26 muestras.

La salida es decir quién manda:

```yaml
metadata:
  annotations:
    kustomize.toolkit.fluxcd.io/ssa: IfNotPresent
```

Flux crea ese objeto si falta y no vuelve a tocarlo. La anotación va **en el manifiesto de Git**. El coste: un cambio futuro en ese Service ya no llega solo.

---

## 6. El arranque

Flux se vigila a sí mismo desde `clusters/bootcamp/flux-system`, pero alguien tiene que aplicarlo la primera vez. `flux bootstrap gitlab` lo hace de una vez: necesita un token con permiso para escribir en `main`, y tu `main` no admite *push* de nadie. Por eso lo haces en dos pasos: MR y un `kubectl apply`.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Arreglar a mano con `kubectl edit` | Dura hasta el siguiente `interval` | Una MR, o `suspend` si es una urgencia |
| Omitir `prune` | Lo borrado en Git sigue corriendo | `prune: true` desde el primer día |
| Dar el despliegue por bueno al ver `READY` | Solo significa aplicado | Mirar el recurso que ejecuta la aplicación |
| Un token personal para que Flux lea | Puede escribir, y caduca con la persona | *Deploy token* con `read_repository` |

---

## 📚 Para seguir

- [Conceptos de Flux](https://fluxcd.io/flux/concepts/)
- [La `Kustomization` de Flux](https://fluxcd.io/flux/components/kustomize/kustomizations/)
- [Flux con GitLab](https://fluxcd.io/flux/installation/bootstrap/gitlab/)

[← Volver a la Semana 25](../README.md)
