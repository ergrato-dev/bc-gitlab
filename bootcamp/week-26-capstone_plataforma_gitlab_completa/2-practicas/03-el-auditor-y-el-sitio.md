# Práctica 03 — El auditor y el sitio

> Nueve reglas que se comprueban cada noche, y un sitio que junta la documentación de toda la plataforma sin copiarla.

**Duración estimada**: 55 min
**Prerrequisitos**: Práctica 02 · Teoría [02](../1-teoria/02-lo-que-se-mira-cada-noche.md) y [05](../1-teoria/05-documentacion-que-no-miente.md)

---

## Contexto

| Paso | Qué deja hecho | Comprobación |
|---|---|---|
| 1 | Las reglas, con pruebas | `capas-probadas` |
| 2 | El job que las comprueba | — |
| 3 | El sitio | `sitio-publicado`, `sitio-solo-miembros` |
| 4 | Todo, cada noche | `capas-cada-noche` |

Trabajas en `ci/automatizacion`, junto al auditor de la Semana 17. Su token `auditor`, Reporter y con `read_api`, alcanza para todo: no crees otro.

---

## Paso 1: Las reglas

**Por qué**: las reglas van aparte del código que llama a la API. Sin red, se prueban en un segundo.

```bash
source ~/.bc-gitlab-s26
cd /ruta/a/tus/clones/automatizacion
git switch main && git pull --ff-only && git switch -c capas
mkdir -p test
```

`src/capas.ts`:

```ts
// Lo que tiene que seguir siendo cierto en toda la plataforma (Semana 26).
// Cada capa dice qué lee y cuándo se cumple. Sin red: por eso se puede probar.
const G = encodeURIComponent(process.env.CI_PROJECT_ROOT_NAMESPACE ?? 'plataforma-biblioteca');
const APP = `projects/${G}%2Fapp`;
const INFRA = `projects/${G}%2Finfra%2F`;
const HORA = 3_600_000;

type Capa = { semana: number; que: string; rutas: string[]; cumple: (r: any[], ahora: number) => boolean };

const reciente = (fecha: string, horas: number, ahora: number) => ahora - Date.parse(fecha) < horas * HORA;
const programado = (r: any[], ahora: number) => r[0][0]?.status === 'success' && reciente(r[0][0].created_at, 36, ahora);
const despliegue = (r: any[]) => r[0][0]?.status === 'success';

export const capas: Capa[] = [
  { semana: 3, que: 'El grupo es privado', rutas: [`groups/${G}`],
    cumple: ([grupo]) => grupo.visibility === 'private' },
  { semana: 7, que: 'Nadie empuja a main de app', rutas: [`${APP}/protected_branches/main`],
    cumple: ([rama]) => !rama.allow_force_push && rama.push_access_levels.every((n: any) => n.access_level === 0) },
  { semana: 9, que: 'El último pipeline de main de app está en verde', rutas: [`${APP}/pipelines?ref=main&source=push&per_page=1`],
    cumple: ([p]) => p[0]?.status === 'success' },
  { semana: 21, que: 'El escaneo nocturno ha corrido y está en verde', rutas: [`${INFRA}plataforma/pipelines?source=schedule&per_page=1`],
    cumple: programado },
  { semana: 21, que: 'No hay incidencias abiertas', rutas: [`${INFRA}plataforma/issues?issue_type=incident&state=opened&per_page=1`],
    cumple: ([i]) => i.length === 0 },
  { semana: 22, que: 'El último respaldo tiene menos de dos días',
    rutas: [`${INFRA}plataforma/packages?package_type=generic&package_name=respaldo&order_by=created_at&sort=desc&per_page=1`],
    cumple: ([p], ahora) => p.length > 0 && reciente(p[0].created_at, 48, ahora) },
  { semana: 24, que: 'La búsqueda de deriva ha corrido y está en verde', rutas: [`${INFRA}terraform/pipelines?source=schedule&per_page=1`],
    cumple: programado },
  { semana: 25, que: 'El último despliegue en k3d ha terminado bien',
    rutas: [`${INFRA}gitops/deployments?environment=k3d&order_by=id&sort=desc&per_page=1`], cumple: despliegue },
  { semana: 26, que: 'El clúster pide la última versión publicada',
    rutas: [`${APP}/releases/permalink/latest`, `${INFRA}gitops/repository/files/apps%2Fapp%2Frollout.yaml?ref=main`],
    cumple: ([release, archivo]) => atob(archivo.content).includes(`/app:${release.commit.short_id}`) },
];

// Tres resultados, no dos: lo que no se puede leer no se da por bueno.
export function evaluar(capa: Capa, respuestas: any[], ahora = Date.now()): '✓' | '✗' | '?' {
  if (respuestas.some((r) => r === null)) return '?';
  return capa.cumple(respuestas, ahora) ? '✓' : '✗';
}
```

`test/capas.test.ts`:

```ts
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { capas, evaluar } from '../src/capas.ts';

const AHORA = Date.parse('2027-01-10T08:00:00Z');
const capa = (texto: string) => capas.find((c) => c.que.includes(texto))!;

test('un respaldo de ayer vale; uno de hace tres días, no', () => {
  assert.equal(evaluar(capa('respaldo'), [[{ created_at: '2027-01-09T03:00:00Z' }]], AHORA), '✓');
  assert.equal(evaluar(capa('respaldo'), [[{ created_at: '2027-01-07T03:00:00Z' }]], AHORA), '✗');
  assert.equal(evaluar(capa('respaldo'), [[]], AHORA), '✗');
});

test('un programado en verde de hace una semana no vale', () => {
  assert.equal(evaluar(capa('deriva'), [[{ status: 'success', created_at: '2027-01-03T03:30:00Z' }]], AHORA), '✗');
});

test('lo que no se puede leer no se da por bueno', () => {
  assert.equal(evaluar(capa('incidencias'), [null], AHORA), '?');
});

test('el clúster tiene que pedir el SHA de la última release', () => {
  const release = { commit: { short_id: '1918539d' } };
  const rollout = (sha: string) => ({ content: btoa(`image: registro/grupo/app:${sha}`) });
  assert.equal(evaluar(capa('versión publicada'), [release, rollout('1918539d')], AHORA), '✓');
  assert.equal(evaluar(capa('versión publicada'), [release, rollout('639dceb2')], AHORA), '✗');
});
```

**Verifica**:

```bash
docker run --rm -v "$PWD:/w" -w /w node:22.23.3-alpine3.24 \
  node --experimental-strip-types --test test/capas.test.ts | grep -E '^(not )?ok|^# (pass|fail)'
```

Cuatro `ok`. Quita ahora la primera línea de `evaluar` y repite: la tercera prueba falla. Vuelve a ponerla.

---

## Paso 2: El job

**Por qué**: lee con el bot, escribe el resultado para personas y para máquinas, y falla si algo no se cumple.

`src/auditar-capas.ts`:

```ts
// Audita las capas (Semana 26): una fila por regla, en capas.json, en estado.md y en el log.
import { writeFileSync } from 'node:fs';
import { rest, responderAlChat } from './gitlab.ts';
import { capas, evaluar } from './capas.ts';

const filas = [];
for (const capa of capas) {
  const respuestas = [];
  // Un 404 llega como null. Un 403 lanza: aquí también es «no lo sé».
  for (const ruta of capa.rutas) respuestas.push(await rest(ruta).catch((e) => (console.error(e.message), null)));
  filas.push({ semana: capa.semana, que: capa.que, resultado: evaluar(capa, respuestas) });
}

const fecha = new Date().toISOString();
const malas = filas.filter((f) => f.resultado !== '✓');
writeFileSync('capas.json', JSON.stringify({ fecha, filas }, null, 2) + '\n');
writeFileSync('estado.md', [`Auditado el ${fecha}. ✓ se cumple · ✗ no se cumple · ? no se ha podido leer.`, '',
  '| Semana | Qué | Resultado |', '|:--:|---|:--:|',
  ...filas.map((f) => `| ${f.semana} | ${f.que} | ${f.resultado} |`), ''].join('\n'));
responderAlChat([`Capas: ${filas.length - malas.length} de ${filas.length} se cumplen`,
  ...malas.map((f) => `${f.resultado} S${f.semana} ${f.que}`)]);
process.exitCode = malas.length ? 1 : 0;
```

---

## Paso 3: El sitio

**Por qué**: diez documentos en cuatro repositorios y las decisiones en una wiki. El script los lee de su sitio y apunta de dónde sale cada uno.

`src/sitio.ts`. Ajusta `PAGINAS` a los documentos que tengas:

```ts
// Reúne la documentación de toda la plataforma en sitio/*.md (Semana 26). No la copia a
// ningún repositorio: cada página dice de dónde sale y de qué commit.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { rest } from './gitlab.ts';

const G = process.env.CI_PROJECT_ROOT_NAMESPACE;
const PAGINAS = [
  ['app', 'README.md'], ['app', 'docs/seguridad.md'], ['app', 'docs/metricas.md'], ['app', 'docs/finops.md'],
  ['infra/plataforma', 'docs/endurecimiento.md'], ['infra/plataforma', 'docs/slo.md'],
  ['infra/plataforma', 'docs/recuperacion.md'], ['infra/plataforma', 'docs/alta-disponibilidad.md'],
  ['infra/terraform', 'README.md'], ['infra/gitops', 'README.md'],
];

const id = (proyecto: string) => `projects/${encodeURIComponent(`${G}/${proyecto}`)}`;
const texto = (b64: string) => new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
const limpio = (s: string) => s.replace(/[^A-Za-z0-9]+/g, '-').toLowerCase();

mkdirSync('sitio', { recursive: true });
const indice: string[] = [];
const faltan: string[] = [];

for (const [proyecto, ruta] of PAGINAS) {
  const archivo = await rest(`${id(proyecto)}/repository/files/${encodeURIComponent(ruta)}?ref=main`);
  if (!archivo) { faltan.push(`${proyecto}/${ruta}`); continue; }
  const { web_url } = await rest(id(proyecto));
  const base = `${web_url}/-/blob/main/${ruta}`;
  // Los enlaces relativos solo valen dentro de su repositorio: se llevan a él.
  const cuerpo = texto(archivo.content).replace(/\]\((?!https?:|#|mailto:)([^)\s]+)\)/g, (_, r) => `](${new URL(r, base)})`);
  const nombre = limpio(`${proyecto}-${ruta.replace(/\.md$/, '')}`);
  writeFileSync(`sitio/${nombre}.md`, `${cuerpo}\n\n---\n\nFuente: [${proyecto}/${ruta}](${base}), commit ${archivo.last_commit_id.slice(0, 8)}.\n`);
  indice.push(`- [${proyecto} · ${ruta}](${nombre}.html)`);
}

const adr = (await rest(`${id('app')}/wikis?with_content=1`) ?? []).filter((p: any) => /^adr-/i.test(p.slug));
for (const p of adr) writeFileSync(`sitio/${limpio(p.slug)}.md`, p.content);

const estado = existsSync('estado.md') ? readFileSync('estado.md', 'utf8') : 'La auditoría no ha dejado resultado.';
writeFileSync('sitio/index.md', ['## Estado', '', estado, '## Documentación', '', ...indice, '',
  '## Decisiones', '', ...adr.map((p: any) => `- [${p.title}](${limpio(p.slug)}.html)`), ''].join('\n'));

console.log(`${indice.length} páginas y ${adr.length} decisiones`);
// Una página que falta es un enlace roto que nadie ha visto: el job se pone en rojo.
if (faltan.length) { console.error(`Faltan: ${faltan.join(', ')}`); process.exitCode = 1; }
```

En `.gitlab-ci.yml`, añade `sitio` al final de `stages` y estos cuatro jobs:

```yaml
probar-capas:
  stage: test
  script:
    - node --experimental-strip-types --test test/capas.test.ts
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $CI_PIPELINE_SOURCE == "push"

auditar-capas:
  stage: operar
  needs: []
  script:
    - node --experimental-strip-types src/auditar-capas.ts
  artifacts:
    paths: [capas.json, estado.md]
    when: always
    expire_in: 90 days
  rules:
    - if: $CI_PIPELINE_SOURCE =~ /^(schedule|chat|web|api)$/ && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH

reunir-documentacion:
  stage: sitio
  needs: [auditar-capas]
  script:
    - node --experimental-strip-types src/sitio.ts
  artifacts:
    paths: [sitio]
    expire_in: 1 day
  rules:
    - if: $CI_PIPELINE_SOURCE =~ /^(schedule|web|api)$/ && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: always      # el estado se publica también cuando es malo

pages:
  stage: sitio
  needs: [reunir-documentacion]
  image:
    name: ${CI_DEPENDENCY_PROXY_GROUP_IMAGE_PREFIX}/pandoc/minimal:3.11.0-alpine@sha256:edf90018a75c1abb234584b6009043c8ad70b9bca44f919085eaf366858cbbd6
    entrypoint: [""]
  script:
    - mkdir -p public
    - |
      for f in sitio/*.md; do
        n=$(basename "$f" .md)
        pandoc -s --toc --metadata lang=es --metadata title="Plataforma · $n" "$f" -o "public/$n.html"
      done
  pages: true
  artifacts:
    paths: [public]
  rules:
    - if: $CI_PIPELINE_SOURCE =~ /^(schedule|web|api)$/ && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
```

Dos detalles:

- `when: always` en `reunir-documentacion`: el sitio se publica también con la auditoría en rojo.
- `pages` va aparte porque la imagen de pandoc no trae Node.

Antes de fusionar, cierra el acceso: *Settings → General → Visibility → Pages*, *Only project members*.

```bash
curl -s --request PUT "$API/projects/$PA" -H "$H" --data pages_access_level=private | jq -r .pages_access_level
git add -A && git commit -S -m "feat: auditar las capas y publicar la documentación"
git push -u origin capas -o merge_request.create -o merge_request.target=main
```

Fusiona cuando `probar-capas` esté en verde, y lanza la primera ejecución:

```bash
curl -s --request POST "$API/projects/$PA/pipeline" -H "$H" --data ref=main | jq -r .web_url
```

**Verifica**: el log de `auditar-capas` dice cuántas se cumplen. Es probable que alguna no:

```text
Capas: 8 de 9 se cumplen
✗ S21 No hay incidencias abiertas
```

Y el sitio, en *Deploy → Pages*: la portada con la tabla de estado, los documentos y los ADR. Al pie de cada página, su repositorio y su commit. En una ventana privada, GitLab te pide entrar.

---

## Paso 4: Cada noche

**Por qué**: ya tienes una programación diaria de la Semana 17. Los jobs nuevos corren en ella sin tocar nada.

Arregla lo que haya salido en rojo y ejecuta la programación a mano (*Build → Pipeline schedules → Run*).

**Verifica**:

```bash
curl -s -H "$H" "$API/projects/$PA/pipelines?source=schedule&per_page=1" | jq -c '.[0] | {id, status}'
```

`success`. Desde el chat, `run auditar-capas` devuelve el resumen al canal por la sección `chat_reply` de la Semana 17. Solo cuando está en verde: si el job falla, al canal llega el aviso del fallo y el detalle está en la portada del sitio.

Ahora rómpelo. Abre una incidencia de prueba en `infra/plataforma`, vuelve a lanzar la programación y mira la portada del sitio. Ciérrala y repite.

---

## ✅ Resultado esperado

- [ ] Nueve reglas con sus pruebas
- [ ] La auditoría en rojo una vez, y la última en verde
- [ ] El sitio publicado, solo para miembros, con la fuente de cada página
- [ ] Todo en la programación diaria

---

## 🧯 Si algo sale mal

| Síntoma | Causa | Solución |
|---|---|---|
| `?` en una regla | El bot no puede leerlo, o no existe | El log dice si es `403`; con `404`, comprueba la ruta con tu token |
| `AUDITOR_TOKEN no ha llegado` | Pipeline fuera de `main`, o el token ha caducado | Lánzalo en `main`; si caducó, rótalo y cambia la variable |
| `Faltan: app/docs/…` | Ese documento no existe o tiene otro nombre | Corrige `PAGINAS`, o escribe el documento |
| Las reglas periódicas en ✗ tras unos días sin encender la máquina | Es verdad: no han corrido | Deja que corran y repite |
| `pages` falla al bajar la imagen | Lanza el pipeline una cuenta administradora sin 2FA | Activa su 2FA (Semana 20) |

---

## 🔗 Navegación

| Anterior | Siguiente |
|---|---|
| [Práctica 02 — La v1.0.0](02-la-v1-0-0.md) | [Práctica 04 — El ensayo de la defensa](04-el-ensayo-de-la-defensa.md) |
