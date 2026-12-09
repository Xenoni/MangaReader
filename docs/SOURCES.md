# Importable sources

A **source** is a `.json` file that tells the app how to read a manga site. You import it from **Settings → Imported sources** (file, https link or clipboard) and it shows up in the Browse picker. There are two kinds:

- **`json`**: for APIs that answer with JSON. Templates: `docs/example-mangadex.json` and `docs/example-json-paged.json` (chapters spread over pages with `paged`, and a compound id `49/my-series` whose parts are used separately in the addresses).
- **`html`**: for regular web pages, read with CSS selectors and regular expressions. Templates: `docs/example-html.json`, `docs/example-html-headers.json` (with `imageHeaders` and ids containing a slash) and `docs/example-html-generated.json` (chapters spread over several pages with `paged` or generated with `count`/`generate`, and ids containing `?` and `&`). See the "HTML sources" section below.

The app only ships with **MangaDex** built in. The `docs/example-*.json` files are templates for writing your own: the `html` ones and the paged one point to `example.org` domains, so they don't work as they are; `docs/example-mangadex.json` does work (it uses MangaDex's public API with a different `id`).

This repository doesn't publish sources for specific sites. If you write one, share it yourself as a separate file and make sure the site allows this use.

What it **doesn't** do: run JavaScript or get past bot protection. Every address must be **https**.

## Will this site work? A 10-second test

Before writing anything, request a page from the site in a terminal, just as the app would:

```bash
curl -s -o /dev/null -w "%{http_code}  %{size_download} bytes\n" -A "MangaReaderPersonal/1.0" https://site.example/
```

- `200` with plenty of bytes: the site lets the app in. Go ahead.
- `403`, `503`, or a "Just a moment…" page: the site blocks apps. Nothing can be done about it from a source file.
- If the page arrives empty (almost no text, only scripts), the site draws its content with JavaScript and won't work either.

For images, also try a page image address without a `Referer`: `curl -s -o /dev/null -w "%{http_code}\n" "https://…/1.jpg"`.

## Structure

```json
{
  "id": "my-source",
  "name": "My source",
  "type": "json",
  "baseURL": "https://api.example.org",
  "headers": { "Accept": "application/json" },
  "pageSize": 20,
  "pageStart": 1,
  "popular":  { ... },
  "search":   { ... },
  "chapters": { ... },
  "pages":    { ... }
}
```

| Field | Required | What it is |
|---|---|---|
| `id` | yes | Lowercase letters, digits and hyphens (2 to 40). Can't be `mangadex`. Importing another file with the same `id` updates it. |
| `name` | yes | The name you'll see in the app. |
| `type` | no | `json` (default) or `html`. |
| `baseURL` | yes | Must start with `https://`. Relative addresses are appended to it. |
| `headers` | no | Extra headers for requests to the API or the web pages. |
| `imageHeaders` | no | Headers for requesting images (covers and pages), which usually live on another server. Many sites only serve them with their own `Referer`: `{ "Referer": "https://site.com/" }`. Test it with `curl -e https://site.com/ -o /dev/null -w "%{http_code}\n" <image>`: if it gives 403 without `-e` and 200 with it, you need it. |
| `pageSize` | no | Items per page (for `{offset}`). Defaults to 20. |
| `pageStart` | no | Number of the first page (for `{page}`). Defaults to 1. |
| `popular` | yes | The list shown when you open Browse. |
| `search` | no | Text search. Without it, the source can't search. |
| `chapters` | yes | A manga's chapters. |
| `pages` | yes | A chapter's images. |

## How values are read

Each field (`id`, `title`, `cover`...) can be:

- **A path** into the response: `"attributes.title"`, `"data.0.name"`.
- **A template** with paths in braces: `"https://cdn.example.org/{id}/{cover}.jpg"`.
- **Several options**: `["attributes.title.es", "attributes.title.en"]`. The first one that exists is used.

Path rules:

- `a.b.c` goes into keys; `list.0.name` takes element 0 of an array.
- `relationships[type=cover_art].attributes.fileName` takes the first element of `relationships` whose `type` field is `cover_art`.
- `.` is the current element; `$.` starts from the whole response (`{$.baseUrl}`).
- An empty or `null` value counts as "doesn't exist". If a template uses a path that doesn't exist, that option fails and the next one is tried.

## Variables in addresses (`url`)

| Variable | Where | Value |
|---|---|---|
| `{page}` | popular, search | Page number (starts at `pageStart`). |
| `{offset}` | popular, search | `(page - 1) × pageSize`. |
| `{query}` | search | The search text, already encoded. |
| `{id}` | chapters | The manga's ID. |
| `{page}` | chapters | Only with `"paged": true`: 1, 2, 3… |
| `{idRaw.1}`, `{idRaw.2}`… | chapters, pages | If the ID contains slashes (for example `49/my-series`), its parts: `{idRaw.1}` is `49` and `{idRaw.2}` is `my-series`. `{id.N}`, `{mangaID.N}` and `{mangaIDRaw.N}` work too. Useful when the site wants the number in one place and the series name in another: build the manga ID with a template (`"id": "{id}/{slug}"`) and take what you need from it. If the ID doesn't have that part, the request fails with "invalid address". |
| `{id}`, `{mangaID}` | pages | The chapter's and the manga's ID. |
| `{idRaw}`, `{mangaIDRaw}` | chapters (`{idRaw}`), pages | The same as `{id}` and `{mangaID}` but not encoded. Useful when the ID already contains `?`, `&` or `=` (for example `romance/series/list?title_no=5606`) and must go into the address as is. |

## Sections

**Speed (HTML only)**: `popular`, `search` and `chapters` accept `scope`, a regular expression that trims the page text before it's read with selectors (its first group is used, or the whole match). On heavy pages, reading only the list's block, for example `<ul id=\"list\"[\\s\\S]*?</ul>`, is much faster. If the block isn't there, an empty page is read. Manga repeated within the same page are shown only once.

**`popular` and `search`**: `url`, `firstURL` (optional: a different address for the first page, for example `/manga` when the following ones are `/manga/page/{page}`), `list` (path to the list; empty if the response is already the list), `id`, `title` (required) and `cover`, `summary`, `status` (optional).

**`chapters`**: `url`, `list`, `id` (required) and `number`, `volume`, `title`, `language`, `date` (optional). `dateFormat`: `iso8601` (default), `unix`, `unixMillis` or a pattern with the year, such as `MMM-dd-yyyy` (English dates, UTC time). `paged`: set it to `true` if the site or API spreads chapters over several pages; `url` must contain `{page}` and the app requests 1, 2, 3… (4 at a time) until a page brings no new chapters, up to 200 pages (many sites repeat the last page if you ask for one that doesn't exist, and that's how the end is detected). `totalPages` (JSON only, with `paged`): path to the number of pages in the first response (for example `meta.totalPages`); that way exactly the pages needed are requested, instead of moving forward until one comes back empty. `count` and `generate` (HTML only, used together and with `paged`): if the first page says how many chapters there are (`count`, a field such as `#list > li@data-episode-no`) and chapter addresses follow a pattern, the app builds the list 1…N with a single request instead of walking every page, which matters for long series. `generate.match` is a regular expression that must match the whole manga ID and `generate.id` is the chapter ID template, with `$1`, `$2`… for the groups of `match` and `{n}` for the number; each chapter gets that number. If the total can't be read or the ID doesn't fit, the pages are walked as usual. `order`: `asc` if the API returns the oldest chapter first (default) or `desc` if it returns the newest first. A chapter's `id` only has to be unique within its manga (it can be `c3`): the app prefixes it with the manga's ID on its own, so two manga with a "Ch. 3" don't get mixed up.

**`pages`**: `url`, `list` (the list of images) and `page` (how to get each one's URL; defaults to `"."`, that is, the element itself).

## How to create a source for another site

1. Open the site's API address in the browser and copy a sample response for each step: popular list, search, a manga's chapters and a chapter's pages.
2. With those four responses, write the file (or give them to Claude to draft it).
3. Import it. If something fails, the error message says which field to fix; if the list comes out empty, check `list` and `id`/`title`.

## HTML sources

With `"type": "html"` the file has the same sections, but instead of JSON paths you write **CSS selectors**:

- `list` (required in `popular`, `search` and `chapters`): selector for each list item, for example `#book_list > div.item`.
- Each field is written `selector@attribute => regular expression`, and all three parts are optional:
  - `h3.title a` → text of the first matching element.
  - `.wrap_img img@src` → value of the `src` attribute.
  - `@href` → attribute of the list item itself.
  - `a@href => /manga/([^/?#]+)` → keeps what the first parenthesis captures. Handy for pulling an identifier out of an address.
  - Special attributes: `text` (default), `html` and `own` (the element's own text, without its children).
  - Several options can be given in a list; the first one that exists is used.
- Relative addresses are completed with `baseURL`. If a regular expression finds nothing, the field counts as empty.
- **`pages`**: either `list` + `page` (image selector; defaults to `@src`), or `regex`, a regular expression that finds the addresses inside the page text, for when they're inside a script. `scope` (optional) narrows the text first: its first group is used. Images come out in the order they appear, without repeats.
- The identifiers you extract must be short enough to go in an address: for example `test-story.4792` for the manga and `c147` for the chapter, with `"url": "/manga/{mangaID}/{id}"` in `pages`.

In a JSON file backslashes must be doubled: `\\d` for `\d`, and `\"` for a quote.

## Security: what an imported source can do

Only import files from people you trust: the source decides which servers the app connects to.

- **What it can do:** connect to any https server its author chooses. That server sees your IP address and what you search for or read with that source, just as if you visited its website.
- **What it can't do:** run code (there's no JavaScript or WebView), read your files or the app's, use addresses that aren't https, or see what you do with other sources.
- Importing a file with the same `id` as a source you already have **replaces** it, but the app asks for confirmation first and warns you if the new version connects to different servers.
- The app **doesn't use cookies**: it neither stores nor sends them, so a site can't follow you from one source to another. If a site only works with cookies, it won't work (the `curl` test above doesn't use them either).

When importing, the app rejects anything that could be used to harm it:

| What | Limit |
|---|---|
| Source file | 200 KB |
| `headers` and `imageHeaders` | 10 each; valid HTTP names; values up to 1000 characters with no line breaks. `Cookie`, `Authorization`, `Proxy-Authorization`, `Host`, `Connection`, `Content-Length`, `Transfer-Encoding`, `Upgrade`, `TE`, `Keep-Alive` and `Expect` aren't allowed |
| Regular expressions | 300 characters. A repeated group that is itself repeated without limit, such as `(a+)+` or `(?:.*,)*`, isn't accepted, because it can freeze the app on some pages: use `[^,]*` or similar |

And when using it, the app discards responses that are too large: 16 MB per HTML page or JSON response, 32 MB per chapter image and 8 MB per cover. Images are measured before decoding: those over 200 megapixels or over 100,000 px on a side are rejected, and large ones are scaled down (pages to at most 2048 px wide and 48 MP; covers to 800 px and 2 MP), so long vertical strips still read well.
