# El respaldo automático y quién lo vigila

> Un respaldo manual se hace hasta que un día no se hace. Uno automático falla en silencio. Por eso son dos piezas: la que respalda y la que comprueba que se respaldó.

## 🎯 Objetivos

- Decidir dónde corre el respaldo y dónde su vigilancia
- Diseñar un manifiesto que permita vigilar sin mover los datos
- Elegir un umbral que detecte una sola noche perdida

---

## 1. Qué problema resuelve

Lo primero que se te ocurre es un pipeline programado: ya tienes uno en `infra/plataforma`. Tiene un defecto de fondo. Si GitLab está caído, no hay pipelines. Además, para respaldar, el job necesitaría el socket de Docker del host, que equivale a darle `root` en tu máquina.

---

## 2. Dos piezas en dos sitios

| Pieza | Dónde corre | Por qué ahí |
|---|---|---|
| `respaldar.sh` | `cron` de la máquina | Tiene acceso a Docker y no depende de GitLab |
| `vigilar-respaldo` | Pipeline programado de `infra/plataforma` | Tiene alertas e incidencias, y no comparte averías con `cron` |

Cada una detecta el fallo de la otra. Si `cron` se para, el pipeline ve un manifiesto viejo. Si GitLab se para, `cron` termina con error al publicar el manifiesto, pero **el respaldo ya está hecho en disco**: publicar es el último paso.

### 2.1 El manifiesto

El pipeline no necesita los 400 MB de datos. Le basta un JSON pequeño, publicado como paquete genérico (Semana 13):

```json
{
  "id": "1798081077_2026_12_24_19.5.9",
  "creado": "2026-12-24T02:58:18Z",
  "version": "19.5.9",
  "segundos": 47,
  "bytes": 390543360,
  "sha256": { "datos": "3f8d…", "sobre": "e263…" }
}
```

Lleva las sumas SHA-256, así que también sirve para saber si el archivo que vas a restaurar es el que se creó.

### 2.2 Permisos mínimos

El script publica con un **deploy token** (Free) con `read_package_registry` y `write_package_registry`. Si se filtra, quien lo tenga puede subir paquetes a un proyecto, nada más. Un token personal de administrador en un `cron` podría hacer de todo.

El job de vigilancia usa su `CI_JOB_TOKEN`, que ya puede leer los paquetes de su propio proyecto.

---

## 3. Qué comprueba cada uno

**El script**, antes de dar el respaldo por bueno:

- Que el `.tar` contiene la base de datos, la base del registry, los repositorios y las imágenes
- Que no hay otro respaldo en marcha (`flock`)
- Que un fallo a medias no deja un directorio que parezca completo: trabaja en `.en-curso.*` y renombra al final

**La vigilancia**, una hora después:

- Que existe un manifiesto
- Que el último tiene menos de 24 horas
- Que no pesa menos de la mitad que el anterior, señal de que algo dejó de entrar

### 3.1 El umbral

Respaldo a las 12:00 y vigilancia a las 13:00. Con todo bien, el último manifiesto tiene 1 hora. Si falla una noche, tiene 25. Con un umbral "holgado" de 26 horas, esa noche perdida pasaría inadvertida hasta el día siguiente. **El umbral tiene que caer entre las dos cifras**: 24 horas funciona.

### 3.2 Por qué el job falla además de avisar

El escaneo de los SBOM (Semana 21) termina en verde aunque encuentre CVE: encontrarlas es su trabajo. Aquí no. Sin respaldo, la plataforma está en riesgo y el pipeline debe verse en rojo. La alerta usa la misma integración HTTP, con otra huella (`respaldo-instancia`), porque Free solo permite una integración HTTP por proyecto.

---

## 4. Retención

| Dónde | Cuánto | Quién borra |
|---|---|---|
| `/var/opt/gitlab/backups` | 7 días | `backup_keep_time` |
| `RESPALDO_DIR` | 7 respaldos | El script, con `RESPALDO_CONSERVAR` |
| Manifiestos en GitLab | Sin límite | Nadie: ocupan 300 bytes |

Una copia corrupta detectada a los diez días ya no tiene vuelta con siete respaldos. En producción se añade una capa semanal y otra mensual. En el laboratorio, siete bastan.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Respaldar desde un pipeline de la misma instancia | Cuando más lo necesitas, no corre |
| `cron` que manda la salida a `/dev/null` | El fallo no llega a nadie |
| Vigilar que "el job terminó" | Un respaldo vacío también termina |
| Montar el socket de Docker en el runner para esto | `root` en el host para cualquier pipeline |

## 🎩 Truco

`flock -n` sobre un archivo evita dos respaldos a la vez sin escribir un PID ni limpiarlo: el cerrojo se suelta solo cuando muere el proceso.

---

## 📚 Para seguir

- [Generic packages](https://docs.gitlab.com/user/packages/generic_packages/)
- [Deploy tokens](https://docs.gitlab.com/user/project/deploy_tokens/)

[← Volver a la Semana 22](../README.md)
