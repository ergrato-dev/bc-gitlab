# El análisis decide

> Un canario vale lo que vale su pregunta. «¿Estás viva?» la contesta bien una versión que cobra mal.

## 🎯 Objetivos

- Escribir un análisis que detecte errores de negocio
- Elegir cuántas medidas y cuántos fallos
- Reconocer un análisis que siempre aprueba

---

## 1. Qué problema resuelve

La sonda del pod pregunta si puede recibir tráfico. El análisis pregunta si **debe**. En la práctica 04, la versión mala contesta 200 y `{"multa":null}`. Todo lo que mira códigos y latencias la aprueba.

---

## 2. La forma

```yaml
metrics:
  - name: multa
    initialDelay: 10s
    count: 5
    interval: 10s
    failureLimit: 1
    consecutiveErrorLimit: 1
    successCondition: result == 2
    provider:
      web:
        url: http://app-canario.biblioteca.svc/multa?dias=4
        jsonPath: "{$.multa}"
```

| Campo | Qué decide |
|---|---|
| `count`, `interval` | Cinco medidas, una cada diez segundos |
| `failureLimit: 1` | Una medida mala se tolera; dos abortan |
| `consecutiveErrorLimit: 1` | Lo mismo, si ni siquiera se puede medir |
| `successCondition` | Lo que es correcto, escrito por ti |

**Fallo** y **error** no son lo mismo. Fallo: contestó, y mal. Error: no se pudo preguntar. Argo Rollouts los cuenta aparte.

---

## 3. A quién se pregunta

La URL lleva a `app-canario`, un Service que solo apunta a los pods nuevos. Si preguntases a `app`, tres de cada cuatro respuestas serían de la versión estable. El análisis aprobaría casi cualquier cosa.

Un análisis que nunca ha fallado no está probado. Por eso la práctica 04 es obligatoria.

---

## 4. Sintético o real

| | Petición sintética | Métricas de tráfico real |
|---|---|---|
| Qué mira | Una respuesta que conoces | Tasa de error y latencia de los usuarios |
| Necesita | Una URL | Prometheus y tráfico suficiente |
| Detecta | Errores de lógica | Errores que no imaginaste |
| Se le escapa | Lo que no preguntas | Lo que falla con código 200 |

En producción se usan los dos. Aquí usas el primero: no tienes tráfico que medir, y la memoria no da para `observabilidad` y clúster a la vez. El proveedor `prometheus` se declara en el mismo sitio, con una consulta como las del SLO de la Semana 21.

Con poco tráfico, una tasa de error engaña: un fallo entre tres peticiones es un 33 %.

---

## 5. Elegir la pregunta

Una buena pregunta de canario:

- tiene **una** respuesta correcta, que no depende del día ni de los datos
- pasa por lo que más daño hace si falla
- no cambia nada: es una lectura
- tarda poco

Si el negocio cambia la respuesta —la multa sube a 0,60—, el análisis se actualiza en la misma MR que publica la versión. Si no, abortará un canario correcto, y la próxima vez alguien lo quitará.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Analizar `/salud` | Ya lo hace la sonda | Una respuesta de negocio |
| Preguntar al Service general | Contestan los pods estables | El Service del canario |
| `failureLimit` alto «para que no moleste» | Deja de proteger | Investigar por qué falla |
| Una petición que escribe | Cada canario crea datos falsos | Solo lecturas |

---

## 📚 Para seguir

- [Análisis en Argo Rollouts](https://argo-rollouts.readthedocs.io/en/stable/features/analysis/)
- [Proveedor web](https://argo-rollouts.readthedocs.io/en/stable/analysis/web/)
- [Canary releases, SRE Workbook](https://sre.google/workbook/canarying-releases/)

[← Volver a la Semana 25](../README.md)
