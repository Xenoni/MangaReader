# Seguridad

## Cómo avisar de un problema

Avisa en privado, desde GitHub: **Security › Report a vulnerability** en este repositorio. No abras
un issue público para esto.

Cuenta qué parte está afectada (la app, el núcleo `MangaCore`, el formato de fuentes, el CI), qué
podría hacer un atacante y cómo reproducirlo. El proyecto lo mantiene una sola persona en su tiempo
libre, así que la respuesta puede tardar algo. El arreglo sale en la siguiente versión y se te
menciona, salvo que prefieras que no.

Solo se da soporte a la última versión.

## Qué entra

- El código de la app (`Sources/MangaReader`) y del núcleo (`Sources/MangaCore`): red, lectura de
  HTML y JSON, archivos de fuentes importadas, descargas y biblioteca.
- El workflow de GitHub Actions y los IPA publicados en las versiones (Releases).

No entran: las webs de las que lee la app, las fuentes que publiquen otras personas, xtool, SideStore,
AltStore ni iOS.

## Lo que conviene saber

- **Instala solo IPA de las versiones de este repositorio.** Los compila GitHub Actions a partir de
  una etiqueta y llevan una atestación de origen. Puedes comprobarla con:

  ```bash
  gh attestation verify MangaReader-vX.Y.Z.ipa --repo Xenoni/MangaReader
  ```

  y la suma con `sha256sum -c SHA256SUMS`. El IPA no va firmado: lo firma con tu Apple ID la
  herramienta con la que lo instalas.
- **Una fuente importada decide a qué servidores se conecta la app.** Importa solo archivos de gente
  de confianza. Qué puede y qué no puede hacer una fuente, y los límites que aplica la app, están en
  [docs/FUENTES.md](docs/FUENTES.md#seguridad-qué-puede-hacer-una-fuente-importada).
