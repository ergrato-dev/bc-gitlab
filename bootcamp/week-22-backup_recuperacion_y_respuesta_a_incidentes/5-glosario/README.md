# 📖 Glosario — Semana 22

Términos que aparecen esta semana. El nombre real de la feature va en inglés entre paréntesis, y el **tier** cuando aplica.

El glosario acumulado de toda la plataforma está en [glosario-global](../../../docs/glosario-global.md).

---

## B

**`backup_keep_time`** — Opción de `gitlab.rb` con los segundos que se conservan los respaldos. Los viejos se borran al crear uno nuevo.

**`backup_role`** — Opción de `gitlab.rb` que escribe en disco las credenciales con las que `gitlab-backup` lee la base del registry. Sin ella, esa base queda fuera sin avisar.

**Base de metadatos del registry** (*container registry metadata database*, **Free**) — Base de datos de PostgreSQL con las etiquetas y manifiestos de las imágenes. Las capas están en disco, aparte.

## C

**Condición de aborto** — Límite decidido antes de un ensayo a partir del cual se abandona y se vuelve a la red de seguridad.

**Condiciones** — En un postmortem, lo que llevaba tiempo ahí y permitió que el desencadenante hiciera daño.

## D

**Deploy token** (**Free**) — Credencial de un proyecto o grupo con *scopes* limitados y sin usuario detrás. Publica los manifiestos del respaldo.

**Desencadenante** — El hecho concreto que inició el incidente.

## E

**Ensayo de desastre** (*DR drill*) — Ejecutar el plan de recuperación sin que haya una emergencia. Puede ser de mesa, en paralelo o real.

## G

**Geo** (**Premium**) — Réplica de una instancia en otro sitio. El bootcamp usa un respaldo frío.

**`gitlab-backup`** (**Free**) — Comando que exporta datos, repositorios y archivos a un único `.tar`, y los restaura.

**`gitlab:doctor:secrets`** — Tarea que intenta descifrar cada valor cifrado de la base y cuenta los que no puede.

**`gitlab-secrets.json`** — Archivo de `/etc/gitlab` con las claves que cifran la base de datos. No entra en el respaldo.

## I

**Incidencia** (*incident*, **Free**) — Tipo de elemento de trabajo para una interrupción del servicio, con severidad y línea de tiempo.

## L

**Línea base** — Recuento hecho con la instancia sana, guardado fuera de ella, contra el que se compara una restauración.

**Línea de tiempo** (*timeline events*, **Free**) — Eventos de una incidencia con la hora a la que ocurrieron, que puede ser anterior a la de escritura.

## M

**Maintenance mode** (**Premium**) — Modo de solo lectura de la instancia.

**Manifiesto** — JSON con la fecha, el tamaño y las sumas de un respaldo. Permite vigilarlo sin mover los datos.

**Mitigar** — Detener el daño, aunque no se conozca la causa. Va antes que resolver.

**MTTR** (*mean time to recovery*) — Media del tiempo de recuperación medido.

## P

**Postmortem** — Documento posterior a un incidente: impacto, línea de tiempo, causa y acciones. Sin culpables.

## R

**Red de seguridad** — Copia de los volúmenes hecha antes de un ensayo real. Usarla significa que el ensayo ha fallado.

**Regla 3-2-1** — Tres copias, en dos soportes, una fuera del sitio.

**RPO** (*recovery point objective*) — Cuánto trabajo se acepta perder. No puede ser menor que el intervalo entre respaldos.

**RTO** (*recovery time objective*) — Cuánto se acepta estar parado.

## S

**Severidad** — Gravedad de un incidente según su impacto, no según lo difícil que sea arreglarlo.

**Sobre** — En este bootcamp, el archivo cifrado con lo que `gitlab-backup` deja fuera: `/etc/gitlab`, el runner, `destino` y `.env`.

**`STRATEGY=copy`** — Opción de `gitlab-backup` que copia los archivos antes de comprimirlos, para respaldar con la instancia en uso.

## T

**Testigo** — Cambio hecho a propósito después del último respaldo. Su ausencia tras restaurar hace visible el RPO.

---

[← Volver a la Semana 22](../README.md)
