<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/banner-dark.svg">
    <img src="docs/media/banner-light.svg" width="100%" alt="MangaReader: lector de manga nativo para iPhone y iPad, con lectura sin conexión y fuentes importables. Se compila en Linux.">
  </picture>
</h1>

<p align="center">
  <a href="https://github.com/Xenoni/MangaReader/releases/latest"><img src="https://img.shields.io/github/v/release/Xenoni/MangaReader?sort=semver&label=release&color=3d3d3d" alt="Última versión"></a>
  <img src="https://img.shields.io/badge/iOS-17%2B-3d3d3d?logo=apple&logoColor=white" alt="Requiere iOS 17 o posterior">
  <img src="https://img.shields.io/badge/Swift-6-3d3d3d?logo=swift&logoColor=white" alt="Swift 6">
  <a href="https://github.com/Xenoni/MangaReader/actions/workflows/ci.yml"><img src="https://github.com/Xenoni/MangaReader/actions/workflows/ci.yml/badge.svg?branch=main" alt="Estado del CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Xenoni/MangaReader?color=3d3d3d" alt="Licencia MIT"></a>
</p>

<p align="center">
  <a href="https://github.com/Xenoni/MangaReader/releases/latest"><b>Descargar el último IPA</b></a>
  &nbsp;·&nbsp; <a href="docs/INSTALLATION.md">Guía de instalación</a>
  &nbsp;·&nbsp; <a href="docs/SOURCES.md">Formato de fuentes</a>
  &nbsp;·&nbsp; <a href="#compilar">Compilar en Linux</a>
  &nbsp;·&nbsp; <a href="README.md">English</a>
</p>

MangaReader es un lector de manga para iPhone y iPad hecho con SwiftUI. Permite explorar y buscar en
MangaDex, guardar una biblioteca, leer en vertical o por páginas y descargar capítulos para leerlos sin
conexión. Otros sitios se añaden con un archivo JSON que describe su API o sus páginas, sin programar. Toda
la app se compila en Linux con [xtool](https://github.com/xtool-org/xtool), así que no hace falta un Mac.

La interfaz está en inglés y en español, según el idioma del dispositivo. No hay cuentas, servidores ni
seguimiento propios: lo que guardas se queda en el dispositivo.

La documentación técnica (instalación detallada, formato de fuentes, compilación y arquitectura) está en
inglés; aquí tienes el resumen.

<p align="center">
  <img src="docs/media/screenshots/iphone-browse.webp" width="32%" alt="Pestaña Buscar con la fuente de demostración: cuadrícula con cuatro portadas originales">
  <img src="docs/media/screenshots/iphone-details.webp" width="32%" alt="Ficha de una serie: portada, estado y resumen, selector de idioma y lista de capítulos">
  <img src="docs/media/screenshots/iphone-reader.webp" width="32%" alt="Lector vertical en una página del capítulo de demostración, con el selector de modo arriba y los botones de anterior y siguiente abajo">
</p>
<p align="center">
  <img src="docs/media/screenshots/iphone-reader-paged.webp" width="32%" alt="Lector por páginas, de derecha a izquierda, en la primera página del capítulo de demostración, con el contador en 1 de 6">
  <img src="docs/media/screenshots/iphone-downloads.webp" width="32%" alt="Pestaña Descargas con dos capítulos guardados, su tamaño y el espacio total usado">
  <img src="docs/media/screenshots/iphone-settings.webp" width="32%" alt="Ajustes: interruptor de MangaDex, importación de fuentes, ahorro de datos y opciones de descarga">
</p>
<p align="center"><sub>iPhone en modo oscuro (interfaz en inglés). Buscar y el lector muestran la fuente de demostración; las portadas y los resúmenes de series de terceros están pixelados.</sub></p>

## Funciones

- **Lector** con tres modos: vertical (webtoon), páginas de derecha a izquierda y de izquierda a derecha.
  Zoom con los dedos hasta 4× y doble toque a 2,5×. Botones de capítulo anterior y siguiente, y número de
  página en el modo por páginas.
- **Biblioteca** con las portadas guardadas en el dispositivo. En los manga guardados, un capítulo queda
  marcado como leído al llegar a su última página.
- **Idioma de capítulos por manga**, elegido entre los que ofrece la fuente. Por defecto, el del
  dispositivo y después inglés. Los títulos también siguen el idioma del dispositivo si la fuente los
  traduce, como MangaDex.
- **Descargas**: desliza un capítulo para descargarlo (o desde él hasta el final), elige varios o baja
  los próximos 5, 10 o 25 sin leer. De 1 a 4 capítulos a la vez. Sin conexión, la lista muestra los
  capítulos descargados.
- **Descargas en segundo plano** en iOS 26 o posterior, con el progreso del sistema. En versiones
  anteriores, unos 30 segundos al salir de la app.
- **Ahorro de datos** para las imágenes de MangaDex.
- **Fuentes importables** en JSON o HTML, desde un archivo, un enlace https o el portapapeles. MangaDex
  viene incluida y lista los títulos calificados como seguros o sugerentes.

## Requisitos

Se instala en iOS o iPadOS 17.0 o posterior. Las descargas en segundo plano necesitan iOS 26 y un IPA
compilado con el SDK de iOS 26 (todas las versiones desde la v1.0.1). Se ha probado en un iPhone con
iOS 27.2 instalado con xtool. Todavía falta probarla en iPad, en iOS 17 a 25 y con SideStore o AltStore.
En iPhone funciona solo en vertical. Compilar en Linux genera una app de iOS normal; MangaReader no es una
app de escritorio para Linux.

## Instalación

Cada [versión](https://github.com/Xenoni/MangaReader/releases/latest) incluye un
`MangaReader-vX.Y.Z.ipa` sin firmar, que se firma con tu Apple ID al instalarlo con
[SideStore](https://docs.sidestore.io), [AltStore](https://faq.altstore.io) o
[xtool](https://github.com/xtool-org/xtool) (`xtool install MangaReader-vX.Y.Z.ipa` por USB). Con un Apple
ID gratuito la firma dura 7 días y solo puede haber 3 apps instaladas así a la vez. Para actualizar,
instala el IPA nuevo con la misma herramienta y el mismo Apple ID: se conservan la biblioteca, las
descargas y las fuentes. Si cambias de herramienta, puede instalarse una copia aparte y vacía. Los pasos
de cada método están en [docs/INSTALLATION.md](docs/INSTALLATION.md).

<details>
<summary><b>Comprobar la descarga</b></summary>

Los IPA los compila el [CI](.github/workflows/ci.yml) a partir de una etiqueta firmada, y cada versión
trae `SHA256SUMS` y una atestación de origen de GitHub. Con los dos archivos en la misma carpeta:

```bash
sha256sum -c SHA256SUMS
gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
```

La suma confirma que el archivo no ha cambiado desde que se publicó. La atestación, que necesita
[GitHub CLI](https://cli.github.com), confirma que lo compiló el workflow de este repositorio y desde qué
commit. Ninguna de las dos demuestra que el código esté libre de errores o vulnerabilidades.

</details>

## Fuentes importables

Una fuente es un archivo JSON que indica dónde pedir la lista de populares, las búsquedas, los capítulos
y las páginas, y cómo sacar cada dato de la respuesta. Las de tipo `json` leen una API; las de tipo
`html` leen páginas web con selectores CSS (mediante [SwiftSoup](https://github.com/scinfu/SwiftSoup)) y
expresiones regulares. Se importan en **Ajustes › Fuentes importadas**, y la app las valida antes de
guardarlas: solo https, 200 KB como máximo, cabeceras prohibidas como las cookies o las credenciales, y
expresiones regulares que no puedan bloquearla. Si una fuente nueva reemplaza a otra, la app lo pregunta
y avisa si se conecta a servidores distintos.

Una fuente es una descripción, no un programa: no ejecuta código, la app no ejecuta el JavaScript de los
sitios ni salta protecciones antibots, y no usa cookies. Como la fuente decide a qué servidores se conecta
la app, importa solo archivos de personas de confianza. El formato completo está en
[docs/SOURCES.md](docs/SOURCES.md), y en [docs/demo](docs/demo) hay una fuente de demostración con dibujos
originales. Este repositorio no publica fuentes de sitios concretos.

## Compilar

En Linux, xtool compila la app con el SDK de iOS extraído de Xcode, la firma con tu Apple ID y la instala
por USB. Necesitas Swift 6.3 o posterior, xtool, un `Xcode.xip` descargado de Apple (solo para extraer el
SDK; no se incluye nada del SDK en el repositorio), un Apple ID, y el dispositivo conectado por USB con el
modo de desarrollador activado. Todos los pasos están en [SETUP.md](SETUP.md).

```bash
git clone https://github.com/Xenoni/MangaReader.git
cd MangaReader
# Antes, cambia bundleID en xtool.yml por uno tuyo (ver SETUP.md).
xtool dev                # compila, firma, instala y abre la app
xtool dev build --ipa    # o solo genera un .ipa
swift test               # pruebas de MangaCore, en Linux o macOS
```

En macOS también se puede usar el proyecto de Xcode que genera [XcodeGen](https://github.com/yonaskolb/XcodeGen)
con `xcodegen generate`, como hace el CI. La lógica (`Sources/MangaCore`) se prueba en Linux sin
dispositivo ni red; las vistas SwiftUI solo se pueden probar en el dispositivo. La organización del código
se explica en [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Privacidad

La app no tiene analíticas, publicidad ni informes de errores, y su única dependencia es SwiftSoup. Se
conecta a la API y a los servidores de imágenes de MangaDex cuando la usas, y a los servidores de las
fuentes que importes, que ven tu IP y lo que consultas. La biblioteca, los ajustes, las fuentes, las
portadas y las descargas se guardan en las carpetas de la app en el dispositivo. Las notificaciones son
locales.

## Colaborar

Los errores y las ideas van en [Issues](https://github.com/Xenoni/MangaReader/issues), y los cambios en
[pull requests](https://github.com/Xenoni/MangaReader/pulls) que pasen `swift test`; las normas están en
[CONTRIBUTING.md](CONTRIBUTING.md). Ayuda mucho probar la app en iPad, en iOS 17 a 25 o con SideStore y
AltStore, corregir errores del lector o de las descargas, y traducir la interfaz (los textos están en
`Sources/MangaCore/Resources`). Los problemas de seguridad se avisan en privado, según
[SECURITY.md](SECURITY.md).

## Aviso

MangaReader es un lector: no aloja, sube ni distribuye manga, y este repositorio no contiene ninguno. Lo
que puedes leer depende de las fuentes que uses, y cada una está sujeta a las condiciones, licencias y
permisos de su proveedor. Comprobar que una fuente permite este uso corresponde a quien la escribe o la
importa. MangaReader no está afiliado a MangaDex ni a ningún otro sitio.

## Licencia

[MIT](LICENSE). Usa [SwiftSoup](https://github.com/scinfu/SwiftSoup) (MIT); ver
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). La app muestra ambas licencias en
**Ajustes › Acerca de › Licencias**.
