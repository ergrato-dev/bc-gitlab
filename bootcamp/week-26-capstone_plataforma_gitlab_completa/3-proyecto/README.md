# Proyecto final — Semana 26: tu plataforma, defendida

> Durante 25 semanas has añadido capas. Esta no añade ninguna: demuestra que las otras siguen en pie y que sabes por qué están.

---

<!-- uso-ia:inicio -->
> [!IMPORTANT]
> **Declara el uso de IA.** Tu entrega incluye un archivo `USO-IA.md`, también si no usaste IA. Sin él
> no se evalúa. Copia la [plantilla](../../../docs/plantillas/USO-IA.md) y lee la [política de uso de IA](../../../docs/uso-de-ia.md).
<!-- uso-ia:fin -->

## 🎯 Objetivo

Cerrar la **capa 26**: una plataforma auditada, con su `v1.0.0` publicada, un sitio que cuenta cómo está hoy, un calendario para mantenerla y una defensa de quince minutos.

---

## 📦 Qué añade esta capa

| Lo que creas esta semana | Para quién es |
|---|---|
| `docs/auditoria-v1.md` | Quien pregunte qué estaba mal, y desde cuándo |
| `v1.0.0` de `app` | Quien use `app` y necesite saber qué no vas a romper |
| Las nueve reglas de cada noche | Tú, el mes que viene |
| El sitio de documentación | Quien llegue nuevo |
| `docs/operacion.md` | Quien la mantenga, seas tú o no |
| `docs/defensa.md` | Quien tenga que decidir si confía en ella |

---

## ✅ Requisitos verificables

Los comprueba `./scripts/verificar-semana.sh 26` contra la API de tu instancia.

1. El informe de la auditoria esta en main de infra/plataforma
2. Cada hallazgo de la auditoria esta cerrado o tiene responsable y fecha
3. El ADR-006 dice que cubre la 1.0.0
4. El CHANGELOG de la 1.0.0 esta en main
5. El tag v1.0.0 esta firmado con SSH
6. El pipeline del tag v1.0.0 ha terminado bien
7. El pipeline del tag ha firmado la imagen
8. La release v1.0.0 tiene notas de cambios
9. La release v1.0.0 cierra su hito
10. Las reglas del auditor tienen pruebas en verde
11. La ultima auditoria programada ha terminado en verde
12. El sitio de documentacion esta publicado
13. El sitio solo lo leen los miembros
14. La defensa tiene afirmaciones, demostraciones, numeros y limites
15. Hay un ensayo de la defensa con fecha y duracion
16. El calendario de operacion esta en main de infra/plataforma
17. No queda ningun token de practicas activo

---

## 🎨 Criterios de calidad

Lo que la API no ve y evalúa la rúbrica:

- **La auditoría distingue** lo caído de lo superado, y dice desde cuándo estaba caído.
- **El orden de la `v1.0.0`**: el canario acabó antes de que existiera la release.
- **Cada afirmación tiene un límite** dicho por ti, no descubierto por quien pregunta.
- **Los números son tuyos** y dicen en qué condiciones se midieron.
- **El calendario se puede cumplir**: fechas concretas, no «periódicamente».
- **Lo explicas sin leer.** Lo que no sepas explicar no cuenta, lo hiciera quien lo hiciera.

---

## 💡 Adaptación a tu dominio

La defensa empieza por para quién es la plataforma. Que se note tu dominio.

| Dominio | Qué no puede pasar nunca |
|---|---|
| 📖 Biblioteca | Cobrar una multa que no toca |
| 🏋️ Gimnasio | Vender una plaza que no existe |
| 🎥 Cine | Dos personas con la misma butaca |
| 💊 Farmacia | Dispensar sin receta lo que la exige |

---

## 🚦 Cómo entregarlo

### Paso 1: El calendario

En `infra/plataforma`, crea `docs/operacion.md`:

```markdown
# Operación de la plataforma

## Cada semana

## Cada mes

## Cada trimestre

## Caducidades

| Qué | Dónde | Caduca | Qué se rompe | Cómo se renueva |
|---|---|---|---|---|
```

La tabla sale de la teoría [07](../1-teoria/07-el-dia-despues.md) y de lo que encontraste en la práctica 01. Pon las fechas reales y cada tarea en una frase que otra persona pueda seguir. Añade el archivo a `PAGINAS`, junto con `docs/auditoria-v1.md`, para que salgan en el sitio.

### Paso 2: La última auditoría

Cierra los hallazgos que te quedaban para hoy y deja la programación en verde. Repite las 25 semanas y compara con el primer resultado:

```bash
cd /ruta/a/bc-gitlab
mkdir -p ~/bc-s26/final
for n in $(seq -w 1 25); do ./scripts/verificar-semana.sh "$n" > ~/bc-s26/final/$n.txt 2>&1; done
paste <(tail -qn1 ~/bc-s26/auditoria/*.txt) <(tail -qn1 ~/bc-s26/final/*.txt) | nl
```

Pon las dos columnas en `## Resultado`. Si algo ha bajado, lo has roto esta semana.

### Paso 3: La defensa

Con tu instructor, o grabada si no hay cita: quince minutos y cinco de preguntas. Empieza por la portada del sitio, **tal como esté ese día**.

### Paso 4: Verificar

```bash
./scripts/verificar-semana.sh 26
```

---

## 🧯 Errores comunes

| Error | Por qué pasa | Cómo evitarlo |
|---|---|---|
| `tag-v1-en-verde` en rojo | Un reintento dejó un job sin acabar | Reintenta el pipeline del tag, no crees otro tag |
| `release-v1-con-hito` en rojo | El hito existe, pero sigue abierto | Ciérralo |
| `capas-cada-noche` en rojo | La última programación encontró algo | Abre el sitio: la portada dice qué |
| `ensayo-registrado` en rojo | La fila no empieza por fecha, o la duración no dice `min` | `\| 2027-01-15 \| 14 min \| … \|` |
| Todo en verde y no sabes explicarlo | Copiaste los pasos | Vuelve a la práctica que no sabrías repetir |

---

## 🎓 Y después

- **Quédate la plataforma.** Es tu laboratorio y tu portafolio. El calendario ya está escrito.
- **Si la enseñas en una entrevista**, lleva la defensa, no el repositorio: cinco afirmaciones y un límite para cada una.
- **Si la apagas**, haz antes un último respaldo y guarda la clave fuera. Ya sabes que sin ella no vale nada.

---

## 🔗 Navegación

| Anterior | Actual | Siguiente |
|---|---|---|
| [Proyecto Semana 25](../../week-25-gitops_con_gitlab_agent_y_entrega_progresiva/3-proyecto/README.md) | **Proyecto final** | — |

[← Volver a la Semana 26](../README.md)
