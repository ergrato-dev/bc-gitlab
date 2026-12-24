# Qué guarda `gitlab-backup`

> Un comando, un archivo `.tar` y la palabra `done`. Lo que importa es lo que el comando no mete en el archivo, porque no siempre lo dice.

## 🎯 Objetivos

- Leer el contenido de un respaldo y saber de qué servicio sale cada pieza
- Elegir la estrategia y las opciones con un motivo
- Conseguir que las etiquetas del registry entren en el respaldo

---

## 1. Qué problema resuelve

Copiar los volúmenes con la instancia en marcha da archivos de PostgreSQL a medio escribir y repositorios que no cuadran con la base de datos. `gitlab-backup create` pide a cada servicio una exportación coherente y las junta en un solo archivo.

---

## 2. Cómo funciona

```bash
docker compose exec gitlab gitlab-backup create STRATEGY=copy
```

El resultado queda en `/var/opt/gitlab/backups/`, **dentro del mismo volumen que respalda**. Hasta que no lo sacas de ahí, no protege de perder el volumen.

El nombre lleva la fecha y la versión: `1798082607_2026_12_24_19.5.9_gitlab_backup.tar`. Todo lo anterior a `_gitlab_backup.tar` es el identificador que pide la restauración.

### 2.1 Qué hay dentro

| Pieza del `.tar` | Qué es |
|---|---|
| `backup_information.yml` | Versión de GitLab, fecha y qué se omitió |
| `db/database.sql.gz` | Usuarios, issues, merge requests, variables cifradas |
| `db/registry_database.sql.gz` | Etiquetas y manifiestos del registry. **Solo si lo configuras** (apartado 3) |
| `repositories/` | Los repositorios y las wikis, como *bundles* de Git |
| `artifacts.tar.gz`, `builds.tar.gz` | Artefactos y logs de los jobs |
| `registry.tar.gz` | Las capas de las imágenes |
| `packages.tar.gz`, `lfs.tar.gz`, `uploads.tar.gz`, `pages.tar.gz` | Paquetes, LFS, adjuntos y sitios |
| `terraform_state.tar.gz`, `ci_secure_files.tar.gz` | Estados de Terraform (Semana 24) y *secure files* (Semana 10) |

### 2.2 Opciones que usarás

| Opción | Qué hace | Cuándo |
|---|---|---|
| `STRATEGY=copy` | Copia los archivos a un temporal antes de comprimir | Con la instancia en uso: evita `file changed as we read it`. Pide espacio para la copia |
| `CRON=1` | No escribe el progreso si no hay errores | En tareas programadas |
| `SKIP=artifacts,builds` | Deja piezas fuera | Cuando ocupan mucho y se pueden rehacer. Anótalo en el inventario |
| `gitlab_rails['backup_keep_time']` | Borra los respaldos más viejos, en segundos | Siempre. El laboratorio usa 7 días (`604800`) |

`backup_keep_time` actúa **al crear** un respaldo nuevo. Si el respaldo deja de ejecutarse, no borra nada, pero tampoco hay copias recientes.

---

## 3. La base que falta: el registry

Desde GitLab 19.0, el registry guarda sus metadatos en una base de datos propia, llamada `registry`, cuando puede. Las capas de las imágenes siguen en disco. Las etiquetas (`v1.4.0`, `latest`…) y los manifiestos están en esa base.

`gitlab-backup` guarda las capas y **no guarda esa base** mientras no le des credenciales para leerla. Comprobado en 19.5.9:

| | Sin configurar | Configurado |
|---|---|---|
| Código de salida del respaldo | `0` | `0` |
| Código de salida de la restauración | `0` | `0` |
| `registry.tar.gz` | Presente | Presente |
| `db/registry_database.sql.gz` | No está | Presente |
| Etiquetas de `app` tras restaurar | **0** | 26 |

Con el respaldo incompleto, los repositorios de imágenes aparecen en la UI, los megas están en el disco, y cada `docker pull` falla. Nada avisa.

### 3.1 Cómo se configura

Son tres claves de `gitlab.rb`, y hacen falta las tres:

```ruby
gitlab_rails['backup_role'] = true
gitlab_rails['backup_registry_password'] = '<clave>'
gitlab_rails['restore_registry_password'] = '<clave>'
```

Las dos contraseñas crean en PostgreSQL los usuarios `registry_backup` y `registry_restore`. `backup_role` escribe las credenciales en `/opt/gitlab/etc/gitlab-backup/env/`, que es donde las busca el comando. **Con las contraseñas y sin `backup_role`, los usuarios existen y la base sigue sin entrar.**

En el laboratorio, el compose pone las tres si `REGISTRY_BACKUP_PASSWORD` tiene valor en `.env`.

> [!IMPORTANT]
> La instancia que restaura también las necesita. Si no, tiene el archivo delante y no carga la base del registry.

---

## 4. Lo que nunca entra

El propio comando lo avisa al terminar, en una línea fácil de ignorar:

```
Warning: Your gitlab.rb and gitlab-secrets.json files contain sensitive data
and are not included in this backup.
```

Fuera quedan `/etc/gitlab/` entero (configuración, secretos y claves de host SSH), los *blobs* del *dependency proxy*, y todo lo que no es GitLab: el runner, `destino` y tu `.env`. La teoría 03 se ocupa de ello.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Fiarse del código de salida | `0` significa "guardé lo que me pediste", no "está todo" |
| Dejar el `.tar` en `/var/opt/gitlab/backups` | Se pierde junto con el volumen |
| `SKIP=` para que quepa, sin anotarlo | Lo descubres el día de restaurar |
| `docker cp` del directorio de PostgreSQL en marcha | Copia inconsistente |

## 🎩 Truco

`tar -tf <respaldo> | grep '^db/'` cuesta un segundo y te dice si está la base del registry. El script de la práctica 02 lo comprueba en cada ejecución y falla si no la encuentra.

---

## 📚 Para seguir

- [Back up GitLab](https://docs.gitlab.com/administration/backup_restore/backup_gitlab/)
- [Container registry metadata database](https://docs.gitlab.com/administration/packages/container_registry_metadata_database/)

[← Volver a la Semana 22](../README.md)
