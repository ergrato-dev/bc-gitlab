# Restaurar

> Restaurar no es deshacer. Es construir una instancia vacía, de la misma versión, y volcar dentro los datos en un orden concreto. El orden es casi todo.

## 🎯 Objetivos

- Seguir el orden correcto y explicar por qué cada paso va donde va
- Comprobar una restauración más allá del `200`
- Aislar una copia restaurada para que no actúe como si fuera la original

---

## 1. Qué problema resuelve

`gitlab-backup restore` es un solo comando, y casi todo lo que sale mal ocurre fuera de él: versión distinta, secretos puestos tarde, registry apagado o servicios escribiendo mientras se carga la base.

---

## 2. Las condiciones

| Condición | Si no se cumple |
|---|---|
| Misma versión y edición (`19.5.9` CE) | El comando se niega a restaurar |
| `gitlab-secrets.json` colocado antes del primer arranque | Filas cifradas ilegibles (teoría 03) |
| Registry activo en el destino | Se salta las imágenes sin avisar |
| `backup_role` y sus claves en el destino | Las etiquetas del registry no vuelven (teoría 02) |
| Puma y Sidekiq parados | Escriben sobre una base que se está reemplazando |

La primera explica por qué el identificador del respaldo lleva la versión, y por qué la imagen se fija con el número completo: con `latest` no sabrías qué arrancar.

---

## 3. El orden

1. **Crear el contenedor sin arrancarlo**: `docker compose create gitlab`. Los volúmenes nacen vacíos.
2. **Colocar `/etc/gitlab`** desde el sobre: `docker cp - gitlab:/etc < etc-gitlab.tar`.
3. **Arrancar y esperar** a la línea `gitlab Reconfigured!` del log. El estado `healthy` puede llegar medio minuto antes, con la configuración aún aplicándose.
4. **Copiar el `.tar`** a `/var/opt/gitlab/backups/`, con el nombre original y propiedad de `git`.
5. **Parar Puma y Sidekiq.** PostgreSQL, Redis y Gitaly siguen: hacen falta.
6. **Restaurar**: `gitlab-backup restore BACKUP=<id> force=yes`.
7. **Arrancar todo**: `gitlab-ctl start`.
8. **Comprobar** (apartado 4).

`force=yes` responde por ti a las confirmaciones. La primera es que se van a borrar todas las tablas.

> [!WARNING]
> `gitlab-backup restore` **borra** la base de datos de la instancia donde se ejecuta. Antes de lanzarlo, lee dos veces el nombre del contenedor.

### 3.1 Errores que no lo son

Durante la carga verás varias líneas así:

```
ERROR:  must be owner of extension pg_trgm
```

El usuario de la base no es dueño de las extensiones, que ya están creadas. Es inocuo, y el comando termina con `0`.

---

## 4. Comprobar de verdad

Cuatro preguntas, de menos a más profunda:

| Pregunta | Comando |
|---|---|
| ¿Responde? | `curl -sf http://localhost:8888/-/readiness` |
| ¿Está todo? | Los recuentos frente a la línea base guardada **antes** |
| ¿Se puede leer lo cifrado? | `gitlab-rake gitlab:doctor:secrets` |
| ¿Están bien los archivos? | `gitlab-rake gitlab:git:fsck`, `gitlab:artifacts:check`, `gitlab:lfs:check`, `gitlab:uploads:check` |

Y una quinta, la que importa a la gente: ¿se puede trabajar? Un `git push`, un pipeline y un `docker pull`.

La línea base se guarda con la instancia sana. Después del desastre no hay con qué comparar.

---

## 5. La copia que actúa

Una instancia restaurada en otro sitio se cree la original. Tiene sus pipelines programados, sus webhooks, sus integraciones y sus credenciales de despliegue, y al arrancar Sidekiq los pone en marcha. Un ensayo descuidado puede desplegar en producción o duplicar avisos.

Dos barreras:

- **Red.** `gitlab-ensayo` tiene su propia red en el compose. No resuelve `destino`, `alertmanager` ni `gitlab`.
- **Runners.** Los tuyos apuntan a `gitlab:8888`. La copia los tiene en su lista, pero ninguno le pide trabajo, y sus pipelines se quedan en `pending`.

En producción, donde los webhooks salen a internet, se corta la salida de red del ensayo.

---

## 6. Lo que no vuelve

- Lo ocurrido después del respaldo: tu RPO hecho visible
- Los trabajos en cola de Sidekiq, que viven en Redis
- Los logs de `/var/log/gitlab`
- Los `git push` posteriores, aunque siguen en el clon de quien los hizo: basta repetirlos

El último punto confunde. Quien empujó por la tarde ve su rama local por delante de un servidor que "olvidó" sus commits. Hay que avisar al equipo de la hora a la que ha vuelto la instancia.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Restaurar sobre la instancia dañada para "ver si va" | Destruye la evidencia y lo que quedara |
| Restaurar y actualizar en el mismo paso | Si falla, no sabes cuál de los dos fue |
| Copiar los secretos cuando el doctor se queja | Llegan tarde: hay que empezar de nuevo |

---

## 📚 Para seguir

- [Restore GitLab](https://docs.gitlab.com/administration/backup_restore/restore_gitlab/)
- [Integrity check Rake task](https://docs.gitlab.com/administration/raketasks/check/)

[← Volver a la Semana 22](../README.md)
