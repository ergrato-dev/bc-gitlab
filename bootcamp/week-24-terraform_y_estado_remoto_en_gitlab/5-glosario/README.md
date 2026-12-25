# 📖 Glosario — Semana 24

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## A

**Adoptar** (*import*) — Decir a Terraform que un recurso existente es suyo, sin recrearlo.

**Archivo de bloqueo** (`.terraform.lock.hcl`) — Versiones y huellas de los *providers* descargados. Se versiona.

## B

**Bloqueo del estado** (*state lock*, **Free**) — Marca que impide que dos escrituras coincidan. Si queda huérfano, se quita con `force-unlock`.

## C

**Cuenta de servicio** (*service account*, **Free**) — Usuario sin contraseña que solo actúa con tokens. Para automatismos.

## D

**Declarativo** — Describir el resultado y dejar que la herramienta calcule los pasos.

**Deriva** (*drift*) — Diferencia entre lo declarado y lo que existe.

## E

**Estado de Terraform** (*state*, **Free**) — La relación entre los nombres del código y los objetos reales, con sus valores. Puede contener secretos.

## H

**HCL** — El lenguaje de los archivos `.tf`, común a Terraform y OpenTofu.

## I

**Idempotencia** — Que repetir una operación deje el mismo resultado que hacerla una vez.

**Infraestructura como código** (*infrastructure as code*, IaC) — La configuración escrita en archivos versionados, revisados y aplicados por una herramienta.

## M

**Módulo** (*module*) — Conjunto de recursos con entradas y salidas, para repetir una forma sin copiarla.

## O

**OpenTofu** — Bifurcación de Terraform con licencia libre. Mismas órdenes y mismo lenguaje.

## P

**Plan** — Lista de cambios que Terraform haría. En JSON, una política puede leerlo.

**Provider** — Complemento que traduce los recursos a la API de un servicio.

## R

**Reemplazo** (*replace*) — Borrar y volver a crear un recurso porque un campo no se puede cambiar. En un proyecto, pierde su contenido.

---

[← Volver a la Semana 24](../README.md)
