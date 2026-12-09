# MangaReader

Lector de manga para iPhone y iPad, escrito en Swift/SwiftUI y compilable **desde Linux** con
[xtool](https://github.com/xtool-org/xtool).

- Biblioteca, lector vertical o por páginas, descargas para leer sin conexión (también en segundo
  plano), idiomas de capítulo por manga y ahorro de datos.
- **Fuentes importables:** un archivo JSON describe cómo leer una API o una web (selectores CSS y
  expresiones regulares, sin código). Formato y ejemplos en [docs/FUENTES.md](docs/FUENTES.md).
- Solo trae **MangaDex** incluida, a través de su API pública.

> **La app no incluye ni aloja contenido.** Este repositorio no publica fuentes de sitios concretos:
> cada persona es responsable de las fuentes que importa y de que el sitio permita ese uso.

## Instalar

Cada versión publicada en [Releases](https://github.com/Xenoni/MangaReader/releases) trae un IPA
**sin firmar**, `SHA256SUMS` y una atestación de origen de GitHub Actions. Se firma al instalarlo con
tu Apple ID, por ejemplo con:

- **SideStore:** instala desde el propio iPhone y renueva la firma en segundo plano cada 7 días.
- **AltStore:** igual, renovando desde AltServer en un ordenador de la misma red.
- **xtool:** `xtool install MangaReader-vX.Y.Z.ipa` con el iPhone conectado por USB.

Con un Apple ID gratuito la app caduca a los 7 días si no se renueva; tus datos se conservan al
reinstalar encima. Antes de instalar, comprueba que el IPA es el publicado:

```bash
sha256sum -c SHA256SUMS
gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
```

## Compilar

Desde Linux con xtool, o en macOS: [SETUP.md](SETUP.md). La lógica (`Sources/MangaCore`) se prueba
en Linux sin iPhone:

```bash
swift test
```

## Seguridad y contribuciones

- Avisos de seguridad: en privado, según [SECURITY.md](SECURITY.md).
- Cómo contribuir: [CONTRIBUTING.md](CONTRIBUTING.md).

## Licencia

[MIT](LICENSE). Usa [SwiftSoup](https://github.com/scinfu/SwiftSoup) (MIT); ver
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). La app muestra ambas licencias en
**Ajustes › Acerca de**.
