# Rúbrica de Evaluación — Semana 22

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Condición para evaluar:** la entrega incluye `USO-IA.md` completo, según la
> [política de uso de IA](../../docs/uso-de-ia.md). Si falta, se devuelve sin nota y se puede corregir una vez. Ocultar
> el uso de IA se trata como plagio. Declararlo no baja la nota.
<!-- uso-ia:fin -->

## 📊 Distribución de Evidencias

| Tipo | Peso | Instrumento | Quién juzga |
|---|:--:|---|---|
| 🧠 Conocimiento | 30% | 10 preguntas conceptuales, 10 pts cada una | Autoevaluación |
| 💪 Desempeño | 40% | Las 4 prácticas, 10 pts cada una | La API de tu instancia y tus notas |
| 📦 Producto | 30% | La capa 22 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Tu respaldo es diario y alguien escribe en el plan "RPO: 4 horas". ¿Qué le dices, y qué diferencia hay entre el RTO y el MTTR? |
| 2 | En la Semana 23 tendrás PostgreSQL replicado. ¿Por qué no podrás dejar de respaldar? |
| 3 | Restauras, la salida es `0` y los repositorios de imágenes aparecen en la UI, pero `docker pull` no encuentra ninguna etiqueta. ¿Qué faltaba, y por qué no bastaba con poner las dos contraseñas en `gitlab.rb`? |
| 4 | Una instancia restaurada responde `200` y tiene todos los proyectos. ¿Qué dos comprobaciones te dirían que sus secretos son los equivocados? |
| 5 | Alguien propone copiar `gitlab-secrets.json` a la instancia ya restaurada y reconfigurar. ¿Por qué no basta, y cuál es el orden correcto? |
| 6 | ¿Por qué `respaldar.sh` corre en `cron` y no en un pipeline programado, si ya tienes uno? ¿Y por qué la vigilancia sí corre en el pipeline? |
| 7 | Respaldas a las 12:00 y vigilas a las 13:00. ¿Por qué un umbral de 26 horas es un error? |
| 8 | ¿Qué podría hacer una copia restaurada en la misma red que la original, y qué lo impide en `gitlab-ensayo`? |
| 9 | Has recuperado la instancia en 20 minutos y el panel de disponibilidad sigue en el 100 %. ¿Cómo puede ser, y qué harías? |
| 10 | El borrador de un postmortem dice: "Causa: error humano. Acción: tener más cuidado". Reescribe las dos líneas y explica qué fallaba. |

<details>
<summary><strong>Respuestas</strong></summary>

**1.** Que no es posible: con un respaldo cada 24 horas se pueden perder hasta 24 horas. Para 4 horas hay que respaldar al menos cada 4 o replicar. El RTO es el tiempo máximo de parada que se acepta, y se decide. El MTTR es la media de lo que se tarda de verdad, y se mide. Si el segundo supera al primero, el plan no se cumple.

**2.** La réplica copia todo, también los errores: un borrado accidental o una migración mal hecha llegan a la réplica al momento. Protege de que se rompa una máquina. El respaldo es lo único que permite volver a un estado anterior.

**3.** La base de metadatos del registry, donde viven etiquetas y manifiestos. `registry.tar.gz` solo trae las capas. Las contraseñas crean los usuarios de PostgreSQL, pero las credenciales que lee `gitlab-backup` se escriben en disco solo con `backup_role = true`. Sin ellas, la base se omite sin error. La instancia de destino necesita la misma configuración.

**4.** `gitlab-rake gitlab:doctor:secrets`, que cuenta las filas que no puede descifrar, y una llamada a la API con un token que funcionaba, que responde `401`. El código de salida, la página de entrada y los recuentos no lo detectan.

**5.** La instancia ya ha arrancado con otros secretos y ha escrito valores con ellos: al cambiarlos, esos valores pasan a ser los ilegibles. Se crea el contenedor sin arrancar, se coloca el archivo, se arranca y se restaura.

**6.** Porque un GitLab caído no ejecuta pipelines, y porque el job necesitaría el socket de Docker, que da `root` en el host. La vigilancia sí va en GitLab porque ahí están las alertas y porque no comparte averías con `cron`: cada uno nota la ausencia del otro.

**7.** Con todo bien, el último respaldo tiene 1 hora; si falla uno, tiene 25. Con 26 de umbral, un respaldo perdido no salta hasta el día siguiente, con 49. El umbral tiene que estar entre 1 y 25.

**8.** Ejecutar sus pipelines programados, llamar a los webhooks, enviar alertas y desplegar en `destino` con credenciales reales. `gitlab-ensayo` está en su propia red, donde esos nombres no se resuelven, y ningún runner apunta a él.

**9.** El SLI es un cociente entre errores y peticiones. Sin GitLab no hay peticiones que Rails cuente, así que no hay errores. Hace falta una medida que no dependa de la instancia, como una sonda externa a `/-/readiness`, y es una buena acción del postmortem.

**10.** Por ejemplo: "Desencadenante: `docker compose down -v` en la carpeta del laboratorio. Condición: el comando borra los volúmenes sin pedir confirmación, y la única copia estaba en el mismo volumen. Acción: declarar los volúmenes como `external` en el compose para que `down -v` no los borre; responsable y fecha". El borrador señalaba a una persona y pedía voluntad. Nada en el sistema habría cambiado.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — Inventario y primer respaldo](2-practicas/01-inventario-y-primer-respaldo.md) | Una fila por volumen, con las decisiones de no respaldar; el respaldo incompleto visto y corregido con `registry_database.sql.gz` dentro; `recuento.sh` funcionando; la duración anotada | 10 |
| [02 — El respaldo automático](2-practicas/02-el-respaldo-automatico.md) | El script sin secretos y la clave en el gestor; el sobre abierto al menos una vez; `cron` con registro de salida; el *deploy token* con dos *scopes*; el simulacro con alerta, incidencia y resolución | 10 |
| [03 — Restaurar en otra instancia](2-practicas/03-restaurar-en-otra-instancia.md) | La restauración con secretos ajenos comprobada con el doctor; la segunda con cero filas y recuentos iguales; los cuatro tiempos; el ensayo borrado | 10 |
| [04 — El desastre](2-practicas/04-el-desastre.md) | La red de seguridad verificada antes de borrar; la instancia recuperada con comprobaciones completas; el tiempo medido hasta el final de las comprobaciones; la incidencia con al menos cinco eventos y sus horas reales | 10 |

---

## 📦 Producto (30%)

### Verificable por API — 60 puntos

| Requisito | Comprobación | Puntos |
|---|---|:--:|
| infra/plataforma versiona el script de respaldo y el de vigilancia | `respaldo-versionado` | 4 |
| El script de respaldo falla si falta la base de metadatos del registry | `respaldo-exige-registry` | 4 |
| Un deploy token activo publica los manifiestos y no puede hacer nada mas | `token-de-respaldo-minimo` | 4 |
| Hay al menos dos manifiestos de respaldo publicados | `manifiestos-publicados` | 4 |
| El ultimo respaldo tiene menos de dos dias | `respaldo-reciente` | 4 |
| El pipeline programado de infra/plataforma vigila el respaldo | `vigilancia-en-el-pipeline` | 4 |
| El ultimo pipeline de main en infra/plataforma esta en verde | `main-de-plataforma-verde` | 3 |
| El ultimo pipeline programado de infra/plataforma esta en verde | `ultima-vigilancia-verde` | 4 |
| La alerta de respaldo viejo salto en el simulacro y se resolvio | `alerta-del-respaldo-resuelta` | 4 |
| El registry de app conserva sus etiquetas | `etiquetas-en-el-registry` | 4 |
| La incidencia del ensayo de desastre esta cerrada | `incidencia-del-desastre` | 5 |
| docs/recuperacion.md tiene inventario, objetivos y procedimiento | `plan-de-recuperacion` | 4 |
| docs/recuperacion.md registra al menos un ensayo con su tiempo medido | `ensayos-registrados` | 4 |
| Hay un postmortem en docs/postmortems | `postmortem-escrito` | 4 |
| Las acciones del postmortem son issues con responsable y fecha | `acciones-del-postmortem` | 4 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| El manual lo puede seguir otra persona | Comandos completos y en orden, tiempos por paso, dónde están el respaldo y la clave, y las correcciones que salieron del ensayo | 14 |
| RPO y RTO con fundamento | Cada uno con su porqué, coherentes con el intervalo de respaldo y con lo medido; la decisión sobre la copia externa | 8 |
| El postmortem llega a las condiciones | Desencadenante y condiciones separados, impacto en números, sin nombres de personas, con lo que funcionó | 10 |
| Las acciones cambian el sistema | Cada una se puede cerrar y habría hecho el incidente más corto, más leve o imposible | 8 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| `gitlab-secrets.json`, `.env`, la clave del sobre o el *deploy token* en un repositorio, issue o log | −30 |
| El sobre guardado sin cifrar | −20 |
| `cron` con un token personal o de administrador | −15 |
| La clave del sobre solo en la misma máquina que el respaldo | −10 |
| Los volúmenes `bc-gitlab-antes-*` sin borrar al entregar | −5 |
| Un postmortem que nombra a una persona como causa | −10 |

---

[← Volver a la Semana 22](README.md)
