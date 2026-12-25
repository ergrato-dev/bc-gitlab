# Escribir en tres sitios

> La promesa del cluster es que un `push` que ha terminado bien está en más de un disco. Se cumple porque los nodos votan antes de confirmarlo.

## 🎯 Objetivos

- Seguir una escritura desde el `git push` hasta los tres discos
- Distinguir una escritura rechazada de una perdida
- Saber qué ocurre con un nodo que no participa

---

## 1. Qué problema resuelve

La forma sencilla de replicar es escribir en el primario, contestar "hecho" y copiar después a los demás. Si el primario muere entre la respuesta y la copia, el usuario tiene un `push` confirmado que ya no existe. Es la peor clase de fallo, porque nadie lo busca.

---

## 2. La transacción

![Una escritura con votos](../0-assets/02-una-escritura-con-votos.svg)

1. GitLab pide la escritura a Praefect.
2. Praefect la manda **a la vez** al primario y a las copias sanas y al día.
3. Cada nodo prepara el cambio, sin publicarlo, y envía un **voto**: un resumen de lo que va a escribir.
4. Si hay acuerdo suficiente, Praefect les dice que confirmen. Si no, que descarten.
5. Praefect sube la **generación** de los nodos que han confirmado y contesta a GitLab.

El usuario ve `push` terminado en el paso 5, no antes. GitLab llama a esto **consistencia fuerte** (*strong consistency*).

El voto es un resumen del cambio, no un "sí". Si un nodo tuviera otro contenido, su resumen no coincidiría, y ese nodo quedaría fuera de la mayoría.

### 2.1 Rechazado no es perdido

| Lo que ve el usuario | Dónde está el commit | Qué hace |
|---|---|---|
| `push` terminado | En las copias que confirmaron | Nada |
| `the remote end hung up unexpectedly` | En su clon, seguro | Repetir el `push` |

Durante una conmutación verás la segunda fila. Es una molestia, no una pérdida. Git ayuda: el siguiente `push` que funcione se lleva todos los commits pendientes.

Eso vale para quien tiene un clon. Una edición desde la Web IDE o una fusión que falla en ese momento devuelve un error, y hay que volver a pulsar el botón.

---

## 3. El nodo que no está

"A las copias sanas y al día" tiene una consecuencia que sorprende: **si un nodo está caído, no vota ni bloquea**. La escritura sigue con los que quedan.

Con dos nodos caídos de tres, el cluster **sigue aceptando escrituras** en el único que queda, si está al día. No exige mayoría de los nodos configurados, a diferencia de etcd o de Consul.

| Nodos sanos y al día | Lecturas | Escrituras | Copias de lo que escribes |
|:--:|:--:|:--:|:--:|
| 3 | Sí | Sí | 3 |
| 2 | Sí | Sí | 2 |
| 1 | Sí | Sí | **1** |
| 0 | No | No | — |

La tercera fila es cómoda y peligrosa. El servicio parece normal y tus commits nuevos están en un solo disco. Por eso hay que vigilar los nodos aunque nadie se queje.

A un nodo que vuelve atrasado no se le pide que vote. Primero se pone al día con una copia asíncrona (teoría 04), y hasta entonces no cuenta.

---

## 4. Las lecturas

Praefect reparte las lecturas entre los nodos sanos y al día (*distributed reads*). Es un beneficio que se nota sin que falle nada: clonar mucho desde CI se divide entre tres discos.

Para saber qué copias están al día, Praefect tendría que preguntar a PostgreSQL en cada lectura. Lo evita con una caché en memoria que PostgreSQL invalida por `LISTEN`/`NOTIFY`. Es el motivo de que Praefect use dos conexiones distintas a la base (teoría 06).

---

## 5. Cómo se comprueba

```bash
docker exec praefect curl -s localhost:9652/metrics | grep -E '^gitaly_praefect_(transactions_total|read_distribution)'
```

`transactions_total` cuenta las transacciones por resultado; `read_distribution`, las lecturas por nodo. Las puede leer el Prometheus de la Semana 21.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Nodos con latencia alta entre sí | Cada escritura espera al más lento | Mismo centro de datos: GitLab pide menos de 1 s, y mejor unos pocos milisegundos |
| Creer que con un nodo vivo "todo va bien" | Escribes con una sola copia | Vigilar `dataloss -partially-unavailable` |
| Reintentar sin mirar un `push` fallido de un script | Un fallo permanente se convierte en un bucle | Reintentos contados y con espera |

---

## 📚 Para seguir

- [Strong consistency](https://docs.gitlab.com/administration/gitaly/praefect/#strong-consistency)
- [Monitoring Gitaly Cluster](https://docs.gitlab.com/administration/gitaly/praefect/monitoring/)

[← Volver a la Semana 23](../README.md)
