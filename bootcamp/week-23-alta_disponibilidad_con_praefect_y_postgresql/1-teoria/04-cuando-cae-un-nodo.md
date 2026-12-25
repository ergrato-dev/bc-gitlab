# Cuando cae un nodo

> Hay unos segundos en los que Praefect todavía no sabe que el nodo ha muerto. Todo lo que el usuario nota ocurre ahí.

## 🎯 Objetivos

- Explicar de dónde salen los segundos de una conmutación
- Leer `praefect dataloss` sin alarmarse antes de tiempo
- Reconocer la situación en la que `accept-dataloss` destruye datos recuperables

---

## 1. La secuencia

1. **El nodo muere.** Praefect aún lo cree vivo. Las escrituras de los repositorios de los que era primario fallan.
2. **Detección.** Praefect comprueba cada nodo una vez por segundo y lo da por caído tras **diez fallos seguidos**.
3. **Primario nuevo.** Elige una copia sana y al día. Lo hace por repositorio, y solo cuando llega una petición que lo necesita.
4. **Servicio normal, con dos copias.**
5. **El nodo vuelve.** Está atrasado en lo que se escribió sin él.
6. **Reconciliación.** Praefect programa copias desde un nodo al día. Cada 5 minutos por defecto; en el laboratorio, cada 30 segundos.

La documentación de GitLab da menos de 10 segundos para la conmutación. En el laboratorio, con un `push` cada 0,7 s, los fallos duraron **unos 14 segundos**: los de la detección, más la elección y la primera conexión. Usa tu medida, no la cifra publicada.

**No siempre conmuta.** Si el primario muere en mitad de un `push`, Praefect no sabe si las otras copias llegaron a confirmar. Las marca como atrasadas, y la única que da por buena es la del nodo muerto. El repositorio queda `unavailable` hasta que ese nodo vuelve. Pasó en uno de los tres ensayos: 69 `push` fallidos, y todo recuperado 27 segundos después de arrancar el nodo. En el registro de Praefect se ve como `primary-not-committed`.

¿Por qué esperar diez fallos y no uno? Porque un nodo lento no está muerto. Conmutar por un segundo de retraso crea cortes donde no los había.

---

## 2. Leer `dataloss`

```bash
pf dataloss
```

```
Virtual storage: cluster
  All repositories are available!
```

Sin opciones, solo lista los repositorios **no disponibles**. Con `-partially-unavailable` añade los que funcionan con menos copias de las debidas:

```
@hashed/d4/73/d4735e3a….git:
  Primary: gitaly-2
  In-Sync Storages:
    gitaly-2, assigned host
    gitaly-3, assigned host
  Outdated Storages:
    gitaly-1 is behind by 110 changes or less, assigned host, unhealthy
```

Aquí no se ha perdido nada: hay dos copias al día y una atrasada en un nodo caído. Los "cambios" son generaciones, no commits: un `push` puede sumar más de una.

El nombre del comando asusta más de lo debido. Su salida responde a dos preguntas distintas: qué no se puede usar ahora, y qué está en riesgo si cae otro nodo.

---

## 3. El caso malo

Caen dos nodos. El tercero sigue aceptando escrituras, él solo. Entonces muere también, y vuelven los otros dos:

```
@hashed/d4/73/d4735e3a….git (unavailable):
  Primary: gitaly-3
  In-Sync Storages:
    gitaly-3, assigned host, unhealthy
  Outdated Storages:
    gitaly-1 is behind by 2 changes or less, assigned host
    gitaly-2 is behind by 2 changes or less, assigned host
```

Hay dos nodos sanos con el repositorio, y Praefect se niega a servirlo. **Es lo correcto**: sabe que les faltan cambios confirmados. Entregar una copia vieja sin avisar rompería cosas en silencio. La API contesta `404` y el `push` falla.

| Opción | Cuándo | Qué cuesta |
|---|---|---|
| Recuperar el nodo que falta | **Siempre la primera** | Tiempo |
| `accept-dataloss` | El disco del nodo al día es irrecuperable, y está comprobado | Los cambios que solo estaban ahí |

`accept-dataloss` declara buena una copia vieja y la replica **encima de las demás**, también sobre la buena cuando vuelva. No recupera nada: es firmar la pérdida para volver a trabajar.

En la práctica 03 provocas esta situación y la resuelves arrancando el nodo. En unos 20 segundos está todo al día.

---

## 4. El nodo que vuelve vacío

Si el disco del nodo se ha perdido y lo sustituyes por otro con el mismo nombre, Praefect cree que ahí siguen las copias. Lo descubre un verificador en segundo plano, que revisa cada copia **cada siete días**. Para no esperar:

```bash
pf verify -virtual-storage=cluster -storage=gitaly-1
```

Marca las copias de ese nodo como no verificadas, el verificador borra de la base las que no existen y la reconciliación las repone.

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| `accept-dataloss` para quitar el `404` | Destruye los cambios que el nodo caído aún tenía | Recuperar el nodo; aceptar la pérdida solo si no hay disco |
| Reiniciar los tres nodos a la vez | Durante el arranque no hay ninguna copia | De uno en uno, esperando a `fully available` |
| Restaurar un solo nodo desde una instantánea | Queda en un punto que Praefect no conoce, y GitLab lo desaconseja | Nodo vacío y reconciliación |
| Dar el incidente por cerrado cuando vuelve el servicio | Sigues con dos copias | Cerrar cuando la tercera esté al día |

---

## 📚 Para seguir

- [Recover from failure](https://docs.gitlab.com/administration/gitaly/praefect/recovery/)
- [Repository verification](https://docs.gitlab.com/administration/gitaly/praefect/configure/#repository-verification)

[← Volver a la Semana 23](../README.md)
