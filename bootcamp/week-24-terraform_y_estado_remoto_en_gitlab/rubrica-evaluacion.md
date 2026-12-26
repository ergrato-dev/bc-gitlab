# Rúbrica de Evaluación — Semana 24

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
| 📦 Producto | 30% | La capa 24 de tu plataforma: 60 pts por API + 40 pts de calidad | Mixto |

**Criterio de aprobación: mínimo 70% en cada evidencia**, no en el promedio.

---

## 🧠 Conocimiento (30%)

| # | Pregunta |
|:--:|---|
| 1 | Tienes un script que crea un proyecto y un `.tf` que lo declara. ¿Qué ocurre al ejecutar cada uno por segunda vez, y al día siguiente de que alguien cambie su visibilidad? |
| 2 | El plan dice `1 to add, 1 to destroy` y tú solo has cambiado un campo. ¿Qué está pasando, y por qué importa si es un proyecto? |
| 3 | ¿Por qué `*.tfstate` no se versiona aunque el repositorio sea privado? |
| 4 | Un job muere y el siguiente dice `state already locked`. ¿Qué compruebas antes de `force-unlock`? |
| 5 | Alguien propone quitar "protegida" a `GITLAB_TOKEN` para que el plan salga en todas las ramas. ¿Qué acaba de regalar? |
| 6 | ¿Por qué `aplicar` usa `plan.tfplan` en lugar de volver a planificar? |
| 7 | La regla que impide borrar proyectos busca `actions == ["delete"]`. ¿Qué se le escapa? |
| 8 | `deriva` sale en rojo a las 3:30. ¿Por qué no se aplica automáticamente? |
| 9 | Se pierde el estado, y la instancia sigue sana. ¿Qué deja de funcionar, y en qué orden intentas recuperarlo? |
| 10 | "Ya tenemos Terraform, no hace falta el respaldo". ¿Qué volvería y qué no? |

<details>
<summary>Respuestas</summary>

**1.** El script crea otro o falla porque la ruta existe. La declaración no hace nada. Con la visibilidad cambiada, el script no se entera; `plan` propone devolverla a lo escrito.

**2.** Un reemplazo: ese campo no se puede cambiar en su sitio, así que Terraform borra y crea. En un proyecto se pierden repositorio, incidencias y MR, y nace otro vacío con el mismo nombre.

**3.** Porque guarda en claro valores sensibles, y quedarían en el historial de cada clon. Además, Git no bloquea: dos personas partirían de estados distintos.

**4.** Que nadie esté aplicando: jobs en ejecución en `infra/terraform` y quién figura en `Who` y `Created`. Forzarlo con un `apply` vivo permite dos escrituras a la vez.

**5.** La administración de la instancia a cualquiera que pueda crear una rama: basta con cambiar `.gitlab-ci.yml` para enviar el token fuera. Enmascararlo no lo evita.

**6.** Porque ese archivo es lo que leyeron la política y la persona. Un plan nuevo podría incluir cambios que nadie ha visto. Si el estado ha cambiado, Terraform lo rechaza por caducado.

**7.** El reemplazo, que es `["delete","create"]`. Hay que preguntar si `delete` está entre las acciones.

**8.** Porque la diferencia puede ser una corrección de urgencia, y aplicar la borraría sin avisar a nadie. Primero se averigua quién y por qué; después se aplica o se lleva al código.

**9.** Deja de funcionar Terraform, no la plataforma: un plan propondría crear lo que ya existe. Primero, una versión anterior en GitLab; después, el respaldo con `gitlab-secrets.json`; al final, estado vacío y bloques `import`.

**10.** Volverían los proyectos declarados, vacíos, con sus protecciones, y los ajustes de la instancia. El grupo hay que crearlo antes: el código solo lo lee. No volverían repositorios, incidencias, MR, registry ni usuarios. Y para ejecutarlo hace falta una instancia viva y un clon del código fuera de ella.

</details>

---

## 💪 Desempeño (40%)

| Práctica | Criterio | Puntos |
|---|---|:--:|
| [01 — El estado en GitLab](2-practicas/01-el-estado-en-gitlab.md) | Cuenta de servicio propia; token en un archivo `600`; ajustes comparados antes y después; ningún estado en Git | 10 |
| [02 — El módulo `proyecto`](2-practicas/02-el-modulo-proyecto.md) | Plan de adopción leído, con cero borrados; `infra/gitops` nace protegido; la validación probada | 10 |
| [03 — La puerta y el pipeline](2-practicas/03-la-puerta-y-el-pipeline.md) | Token protegido; pruebas de política en verde; un borrado parado y sin fusionar; una rama sin plan | 10 |
| [04 — Deriva y estado](2-practicas/04-deriva-y-estado.md) | Deriva vista, investigada y corregida; bloqueo comprobado antes de forzarlo; estado recuperado en el ensayo; nada en el disco | 10 |

---

## 📦 Producto (30%)

### Verificación automática — 60 puntos

| Requisito | Check | Puntos |
|---|---|:--:|
| infra/terraform no admite push directo a main | `terraform-cierra-main` | 3 |
| El estado vive en GitLab y no esta bloqueado | `estado-en-gitlab` | 4 |
| Ningun estado ni plan esta en el repositorio | `sin-estado-en-git` | 3 |
| El archivo de bloqueo fija el provider en la version de la instancia | `version-bloqueada` | 3 |
| infra/terraform tiene su modulo de proyecto | `modulo-propio` | 4 |
| infra/gitops nace privado y exige un pipeline en verde | `gitops-creado` | 3 |
| infra/gitops no admite push directo a main | `gitops-cierra-main` | 3 |
| Solo Maintainer publica imagenes en infra/gitops | `gitops-protege-imagenes` | 2 |
| Las ramas tf/* estan protegidas y solo empuja Maintainer | `ramas-tf-protegidas` | 3 |
| El token de Terraform es una variable protegida y enmascarada | `token-protegido` | 4 |
| La politica del plan tiene pruebas y archivo de excepciones | `politica-con-pruebas` | 3 |
| La politica bloquea y aplicar es manual | `puerta-antes-de-aplicar` | 4 |
| La politica ha parado al menos un plan | `la-puerta-ha-parado-algo` | 4 |
| Un cambio se ha aplicado desde el pipeline de main | `aplicado-desde-main` | 4 |
| La deriva se busca en un pipeline programado | `deriva-programada` | 2 |
| La deriva se detecto y despues se corrigio | `deriva-detectada` | 4 |
| La instancia cumple la politica de la Semana 18 | `politica-aplicada` | 3 |
| infra/entornos esta adoptado por el modulo | `entornos-adoptado` | 2 |
| El README de infra/terraform explica como se cambia y como se recupera | `manual-de-la-plataforma` | 2 |

### Calidad — 40 puntos

| Criterio | Qué se mira | Puntos |
|---|---|:--:|
| La adopción | El plan de `entornos` leído y sin sorpresas; el despliegue comprobado después | 12 |
| `Qué no gobierna` | Lista completa, con motivo y con quién lo cuida | 10 |
| `Cómo se cambia` | Alguien nuevo podría añadir un proyecto; excepciones y deriva explicadas | 10 |
| `Si el estado se pierde` | Los tres caminos, en orden y con comandos | 8 |

### Penalizaciones

| Situación | Deducción |
|---|:--:|
| El token de Terraform en un repositorio, MR, issue o log | −30 |
| `GITLAB_TOKEN` sin proteger | −20 |
| Un estado o un plan versionado | −20 |
| Política en `allow_failure` | −10 |
| Una excepción sin fecha de caducidad | −5 |

---

[← Volver a la Semana 24](README.md)
