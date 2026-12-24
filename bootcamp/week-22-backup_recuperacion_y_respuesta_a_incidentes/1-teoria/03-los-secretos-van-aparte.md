# Los secretos van aparte

> GitLab separa a propósito los datos cifrados de la clave que los abre. Es una buena decisión de seguridad que se convierte en un problema el día que restauras y solo guardaste una de las dos partes.

## 🎯 Objetivos

- Explicar qué cifra `gitlab-secrets.json` y qué se rompe sin él
- Guardar los secretos cifrados y lejos de los datos
- Detectar con `gitlab:doctor:secrets` una restauración que solo parece buena

---

## 1. Qué problema resuelve

La base de datos lleva cifradas las variables de CI/CD, los tokens de los runners, los secretos de 2FA, los tokens de las integraciones y las claves de los webhooks. La clave está en `/etc/gitlab/gitlab-secrets.json`, fuera de la base y fuera del respaldo.

Así, quien robe solo el `.tar` no puede leer tus variables. Y quien restaure solo el `.tar`, tampoco.

---

## 2. Qué pasa con los secretos equivocados

Una instancia nueva genera sus propios secretos en el primer arranque. Si restauras encima sin cambiarlos, el resultado engaña:

| Lo que miras | Lo que ves |
|---|---|
| Código de salida de la restauración | `0` |
| Página de entrada | `200` |
| Recuento de proyectos, issues y merge requests | Correcto |
| La API con tu token de siempre | `401 Unauthorized` |
| `gitlab-rake gitlab:doctor:secrets` | Decenas de filas que no se descifran |

En el laboratorio salieron **41 filas** ilegibles, 17 de ellas variables de CI/CD. Los tokens tampoco sirven, porque GitLab calcula su huella con una de esas claves. Lo demás falla a destiempo: un pipeline sin sus variables, un runner que no autentica, alguien que no pasa el 2FA.

### 2.1 El orden importa

Poner los secretos buenos **después** no lo arregla del todo. GitLab ya ha arrancado con los otros y ha escrito valores nuevos con ellos. En la prueba, al corregirlo tarde quedaron 8 usuarios con filas rotas.

La regla: **`gitlab-secrets.json` se coloca antes del primer arranque**. Con Docker, eso significa crear el contenedor sin arrancarlo, copiar el archivo y arrancar después (teoría 05).

---

## 3. El sobre

Llamamos *sobre* al archivo cifrado con todo lo que `gitlab-backup` deja fuera:

| Contenido | De dónde sale | Para qué |
|---|---|---|
| `etc-gitlab.tar` | `/etc/gitlab` | Secretos, configuración y claves de host SSH |
| `etc-gitlab-runner.tar` | `/etc/gitlab-runner` | `config.toml` con el token del runner |
| `destino-claves.tar`, `destino-ssh.tar` | El contenedor `destino` | Claves de host y `authorized_keys` del despliegue |
| `env` | El `.env` del laboratorio | En Docker, la configuración real de GitLab está en el compose y aquí |
| `credenciales/` | `monitoring/credenciales` | El token de Alertmanager (Semana 21) |

Las claves de host SSH merecen una mención. Sin ellas GitLab genera otras, y cada persona del equipo recibe `REMOTE HOST IDENTIFICATION HAS CHANGED` en su siguiente `git push`. Acostumbrar a la gente a saltarse ese aviso sale caro.

### 3.1 Cifrado simétrico con GPG

```bash
tar -C sobre -cf - . | gpg --batch --pinentry-mode loopback \
  --symmetric --cipher-algo AES256 --passphrase-file "$RESPALDO_CLAVE" -o sobre.tar.gpg
```

`--passphrase-file` evita que la clave aparezca en la lista de procesos o en el historial. El archivo se protege con `chmod 600`.

### 3.2 ¿Y la clave del sobre?

Es el último eslabón, y no puede estar solo en la máquina que se puede perder. Guárdala en tu gestor de contraseñas. Si la única copia está junto al sobre, o la pierdes con él o no protege de nada.

> [!WARNING]
> No la guardes en una variable de CI/CD ni en la wiki de tu instancia. El día que la necesites, esa instancia no existe.

---

## 4. `gitlab:doctor:secrets`

```bash
docker compose exec gitlab gitlab-rake gitlab:doctor:secrets
```

Recorre los modelos con campos cifrados, intenta descifrar cada fila y cuenta los fallos. La línea que buscas es la última:

```
Total: 0 row(s) affected
```

Con `VERBOSE=1` dice qué filas fallan. Es la comprobación que separa "la web responde" de "la plataforma funciona", y tiene que estar en tu procedimiento.

### 4.1 Si los secretos se han perdido de verdad

No hay forma de recuperar lo cifrado. Se conservan repositorios, issues y merge requests, y toca volver a crear variables, tokens de runner, integraciones y 2FA. La documentación oficial da los pasos para vaciar esas columnas. El inventario de `docs/secretos.md` (Semana 10) es lo que te diría qué recrear.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Subir `gitlab-secrets.json` a un repositorio privado | Está en claro para cualquiera con acceso, y dentro de lo que se puede perder |
| Guardar datos y secretos juntos sin cifrar | Quien se lleva uno se lleva los dos |
| Restaurar y dar por bueno el `200` | Los secretos rotos no se ven en la página de entrada |

---

## 📚 Para seguir

- [Storing configuration files](https://docs.gitlab.com/administration/backup_restore/backup_gitlab/#storing-configuration-files)
- [Troubleshooting backups](https://docs.gitlab.com/administration/backup_restore/troubleshooting_backup_gitlab/)

[← Volver a la Semana 22](../README.md)
