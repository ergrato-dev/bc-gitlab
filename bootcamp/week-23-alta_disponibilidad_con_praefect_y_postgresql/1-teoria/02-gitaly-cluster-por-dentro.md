# Gitaly Cluster por dentro

> GitLab cree que habla con un Gitaly. Habla con Praefect, que reparte el trabajo entre tres y apunta en una base de datos cuál de ellos está al día.

## 🎯 Objetivos

- Decir qué hace cada pieza del cluster y qué guarda
- Leer la ficha de un repositorio con `praefect metadata`
- Explicar por qué la base de Praefect importa tanto como los discos

---

## 1. Qué problema resuelve

Un repositorio de Git es un directorio en un disco. Copiarlo a otro cada noche es un respaldo. Para que otro servidor ocupe su sitio **ahora**, hace falta que las copias avancen a la vez y que alguien sepa, en cada momento, cuál se puede usar.

*Gitaly Cluster* es la respuesta de GitLab, y es **Free**. Solo el soporte técnico oficial sobre él exige licencia de pago.

---

## 2. Las piezas

![El cluster por dentro](../0-assets/01-el-cluster-por-dentro.svg)

| Pieza | Qué hace | Qué guarda |
|---|---|---|
| **GitLab** (Rails, Shell, Workhorse) | Pide operaciones de Git a un *almacenamiento* con nombre | Nada de Git |
| **Praefect** | Recibe la petición, elige nodos, coordina la escritura | Nada en su disco |
| **Gitaly** (tres) | Ejecuta Git sobre su disco | Una copia de cada repositorio |
| **PostgreSQL de Praefect** | Registra repositorios, copias y versiones | Metadatos, no código |

Praefect y Gitaly hablan el mismo protocolo (gRPC). Por eso GitLab no nota la diferencia: solo cambia una dirección en su configuración.

### 2.1 Almacenamiento virtual

GitLab conoce **almacenamientos** (*storages*) por su nombre. Hasta hoy tenías uno, `default`. Praefect ofrece otro, `cluster`, que no corresponde a ningún disco: es un **almacenamiento virtual** formado por tres reales.

```ruby
gitlab_rails['repositories_storages'] = {
  'default' => { 'gitaly_address' => 'tcp://gitlab:8075', 'gitaly_token' => '…' },
  'cluster' => { 'gitaly_address' => 'tcp://praefect:2305', 'gitaly_token' => '…' }
}
```

Los dos conviven: es la **configuración mixta**, y permite mover los repositorios poco a poco.

### 2.2 Los tokens

| Token | Entre quién | Por qué es distinto |
|---|---|---|
| Externo | GitLab → Praefect | Es el que conocen los clientes |
| Interno | Praefect → cada Gitaly | Si un cliente hablara directamente con un nodo, escribiría en una copia sin que Praefect lo supiera |
| Secreto de GitLab Shell | Gitaly → API interna de GitLab | Los hooks de cada `push` preguntan si se admite |

El tercero se olvida a menudo. Sin él, clonar funciona y empujar falla.

---

## 3. La ficha de un repositorio

```
Repository ID: 1
Virtual Storage: "cluster"
Relative Path: "@hashed/d4/73/d4735e3a….git"
Replica Path: "@cluster/repositories/6b/86/1"
Primary: "gitaly-1"
Generation: 0
Replicas:
- Storage: "gitaly-1"
  Assigned: true
  Generation: 0, fully up to date
  Healthy: true
  Valid Primary: true
…
```

- **Relative Path** es el nombre con el que GitLab lo pide. **Replica Path** es el directorio real en los tres discos. Ya no coinciden.
- **Primary**: el nodo que dirige las escrituras **de este repositorio**. Cada repositorio tiene el suyo, así que la caída de un nodo afecta como primario solo a una parte.
- **Generation**: un contador que sube con cada escritura. Si una copia tiene un número menor, le faltan cambios.
- **Assigned**: si ese nodo debe tener copia. Lo decide el **factor de replicación**, que aquí es 3.

Todo eso vive en PostgreSQL. Si esa base desaparece, los tres discos siguen llenos, pero Praefect no sabe qué contienen ni cuál es válido, y no sirve nada. La práctica 04 lo demuestra.

---

## 4. Cómo se configura

En el laboratorio lo hace el perfil `ha` del `docker-compose.yml`: siete contenedores. Los tres Gitaly y Praefect usan la **misma imagen que GitLab**, con todo apagado salvo su servicio, así que su versión no puede separarse de la de GitLab.

```ruby
virtual_storage: [{
  name: 'cluster',
  default_replication_factor: 3,
  node: ['gitaly-1', 'gitaly-2', 'gitaly-3'].map { |n|
    { storage: n, address: "tcp://#{n}:8075", token: '…' }
  }
}]
```

La UI solo interviene en el reparto de repositorios nuevos: *Admin → Settings → Repository → Repository storage*.

PostgreSQL y PgBouncer están en una red propia sin salida (`ha-network`). Los Gitaly y Praefect no pueden: comparten `gitlab-network` con GitLab, **y también con los jobs de CI**. Cualquier job alcanza el puerto 8075, y lo único que lo detiene es el token. Por eso el compose se niega a arrancar si falta. Las conexiones van sin cifrar; entre máquinas de verdad se usa una red separada y TLS (`tls://`).

---

## ❌ Antipatrones

| Antipatrón | Por qué duele | Qué hacer en su lugar |
|---|---|---|
| Entrar en un nodo y tocar el repositorio con `git` | Praefect no se entera y su registro deja de ser cierto | Todo por GitLab |
| El mismo valor para el token externo y el interno | Un cliente mal configurado escribe en un solo nodo | Dos tokens |
| Publicar el puerto 8075 en el host | Salta Praefect y la autorización de GitLab | No publicar ninguno, y tokens largos |
| Dos nodos para ahorrar | Con uno caído, te quedas con una sola copia sin red de seguridad | Tres |

---

## 📚 Para seguir

- [Gitaly Cluster (Praefect)](https://docs.gitlab.com/administration/gitaly/praefect/)
- [Configure Gitaly Cluster](https://docs.gitlab.com/administration/gitaly/praefect/configure/)

[← Volver a la Semana 23](../README.md)
