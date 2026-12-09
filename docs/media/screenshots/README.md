# Screenshots

Real screenshots of the app, shown in the README gallery.

## Current set

| File | Screen |
|---|---|
| `iphone-library.webp` | Library with two saved series |
| `iphone-details.webp` | A series page with the chapter language picker and the chapter list |
| `iphone-downloads.webp` | Downloads with two saved chapters and the space used |
| `iphone-settings.webp` | Settings: sources, import, data saver, download options |

They were taken on an iPhone in dark mode, with the interface in English. The covers and the summary come
from MangaDex series, so they were pixelated before adding the files; nothing else in the screens was
changed. The images were resized to 720 px wide and converted to WebP without metadata.

## Still missing

- **The reader**, ideally the vertical mode on page 2 or 3 of the demo chapter with the controls
  showing (`iphone-reader.webp`). It's the screen people most want to see, and it shouldn't show pages
  of a commercial series.
- Optional: **Browse** with the demo source selected (`iphone-browse.webp`), a light-mode shot, and the
  paged reader on an iPad in landscape (`ipad-reader.webp`) if one is available.

Shots that use the demo source don't need any redaction, and they could later replace the current ones.

## Using the demo source

[`docs/demo`](../../demo) holds four made-up series with original covers and a six-page chapter, drawn
for this project and covered by its MIT license. The app reads the files from GitHub, so they need to be
on the `main` branch first. Then, on the device:

1. **Settings › Imported sources › Import source › From a link…** and paste
   `https://raw.githubusercontent.com/Xenoni/MangaReader/main/docs/demo/source.json`.
2. In **Browse**, pick **MangaReader demo** and save the series to the library with the heart.
3. Open **Night Platform**, read chapter 1 and download a couple of chapters.

Keep MangaDex covers and pages, notifications and anything personal out of the shots.

## Adding a screenshot

Take it with side button + volume up, copy it to a computer and convert it from the repository root:

```bash
magick IMG_0001.PNG -resize 720x -strip -quality 85 docs/media/screenshots/iphone-reader.webp
magick IMG_0010.PNG -resize 1600x -strip -quality 85 docs/media/screenshots/ipad-reader.webp
```

To pixelate an area first (for example a third-party cover), crop it, scale it down and back up with
nearest-neighbour sampling, and paste it back; any image editor's pixelate filter does the same. Then
add the file to the gallery in `README.md` and `README.es.md`, with an `alt` text that describes the screen.
