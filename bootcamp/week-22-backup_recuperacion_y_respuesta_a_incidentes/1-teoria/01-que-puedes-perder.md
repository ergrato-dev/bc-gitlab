# Qué puedes perder y cuánto cuesta

> Antes de hacer un respaldo hay que contestar dos preguntas: cuánto trabajo puedes permitirte repetir y cuánto tiempo puedes estar parado. El resto de la semana sale de esas dos respuestas.

## 🎯 Objetivos

- Definir RPO, RTO y MTTR, y no confundirlos
- Hacer el inventario de lo que tu plataforma necesita para volver
- Explicar por qué la alta disponibilidad no sustituye a un respaldo

---

## 1. Qué problema resuelve

Llevas veintiuna semanas construyendo sobre una sola instancia. Ahí están los repositorios, los issues, las decisiones de las merge requests, los pipelines, las imágenes firmadas y las variables cifradas. Todo vive en tres volúmenes de Docker de una sola máquina.

Un `docker compose down -v` escrito en la carpeta equivocada se lo lleva en dos segundos. Los repositorios se recuperan en parte, porque hay clones. Los issues, las revisiones y los secretos no tienen otra copia.

---

## 2. Tres números

| Sigla | Pregunta | Se decide o se mide | De qué depende |
|---|---|---|---|
| **RPO** (*recovery point objective*) | ¿Cuánto trabajo acepto perder? | Se decide | Cada cuánto respaldas |
| **RTO** (*recovery time objective*) | ¿Cuánto acepto estar parado? | Se decide | Cuánto tarda el procedimiento completo |
| **MTTR** (*mean time to recovery*) | ¿Cuánto tardo de verdad? | Se mide | Las personas, el manual y la máquina |

RPO y RTO son **objetivos**. El MTTR es la media de lo que tardaste en incidencias reales y ensayos. Con un solo ensayo no hay media: tienes una medida, y así se anota.

El RPO real tampoco es el que escribes. Si respaldas a las 12:00 y la instancia cae a las 11:55 del día siguiente, pierdes casi 24 horas. **Con un respaldo diario, el RPO no puede ser menor de 24 horas.** Si alguien necesita una hora, hace falta respaldar cada hora o replicar.

### 2.1 De dónde sale el RTO

Del procedimiento entero, no del comando de restaurar. En el laboratorio en que se escribió esta semana, el comando tarda poco más de un minuto. Alrededor están:

1. Darse cuenta y decidir que hay que restaurar
2. Encontrar el respaldo y la clave que abre los secretos
3. Arrancar una instancia vacía de la misma versión
4. Restaurar
5. Arrancar los servicios y comprobar que lo recuperado sirve

La parte de máquina suma unos seis minutos. La parte humana es la que varía, y la que mejora un manual ensayado.

---

## 3. El inventario

Una lista de todo lo que hace falta para volver, con cuatro columnas: qué es, dónde vive, quién lo respalda y qué pasa si falta.

![Qué se guarda y dónde](../0-assets/01-que-se-guarda-y-donde.svg)

La última columna es la que decide. Hay cosas que no merece la pena respaldar porque se rehacen:

| Pieza | ¿Se respalda? | Por qué |
|---|---|---|
| Base de datos y repositorios | Sí | No hay otra copia de los issues ni de las revisiones |
| Base de metadatos del registry | Sí | Sin ella las imágenes vuelven sin etiquetas (teoría 02) |
| `gitlab-secrets.json` | Sí, aparte | Sin él, lo cifrado no se puede leer (teoría 03) |
| `config.toml` del runner | Sí, aparte | Lleva el token de autenticación del runner |
| Claves de `destino` | Sí, aparte | Rehacerlas obliga a tocar las variables de despliegue |
| Caché S3 de los runners | No | Se rellena sola en el siguiente pipeline |
| Espejo de Docker Hub | No | Se vuelve a descargar |
| Métricas y logs (Prometheus, Loki) | No | Caducan en días; perderlos no impide trabajar |
| Clúster k3d | No | Se recrea con el `values.yaml` y dos `Secret` (Semana 16) |

Un "no" con motivo escrito es una decisión. Un hueco en la tabla es una sorpresa futura.

---

## 4. Lo que no es un respaldo

- **Una réplica.** Copia los cambios al momento, también el `DROP TABLE` y el borrado accidental. Protege de que muera una máquina, no de una orden equivocada. Es el tema de la Semana 23.
- **Un volumen de Docker.** Es el original, no una copia.
- **Los clones de Git.** Tienen los commits de las ramas que alguien se bajó. Nada de issues, merge requests, variables ni imágenes.
- **Un archivo en el mismo disco.** Sobrevive a un borrado, no a que falle el disco.

La regla habitual es **3-2-1**: tres copias, en dos soportes distintos, una de ellas fuera del sitio. En el laboratorio tendrás el original y una copia en otro directorio de la misma máquina. Eso cubre los borrados, no la avería. El proyecto te pide decidir dónde iría la tercera.

---

## 5. Qué es de pago

| Función | Tier | Qué resuelve | Sustituto del bootcamp |
|---|---|---|---|
| Geo | Premium | Réplica en otro sitio, con conmutación | Respaldo frío, con su RPO medido |
| Maintenance mode | Premium | Solo lectura mientras respaldas o migras | Parar Puma y Sidekiq al restaurar |

`gitlab-backup` es **Free**, igual que las incidencias que usarás para contar lo que pasó.

---

## ❌ Antipatrones

| Antipatrón | Por qué falla |
|---|---|
| "RTO: 1 hora", sin haber restaurado nunca | Es un deseo, no un objetivo |
| Poner el mismo RPO a todo | La caché y los issues no valen lo mismo |
| Un inventario sin las piezas que decides no respaldar | Nadie sabrá si fue decisión u olvido |

---

## 📚 Para seguir

- [Back up and restore overview](https://docs.gitlab.com/administration/backup_restore/)
- Práctica [01 — Inventario y primer respaldo](../2-practicas/01-inventario-y-primer-respaldo.md)

[← Volver a la Semana 22](../README.md)
