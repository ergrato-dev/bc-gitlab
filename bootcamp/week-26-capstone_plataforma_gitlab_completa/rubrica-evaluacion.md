# Rúbrica de Evaluación — Semana 26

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
| 📦 Producto | 30% | La capa 26 y su defensa: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Una comprobación de la Semana 02 falla hoy. ¿Cómo decides si la arreglas? |
| 2 | ¿Por qué el auditor nocturno no usa un token de administración, si así vería más? |
| 3 | El auditor recibe un `404` al leer una regla. ¿Por qué no puede contarlo como «sin problemas»? |
| 4 | Un pipeline programado figura en verde. ¿Qué más hay que mirar, y por qué? |
| 5 | ¿Qué diferencia hay entre pasar de `0.4.0` a `0.5.0` y de `1.4.0` a `2.0.0`? |
| 6 | Publicas en el clúster el SHA de `main` y después etiquetas ese commit. ¿Qué puede salir mal si las dos imágenes están firmadas? |
| 7 | El canario rechaza la `v1.0.0`, y el tag ya existe. ¿Qué haces con él? |
| 8 | ¿Por qué el sitio se construye leyendo los repositorios, en vez de tener los documentos en uno? |
| 9 | «Tenemos alta disponibilidad: tres copias de cada repositorio». ¿Qué le falta a esa frase en tu plataforma? |
| 10 | Un equipo de cuatro personas te pide montar esto mismo. ¿Qué les preguntas antes de decir que sí? |

<details>
<summary>Respuestas</summary>

**1.** Busco qué semana posterior cambió esa decisión. Si puedo nombrarla, está superada: lo anoto y no toco nada. Si no puedo, ha caído, y la arreglo o le pongo dueño y fecha.

**2.** Porque ese token vive en un proyecto y corre solo. Quien pueda cambiar ese proyecto tendría la instancia entera. Reporter con `read_api` deja reglas fuera, y es un riesgo menor que el que evita.

**3.** GitLab contesta `404` a lo que no existe y también a parte de lo que no deja ver. Si contase como bueno, quitarle permisos al bot pondría la auditoría en verde. Es un tercer resultado y hace fallar el job.

**4.** La fecha. Si la programación se quedó sin dueño o la máquina estuvo apagada, el último resultado sigue siendo «éxito», aunque sea de hace un mes. Estado y antigüedad, siempre juntos.

**5.** En `0.x` no hay interfaz prometida: MENOR puede romper y quien la usa ya lo sabe. Desde la `1.0.0`, romper exige subir MAYOR, y ese salto avisa de que hay que cambiar algo antes de actualizar.

**6.** El pipeline del tag construye otra vez y pisa la etiqueta del SHA corto con otro digest. Unos nodos conservan la primera imagen y otros bajan la segunda: mismo nombre, dos contenidos. La firma dice que las dos salieron de mi pipeline, no que sean iguales. Se etiqueta primero.

**7.** Dejarlo. No hay release, así que nadie recibió el anuncio. Revierto en `infra/gitops`, arreglo en `main` y publico la `v1.0.1`. Mover un tag publicado hace dudar de todos los demás.

**8.** Porque un documento cambia en la misma MR que el código que describe. Con copias habría dos versiones y nadie sabría cuál manda. El sitio se reconstruye, dice de qué commit sale cada página y falla si una desaparece.

**9.** El límite: las tres copias están en el mismo disco. Cubren un proceso o un nodo que muere, no la máquina. Para eso está el respaldo, con su RPO y su RTO medidos.

**10.** Quién la mantiene y cuántas horas al mes, si los datos pueden salir de su red, qué usan de verdad de GitLab y qué pasa si está caída un día. Si solo quieren repositorio y pipelines, y nadie está de guardia, lo honrado es recomendar el servicio gestionado.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — La auditoría completa](2-practicas/01-la-auditoria-completa.md) | Las 25 semanas ejecutadas; cada ❌ con su tipo; ninguna superada «arreglada»; tokens de prácticas revocados | 10 |
| [02 — La v1.0.0](2-practicas/02-la-v1-0-0.md) | El orden: CHANGELOG, tag, canario, release; digest verificado con la clave pública | 10 |
| [03 — El auditor y el sitio](2-practicas/03-el-auditor-y-el-sitio.md) | Reglas probadas; una auditoría en rojo provocada y corregida; la portada enseña el estado malo | 10 |
| [04 — El ensayo de la defensa](2-practicas/04-el-ensayo-de-la-defensa.md) | Dos demos con plan B; un ensayo con lo que falló; la plataforma como estaba | 10 |

---

## 📦 Producto (30%)

### Verificación automática — 60 puntos

| Requisito | Check | Puntos |
|---|---|:--:|
| El informe de la auditoria esta en main de infra/plataforma | `auditoria-escrita` | 3 |
| Cada hallazgo de la auditoria esta cerrado o tiene responsable y fecha | `hallazgos-con-salida` | 4 |
| El ADR-006 dice que cubre la 1.0.0 | `promesa-escrita` | 3 |
| El CHANGELOG de la 1.0.0 esta en main | `changelog-1-0-0` | 3 |
| El tag v1.0.0 esta firmado con SSH | `tag-v1-firmado` | 4 |
| El pipeline del tag v1.0.0 ha terminado bien | `tag-v1-en-verde` | 4 |
| El pipeline del tag ha firmado la imagen | `imagen-v1-firmada` | 5 |
| La release v1.0.0 tiene notas de cambios | `release-v1-con-notas` | 3 |
| La release v1.0.0 cierra su hito | `release-v1-con-hito` | 2 |
| Las reglas del auditor tienen pruebas en verde | `capas-probadas` | 4 |
| La ultima auditoria programada ha terminado en verde | `capas-cada-noche` | 5 |
| El sitio de documentacion esta publicado | `sitio-publicado` | 4 |
| El sitio solo lo leen los miembros | `sitio-solo-miembros` | 3 |
| La defensa tiene afirmaciones, demostraciones, numeros y limites | `defensa-escrita` | 4 |
| Hay un ensayo de la defensa con fecha y duracion | `ensayo-registrado` | 3 |
| El calendario de operacion esta en main de infra/plataforma | `calendario-escrito` | 4 |
| No queda ningun token de practicas activo | `sin-tokens-de-practicas` | 2 |

Si el canario abortó la `1.0.0` o su tag no pasó, y la buena es la `1.0.1`, los checks que buscan `v1.0.0` se puntúan a mano con la misma salida de la `1.0.1`. Haber parado a tiempo no resta.

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| La defensa | Cinco afirmaciones con prueba y límite; responde sin leer; dice «no lo sé» cuando toca | 16 |
| La auditoría | Distingue los cuatro tipos; dice desde cuándo; los riesgos aceptados tienen motivo y fecha | 10 |
| Los números | Son suyos, con las condiciones en que se midieron | 6 |
| El calendario | Fechas reales; otra persona podría seguirlo | 8 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| No sabe explicar una pieza que presenta como suya | −30 |
| Un token o una clave en el sitio, un documento, un issue o un log | −30 |
| Un `checks.json` o una regla cambiados para que pasen | −30 |
| El tag `v1.0.0` borrado y vuelto a crear después de la release | −20 |
| El sitio abierto a cualquiera | −15 |
| Un hallazgo grave que se sabía y no está en el informe | −15 |

---

[← Volver a la Semana 26](README.md)
