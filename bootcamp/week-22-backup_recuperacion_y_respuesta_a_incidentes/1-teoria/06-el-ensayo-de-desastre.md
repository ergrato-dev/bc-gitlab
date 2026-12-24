# El ensayo de desastre

> Un manual de recuperación que nadie ha seguido es un borrador. El ensayo encuentra los pasos que faltan un día en que no pasa nada si faltan.

## 🎯 Objetivos

- Elegir el nivel de ensayo según lo que quieras aprender
- Preparar un ensayo destructivo con red de seguridad
- Medir lo que importa y convertirlo en cambios

---

## 1. Qué problema resuelve

El respaldo puede estar bien y la recuperación fallar porque la clave del sobre no aparece, porque el manual dice `gitlab-ctl` donde hacía falta `docker compose`, o porque quien sabía hacerlo está de vacaciones. Nada de eso se ve leyendo.

---

## 2. Tres niveles

| Nivel | Qué se hace | Qué encuentra | Riesgo |
|---|---|---|---|
| **De mesa** | Leer el manual en voz alta ante un caso inventado | Pasos sin dueño, accesos que nadie tiene | Ninguno |
| **En paralelo** | Restaurar en otra instancia, con la real intacta | Respaldos incompletos, secretos perdidos, tiempos | Que la copia actúe (teoría 05) |
| **Real** | Perder la instancia y volver | Todo lo anterior y la presión del reloj | Perder los datos, si falla la red de seguridad |

Se suben en orden. Esta semana haces el segundo en la práctica 03 y el tercero en la 04. Si el segundo no termina en cero filas rotas, no pases al tercero.

---

## 3. Preparar el ensayo real

**La red de seguridad.** Antes de borrar los volúmenes se copian a otros con distinto nombre (`bc-gitlab-antes-*`), con la instancia parada para que la copia sea coherente. Es la salida si la restauración falla. No cuenta como procedimiento: si la usas, el ensayo ha fallado, y así se escribe.

**La condición de aborto.** Se decide antes, en frío. Por ejemplo: "si en 45 minutos no hay instancia sana, vuelvo a la copia". Con el reloj corriendo siempre parece que faltan cinco minutos.

**El testigo.** Un cambio hecho a propósito después del último respaldo. En la práctica es un issue, y al volver no está. Es la forma más clara de enseñar qué es el RPO.

---

## 4. Qué se mide

![La línea de tiempo del desastre](../0-assets/02-la-linea-de-tiempo-del-desastre.svg)

| Intervalo | Desde | Hasta | Qué lo acorta |
|---|---|---|---|
| Detección | La pérdida | Alguien lo sabe | Alertas que no dependan de la instancia |
| Respuesta | Se sabe | Empieza el trabajo | Saber quién, y dónde está el manual |
| Recuperación | Empieza | La instancia sirve | Un procedimiento en comandos, no en prosa |
| **Pérdida de datos** | El último respaldo | La pérdida | Respaldar más a menudo |

El tiempo de recuperación va de la **pérdida** a la instancia **comprobada**. Parar el reloj cuando responde la web hace trampa: faltan las comprobaciones.

### 4.1 El monitor que cae con la instancia

La Semana 21 lo dejó avisado: las alertas llegan al propio GitLab. Sin GitLab, Alertmanager dispara y no tiene a quién entregar. En el ensayo lo notarás tú, porque lo has provocado. En la vida real haría falta un aviso por un camino que no pase por GitLab, y es buena candidata a acción del postmortem.

---

## 5. El plan escrito

`docs/recuperacion.md` recoge lo decidido y lo medido:

| Sección | Contenido |
|---|---|
| Inventario | Qué se respalda, dónde, quién y qué pasa si falta |
| Objetivos | RPO y RTO, con su porqué |
| Procedimiento | Comandos completos y en orden, con el tiempo de cada paso |
| Comprobaciones | Cómo se sabe que ha terminado |
| Ensayos | Tabla con fecha, nivel, tiempo y qué se cambió después |

Hay un detalle incómodo: ese documento vive en la instancia que se puede perder. **Ten una copia fuera**, junto al sobre o en tu clon local. En la práctica 04 lo leerás con GitLab borrado.

---

## 6. Cada cuánto

- El ensayo en paralelo, cada trimestre y **después de cada actualización de GitLab**. Que el registry pasara a guardar sus metadatos en una base aparte es un ejemplo: un respaldo completo en una versión dejó de serlo en otra.
- El real, una vez al año, o cuando cambie quien lo ejecutaría.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| Ensayar siempre con la persona que escribió el manual | Rellena de memoria lo que falta |
| Borrar primero y pensar la vuelta después | Deja de ser un ensayo |
| Anotar solo que salió bien | Sin tiempos no hay mejora posible |

---

## 📚 Para seguir

- [Google SRE — Testing for reliability](https://sre.google/sre-book/testing-reliability/)
- Práctica [04 — El desastre](../2-practicas/04-el-desastre.md)

[← Volver a la Semana 22](../README.md)
