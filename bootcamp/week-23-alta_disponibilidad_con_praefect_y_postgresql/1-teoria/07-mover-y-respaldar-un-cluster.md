# Mover y respaldar un cluster

> Cambiar de sitio los repositorios es fácil. Lo que se olvida es todo lo que daba por hecho que vivían en el sitio de antes.

## 🎯 Objetivos

- Mover repositorios entre almacenamientos con la API y saber qué nota el usuario
- Enumerar lo que hay que revisar después: hooks, respaldo y recuperación
- Restaurar un respaldo hecho con el cluster en marcha

---

## 1. Qué problema resuelve

El cluster recién montado está vacío. Tus proyectos siguen en `default`, y registrar un almacenamiento nuevo no mueve nada.

---

## 2. Cómo se mueve un repositorio

```bash
glab api --method POST "projects/$P/repository_storage_moves" -f destination_storage_name=cluster
```

1. GitLab pone el proyecto en **solo lectura**.
2. El destino copia el repositorio desde el origen, con sus hooks.
3. Se comparan las sumas de las dos copias.
4. GitLab apunta el proyecto al destino y lo vuelve a abrir.
5. Se borra la copia de origen.

| Estado | Qué significa |
|---|---|
| `scheduled`, `started` | En curso; un `push` se rechaza |
| `finished` | Terminado |
| `failed` | No se ha movido. Sigue en el origen, y `error_message` dice por qué |
| `cleanup failed` | Se ha movido, y la copia vieja sigue ocupando disco |

Los endpoints son **Free** y de administrador. Hay uno por proyecto y otro para un almacenamiento entero (`POST /project_repository_storage_moves`). Los *snippets* tienen el suyo. Los de grupo mueven wikis de grupo, que son **Premium**: en CE no hay nada que mover.

En la UI solo se cambia el **peso** de cada almacenamiento, que decide dónde nacen los proyectos nuevos. El movimiento es solo por API.

### 2.1 Por qué `default` tiene que escuchar por TCP

El paso 2 lo hace el **nodo de destino**, que se conecta al de origen. Con la instalación por defecto, el Gitaly de GitLab escucha en un socket Unix, un archivo dentro de su contenedor que `gitaly-1` no puede abrir. Por eso el compose lo pasa a `tcp://gitlab:8075`, con token.

---

## 3. Los hooks

El movimiento copia los hooks del repositorio a los tres nodos. A partir de ahí cambia cómo se mantienen:

| | Antes | Con el cluster |
|---|---|---|
| Dónde se ejecuta `gitaly hooks set` | En `gitlab`, una vez | En **cada** `gitaly-N` |
| `--storage` | `default` | `gitaly-N` |
| `--repository` | La ruta `@hashed/…` | La *replica path*, `@cluster/…` |

Con la ruta `@hashed` el comando responde `repository not found`. Y si actualizas dos nodos de tres, la política de `main` depende de qué nodo te toque.

---

## 4. El respaldo

`gitlab-backup create` funciona igual: pide los repositorios a través de Praefect y los guarda una vez, no tres. `respaldar.sh` no cambia.

Lo que no sirve es copiar el volumen de un nodo. GitLab **no admite instantáneas** de un Gitaly Cluster: al restaurar un solo disco, la base de Praefect y ese disco cuentan historias distintas.

Tampoco hace falta respaldar `praefect_production`. Al restaurar, los repositorios se crean de nuevo a través de Praefect, que rehace sus metadatos.

---

## 5. La recuperación sí cambia

El respaldo recuerda en qué almacenamiento vivía cada proyecto. La instancia de destino tiene que tener **los mismos nombres**. Esto es lo que ocurre si no, probado con el respaldo del laboratorio en un `gitlab-ensayo` sin `cluster`:

| Lo que miras | Lo que dice |
|---|---|
| Código de salida de la restauración | `0` |
| `/-/readiness` | `200` |
| La API de cualquier proyecto | **`500`** |
| Espacio ocupado por los repositorios | **16 KB** |

La base volvió con trece proyectos que dicen vivir en `cluster`, y nadie sabe qué es eso. El código no ha vuelto. Es la lección de la Semana 22: la salida `0` no es una comprobación.

| Dónde restauras | Qué necesitas |
|---|---|
| En la instancia de verdad | El perfil `ha` levantado **antes** de restaurar, y `HA_ENABLED=true` |
| En `gitlab-ensayo` | `ENSAYO_CLUSTER=true`: crea un almacenamiento con ese nombre en un único Gitaly |

El segundo caso enseña que el almacenamiento es solo un nombre. No hacen falta tres nodos para ensayar, ni para volver en una emergencia: basta con algo que se llame `cluster`.

Las claves `HA_*` están en `.env`, que ya va en el sobre cifrado de la Semana 22.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Mover todo de golpe sin probar uno | Un fallo de red deja decenas de `failed` | Uno, comprobarlo, y el resto |
| Quitar `default` de la configuración al terminar | Es la vuelta atrás, y lo que falte por mover deja de responder | Dejarlo con peso 0 |
| Cambiar la arquitectura y no el manual de recuperación | El próximo desastre se restaura en vacío | Actualizar `docs/recuperacion.md` en la misma merge request |

---

## 📚 Para seguir

- [Moving repositories](https://docs.gitlab.com/administration/operations/moving_repositories/)
- [Project repository storage moves API](https://docs.gitlab.com/api/project_repository_storage_moves/)
- [Restore GitLab — prerequisites](https://docs.gitlab.com/administration/backup_restore/restore_gitlab/)

[← Volver a la Semana 23](../README.md)
