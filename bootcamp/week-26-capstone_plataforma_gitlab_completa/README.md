# Semana 26 — Capstone: plataforma GitLab completa

> Has construido 25 capas y cada una funcionaba el día que la hiciste. Esta semana compruebas si siguen funcionando juntas, le pones nombre y lo defiendes.

---

## 🎯 Objetivos de la Semana

Al terminar serás capaz de:

- Auditar una plataforma entera y separar lo que ha caído de lo que cambió a propósito
- Elegir qué se comprueba cada noche, y con qué permisos
- Decir qué promete una `1.0.0`, y publicarla en el orden correcto
- Seguir una imagen desde el clúster hasta la persona que la firmó
- Reunir documentación de varios repositorios sin copiarla
- Defender una decisión con su prueba, su coste y su límite

---

## 📋 Prerrequisitos

- **Semana 25 completada**: `app` en el clúster con canario y análisis
- **Semana 24 completada**: el job `deriva` programado
- **Semana 23 completada**: el cluster de Gitaly y `ha/estado.sh`
- **Semana 22 completada**: un respaldo de hoy, antes de empezar
- **Semana 21 completada**: el escaneo nocturno y las incidencias desde alertas
- **Semana 20 completada**: `firmar` corre en tags protegidos
- **Semana 17 completada**: `ci/automatizacion` con `AUDITOR_TOKEN` y su programación diaria
- **Semana 14 completada**: Pages con control de acceso
- **Semana 08 completada**: `v0.1.1`, CHANGELOG generado y ADR-006
- **Semana 03 completada**: `scripts/auditar-accesos.sh` y `docs/organizacion.md`

---

## 🗂️ Estructura de la Semana

```
week-26-capstone_plataforma_gitlab_completa/
├── README.md                  # Este archivo
├── rubrica-evaluacion.md      # Cómo se evalúa
├── checks.json                # Las 17 comprobaciones automáticas
├── 0-assets/                  # Diagramas
├── 1-teoria/                  # 7 archivos, un concepto cada uno
├── 2-practicas/               # 4 prácticas sobre toda tu plataforma
├── 3-proyecto/                # La capa 26: el cierre y la defensa
├── 4-recursos/                # Libros, vídeos y enlaces
└── 5-glosario/                # Términos de esta semana
```

---

## 📝 Contenidos

### Teoría

| Archivo | Tema | Duración |
|---|---|:--:|
| [01 — Auditar lo construido](1-teoria/01-auditar-lo-construido.md) | Caída, superada, sin entorno o nunca | 15 min |
| [02 — Lo que se mira cada noche](1-teoria/02-lo-que-se-mira-cada-noche.md) | Invariantes, permisos mínimos y tres resultados | 15 min |
| [03 — Qué promete una 1.0.0](1-teoria/03-que-promete-una-1-0-0.md) | La interfaz pública y sus límites | 15 min |
| [04 — Del tag a la release](1-teoria/04-del-tag-a-la-release.md) | El orden, y qué demuestra cada firma | 15 min |
| [05 — Documentación que no miente](1-teoria/05-documentacion-que-no-miente.md) | Reunir sin copiar, y quién lo lee | 15 min |
| [06 — Defender una decisión](1-teoria/06-defender-una-decision.md) | Afirmación, prueba y límite | 15 min |
| [07 — El día después](1-teoria/07-el-dia-despues.md) | Lo que caduca, el calendario y si compensa | 15 min |

### Prácticas

| Práctica | Qué haces | Duración |
|---|---|:--:|
| [01 — La auditoría completa](2-practicas/01-la-auditoria-completa.md) | Las 25 semanas de una vez, y una salida para cada hallazgo | 55 min |
| [02 — La v1.0.0](2-practicas/02-la-v1-0-0.md) | Tag firmado, canario y, al final, la release | 65 min |
| [03 — El auditor y el sitio](2-practicas/03-el-auditor-y-el-sitio.md) | Nueve reglas cada noche y la documentación reunida | 55 min |
| [04 — El ensayo de la defensa](2-practicas/04-el-ensayo-de-la-defensa.md) | Cinco afirmaciones, dos demos y un cronómetro | 50 min |

### Proyecto

La **capa 26**: el calendario de operación, la última auditoría y la defensa. Detalles en [3-proyecto](3-proyecto/README.md).

---

## ⏱️ Distribución del Tiempo (8 horas)

| Bloque | Tiempo |
|---|:--:|
| Teoría (7 archivos) | 1 h 45 |
| Prácticas (55 + 65 + 55 + 50 min) | 3 h 45 |
| Proyecto | 1 h 40 |
| Revisión y verificación | 50 min |
| **Total** | **8 h 00** |

Arreglar lo que encuentre la auditoría no cabe entero en esta tabla, y no tiene por qué: un hallazgo con dueño y fecha es una salida válida.

---

## 🧭 Lo que entra esta semana y lo que espera

| Lo que quieres | Semana 26 | Fuera de aquí |
|---|---|---|
| Saber si todo sigue en pie | Los `checks.json` y el auditor: libre | Informes de cumplimiento (*compliance center*): **Premium** |
| Saber quién cambió un ajuste | Los logs, desde la Semana 18 | Eventos de auditoría con API: **Premium** |
| Release con evidencia | **Free** | Evidencia con informes de pruebas: **Ultimate** |
| Sitio de documentación privado | Pages con control de acceso: **Free** | Una vista previa por rama (despliegues paralelos): **Premium** |
| Que nadie despliegue sin firma en el clúster | Se dice como límite | Un controlador de admisión |
| Que sobreviva a la máquina | Se dice como límite, con el RTO medido | Una segunda máquina |

---

## 🎩 Trucos y atajos

| Truco | Cómo |
|---|---|
| El resultado de las 25 semanas en 25 líneas | `tail -qn1 ~/bc-s26/auditoria/*.txt \| nl` |
| Saber si un tag lleva firma, sin clonar | `GET /projects/:id/repository/tags/:tag/signature`: `404` si no la tiene |
| La última release sin saber su nombre | `GET /projects/:id/releases/permalink/latest` |
| El digest de una etiqueta sin `docker pull` | `GET /projects/:id/registry/repositories/:repo/tags/:tag` |
| Todos los tokens personales vivos | `GET /personal_access_tokens?state=active` (administrador) |
| Que un job corra aunque el anterior falle | `when: always` en su `rules`, con `needs` |
| Que una regla con fecha se pueda probar | Pasar `ahora` como parámetro, no llamar a `Date.now()` dentro |
| Que Trivy no se rinda con una red lenta | `TRIVY_TIMEOUT=30m` como variable de grupo |
| Medir cuánto dura un corte | `T=$(date +%s); until <orden>; do sleep 1; done; echo $(( $(date +%s) - T ))` |

---

## 📌 Entregables

1. `docs/auditoria-v1.md` y un issue por hallazgo
2. `v1.0.0` de `app`: tag firmado, imagen firmada y release
3. Las reglas del auditor, con pruebas, en la programación diaria
4. El sitio de documentación, solo para miembros
5. `docs/defensa.md` con un ensayo registrado
6. `docs/operacion.md` (proyecto)
7. La defensa (proyecto)

---

## ✅ Verificación

```bash
./scripts/verificar-semana.sh 26
```

Las 17 comprobaciones tienen que pasar.

Lo que el script **no** puede comprobar es lo que más pesa hoy: que sepas por qué está cada pieza, y cuándo la quitarías. Eso lo evalúa la defensa.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Semana 25 — GitOps con GitLab Agent y entrega progresiva](../week-25-gitops_con_gitlab_agent_y_entrega_progresiva/README.md) | **Semana 26** | Fin del bootcamp 🎓 |

[← Volver al inicio del bootcamp](../README.md)
