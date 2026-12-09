# Fuentes importables

Una **fuente** es un archivo `.json` que le explica a la app cómo leer un sitio de manga. Se importa desde **Ajustes → Fuentes importadas** (archivo, enlace https o portapapeles) y aparece en el selector de Buscar. Hay dos tipos:

- **`json`**: para APIs que responden JSON. Modelos: `docs/ejemplo-mangadex.json` y `docs/ejemplo-json-paginado.json` (capítulos paginados con `paged`, y un id compuesto `49/mi-serie` cuyas partes se usan por separado en las direcciones).
- **`html`**: para páginas web normales, leídas con selectores CSS y expresiones regulares. Modelos: `docs/ejemplo-html.json`, `docs/ejemplo-html-cabeceras.json` (con `imageHeaders` y ids con barra) y `docs/ejemplo-html-generado.json` (capítulos repartidos en varias páginas con `paged` o generados con `count`/`generate`, e ids que llevan `?` y `&`). Mira la sección «Fuentes HTML» más abajo.

La app solo trae **MangaDex** incluida. Los archivos `docs/ejemplo-*.json` son modelos para escribir las tuyas: los de tipo `html` y el paginado apuntan a dominios `example.org`, así que no funcionan tal cual; `docs/ejemplo-mangadex.json` sí funciona (usa la API pública de MangaDex con otro `id`).

Este repositorio no publica fuentes de sitios concretos. Si escribes una, compártela tú como archivo aparte y asegúrate de que el sitio permite este uso.

Qué **no** hace: ejecutar JavaScript ni pasar protecciones contra bots. Todas las direcciones deben ser **https**.

## ¿Sirve este sitio? Una prueba de 10 segundos

Antes de escribir nada, pide una página del sitio desde el terminal, igual que lo haría la app:

```bash
curl -s -o /dev/null -w "%{http_code}  %{size_download} bytes\n" -A "MangaReaderPersonal/1.0" https://sitio.example/
```

- `200` con muchos bytes: el sitio deja entrar a la app. Sigue adelante.
- `403`, `503`, o una página «Just a moment…»: el sitio bloquea a las apps. No hay nada que hacer desde un archivo de fuente.
- Si la página llega vacía (casi sin texto, solo scripts), el sitio dibuja el contenido con JavaScript y tampoco sirve.

Para las imágenes, prueba también una dirección de página sin `Referer`: `curl -s -o /dev/null -w "%{http_code}\n" "https://…/1.jpg"`.

## Estructura

```json
{
  "id": "mi-fuente",
  "name": "Mi fuente",
  "type": "json",
  "baseURL": "https://api.ejemplo.org",
  "headers": { "Authorization": "..." },
  "pageSize": 20,
  "pageStart": 1,
  "popular":  { ... },
  "search":   { ... },
  "chapters": { ... },
  "pages":    { ... }
}
```

| Campo | Obligatorio | Qué es |
|---|---|---|
| `id` | sí | Minúsculas, números y guiones (2 a 40). No puede ser `mangadex`. Importar otro archivo con el mismo `id` lo actualiza. |
| `name` | sí | Nombre que verás en la app. |
| `type` | no | `json` (por defecto) o `html`. |
| `baseURL` | sí | Debe empezar por `https://`. Las direcciones relativas se le añaden. |
| `headers` | no | Cabeceras extra para las peticiones a la API o a las páginas web. |
| `imageHeaders` | no | Cabeceras para pedir las imágenes (portadas y páginas), que suelen estar en otro servidor. Muchos sitios solo las sirven con un `Referer` suyo: `{ "Referer": "https://sitio.com/" }`. Pruébalo con `curl -e https://sitio.com/ -o /dev/null -w "%{http_code}\n" <imagen>`: si sin `-e` da 403 y con `-e` da 200, hace falta. |
| `pageSize` | no | Elementos por página (para `{offset}`). Por defecto 20. |
| `pageStart` | no | Número de la primera página (para `{page}`). Por defecto 1. |
| `popular` | sí | Lista que se muestra al abrir Buscar. |
| `search` | no | Búsqueda por texto. Sin esto, la fuente no busca. |
| `chapters` | sí | Capítulos de un manga. |
| `pages` | sí | Imágenes de un capítulo. |

## Cómo se leen los valores

Cada campo (`id`, `title`, `cover`...) puede ser:

- **Una ruta** en la respuesta: `"attributes.title"`, `"data.0.name"`.
- **Una plantilla** con rutas entre llaves: `"https://cdn.ejemplo.org/{id}/{cover}.jpg"`.
- **Varias opciones**: `["attributes.title.es", "attributes.title.en"]`. Se usa la primera que exista.

Reglas de las rutas:

- `a.b.c` entra en claves; `lista.0.nombre` toma el elemento 0 de un arreglo.
- `relaciones[type=cover_art].attributes.fileName` toma el primer elemento de `relaciones` cuyo campo `type` valga `cover_art`.
- `.` es el elemento actual; `$.` empieza desde la respuesta completa (`{$.baseUrl}`).
- Un valor vacío o `null` cuenta como «no existe». Si una plantilla usa una ruta que no existe, esa opción falla y se prueba la siguiente.

## Variables en las direcciones (`url`)

| Variable | Dónde | Valor |
|---|---|---|
| `{page}` | popular, search | Número de página (empieza en `pageStart`). |
| `{offset}` | popular, search | `(página - 1) × pageSize`. |
| `{query}` | search | El texto buscado, ya codificado. |
| `{id}` | chapters | ID del manga. |
| `{page}` | chapters | Solo con `"paged": true`: 1, 2, 3… |
| `{idRaw.1}`, `{idRaw.2}`… | chapters, pages | Si el ID lleva barras (por ejemplo `49/mi-serie`), sus partes: `{idRaw.1}` es `49` y `{idRaw.2}` es `mi-serie`. Valen también `{id.N}`, `{mangaID.N}` y `{mangaIDRaw.N}`. Sirven cuando la web pide por un lado el número y por otro el nombre de la serie: arma el ID del manga con una plantilla (`"id": "{id}/{slug}"`) y toma de él lo que haga falta. Si el ID no tiene esa parte, la petición falla con «dirección no válida». |
| `{id}`, `{mangaID}` | pages | ID del capítulo y del manga. |
| `{idRaw}`, `{mangaIDRaw}` | chapters (`{idRaw}`), pages | Lo mismo que `{id}` y `{mangaID}` pero sin codificar. Sirven cuando el ID ya trae `?`, `&` o `=` (por ejemplo `romance/serie/list?title_no=5606`) y debe ir tal cual en la dirección. |

## Secciones

**Rapidez (solo HTML)**: `popular`, `search` y `chapters` aceptan `scope`, una expresión regular que recorta el texto de la página antes de leerla con selectores (se usa su primer grupo, o toda la coincidencia). En páginas pesadas, leer solo el bloque de la lista, por ejemplo `<ul id=\"lista\"[\\s\\S]*?</ul>`, es mucho más rápido. Si el bloque no está, se lee una página vacía. Los mangas repetidos dentro de una misma página se muestran una sola vez.

**`popular` y `search`**: `url`, `firstURL` (opcional: dirección distinta para la primera página, por ejemplo `/manga` cuando las siguientes son `/manga/page/{page}`), `list` (ruta a la lista; vacío si la respuesta ya es la lista), `id`, `title` (obligatorios) y `cover`, `summary`, `status` (opcionales).

**`chapters`**: `url`, `list`, `id` (obligatorios) y `number`, `volume`, `title`, `language`, `date` (opcionales). `dateFormat`: `iso8601` (por defecto), `unix`, `unixMillis` o un patrón con el año, como `MMM-dd-yyyy` (fechas en inglés, hora UTC). `paged`: ponlo en `true` si la web o la API reparte los capítulos en varias páginas; `url` debe llevar `{page}` y la app pide 1, 2, 3… (de 4 en 4) hasta que una página no trae capítulos nuevos, máximo 200 páginas (muchas webs repiten la última página si pides una que no existe, y así se detecta el final). `totalPages` (solo JSON, con `paged`): ruta del número de páginas en la primera respuesta (por ejemplo `meta.totalPages`); así se piden justo las páginas que hacen falta, en vez de ir avanzando hasta que una venga vacía. `count` y `generate` (solo HTML, van juntos y se usan con `paged`): si la primera página dice cuántos capítulos hay (`count`, un campo como `#lista > li@data-episode-no`) y las direcciones de los capítulos siguen un patrón, la app arma la lista 1…N con una sola petición en vez de recorrer todas las páginas, lo que importa en series largas. `generate.match` es una expresión regular que debe coincidir con todo el ID del manga y `generate.id` es la plantilla del ID del capítulo, con `$1`, `$2`… para los grupos de `match` y `{n}` para el número; cada capítulo sale con ese número. Si el total no se puede leer o el ID no encaja, se recorren las páginas como siempre. `order`: `asc` si la API devuelve primero el capítulo más antiguo (por defecto) o `desc` si devuelve primero el más nuevo. El `id` del capítulo solo tiene que ser único dentro de su manga (puede ser `c3`): la app le antepone el ID del manga por su cuenta, para que dos mangas con un «Cap. 3» no se confundan.

**`pages`**: `url`, `list` (la lista de imágenes) y `page` (cómo sacar la URL de cada una; por defecto `"."`, o sea, el propio elemento).

## Cómo crear una fuente para otro sitio

1. Abre en el navegador la dirección de la API del sitio y copia una respuesta de ejemplo para cada paso: lista de populares, búsqueda, capítulos de un manga y páginas de un capítulo.
2. Con esas cuatro respuestas, escribe el archivo (o pásaselas a Claude para que lo redacte).
3. Impórtalo. Si algo falla, el mensaje de error dice qué campo corregir; si la lista sale vacía, revisa `list` e `id`/`title`.

## Fuentes HTML

Con `"type": "html"` el archivo tiene las mismas secciones, pero en lugar de rutas JSON se escriben **selectores CSS**:

- `list` (obligatorio en `popular`, `search` y `chapters`): selector de cada elemento de la lista, por ejemplo `#book_list > div.item`.
- Cada campo se escribe `selector@atributo => expresión regular`, y las tres partes son opcionales:
  - `h3.title a` → texto del primer elemento que coincide.
  - `.wrap_img img@src` → valor del atributo `src`.
  - `@href` → atributo del propio elemento de la lista.
  - `a@href => /manga/([^/?#]+)` → se queda con lo que captura el primer paréntesis. Útil para sacar un identificador de una dirección.
  - Atributos especiales: `text` (por defecto), `html` y `own` (texto propio, sin los hijos).
  - Se pueden dar varias opciones en una lista; se usa la primera que exista.
- Las direcciones relativas se completan con `baseURL`. Si una expresión regular no encuentra nada, el campo cuenta como vacío.
- **`pages`**: o bien `list` + `page` (selector de las imágenes; por defecto `@src`), o bien `regex`, una expresión regular que busca las direcciones dentro del texto de la página, para cuando están dentro de un script. `scope` (opcional) acota antes el texto: se usa su primer grupo. Las imágenes salen en el orden en que aparecen y sin repetirse.
- Los identificadores que saques deben ser lo bastante cortos para ir en una dirección: por ejemplo `historia-de-prueba.4792` para el manga y `c147` para el capítulo, con `"url": "/manga/{mangaID}/{id}"` en `pages`.

En un archivo JSON hay que escribir las barras invertidas dobles: `\\d` para `\d`, y `\"` para una comilla.

## Seguridad: qué puede hacer una fuente importada

Importa solo archivos de gente de confianza: la fuente decide a qué servidores se conecta la app.

- **Lo que sí puede:** conectarse a cualquier servidor https que elija su autor. Ese servidor ve tu dirección IP y qué buscas o lees con esa fuente, igual que si visitaras su web.
- **Lo que no puede:** ejecutar código (no hay JavaScript ni WebView), leer tus archivos ni los de la app, usar direcciones que no sean https, ni ver lo que haces con otras fuentes.
- Importar un archivo con el mismo `id` que una fuente que ya tienes la **reemplaza**, pero la app pide confirmación antes y avisa si la versión nueva se conecta a servidores distintos.
- La app **no usa cookies**: no las guarda ni las envía, así que un sitio no puede seguirte de una fuente a otra. Si un sitio solo funciona con cookies, no servirá (la prueba con `curl` de arriba tampoco las usa).

Al importar, la app rechaza lo que podría usarse para dañarla:

| Qué | Límite |
|---|---|
| Archivo de la fuente | 200 KB |
| `headers` e `imageHeaders` | 10 cada uno; nombres HTTP válidos; valores de hasta 1000 caracteres sin saltos de línea. No se permiten `Cookie`, `Authorization`, `Proxy-Authorization`, `Host`, `Connection`, `Content-Length`, `Transfer-Encoding`, `Upgrade`, `TE`, `Keep-Alive` ni `Expect` |
| Expresiones regulares | 300 caracteres. No se admite un grupo con repetición que a su vez se repita sin límite, como `(a+)+` o `(?:.*,)*`, porque puede bloquear la app en algunas páginas: usa `[^,]*` o similar |

Y al usarla, la app descarta respuestas demasiado grandes: 16 MB por página HTML o respuesta JSON, 32 MB por imagen de capítulo y 8 MB por portada. Las imágenes se miden antes de decodificarlas: se rechazan las de más de 200 megapíxeles o de más de 100 000 px de lado, y las grandes se reducen (páginas a 2048 px de ancho y 48 MP como mucho; portadas a 800 px y 2 MP), así que las tiras verticales largas se siguen leyendo bien.
