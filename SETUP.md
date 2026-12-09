# MangaReader – instalación y ejecución

Cómo compilar la app **desde Linux con xtool** e instalarla en el iPhone por USB. Guía probada en Fedora (Nobara).

Si solo quieres instalarla, no hace falta compilar: mira «Instalar» en el [README](README.md).

---

## Parte 1 — Preparar tu PC Linux (una sola vez)

### 1. Instalar Swift (6.3 o superior)

xtool exige Swift 6.3+ (según su documentación). La forma recomendada es `swiftly`:

```bash
curl -O https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz
tar zxf swiftly-$(uname -m).tar.gz
./swiftly init --quiet-shell-followup
. "${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
hash -r
swiftly install latest
swift --version
```

Si `swiftly init` avisa de dependencias que faltan en Fedora/Nobara, instálalas con `sudo dnf install ...` con la lista que te muestre.

### 2. Instalar xtool

```bash
curl -fL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o xtool
chmod +x xtool
sudo mv xtool /usr/local/bin/
xtool --help
```

Si el AppImage no abre por falta de FUSE: `sudo dnf install fuse fuse-libs`.

### 3. Descargar Xcode.xip (solo para extraer el SDK de iOS)

1. Entra con tu Apple ID (gratis) en <https://developer.apple.com/download/all/?q=Xcode>.
2. Descarga **Xcode 26.x `.xip`** desde el **navegador** (con `curl` no funciona).
3. Comprueba que es válido: `file ~/Descargas/Xcode_*.xip` debe decir `xar archive`.
   (Un archivo corrupto puede dejar `xtool setup` colgado.)
4. Necesitas varios GB libres para la extracción.

No instalas Xcode: xtool solo extrae el SDK de iOS del `.xip`.

### 4. Configurar xtool

```bash
xtool setup
```

- **Login:** elige la opción de contraseña (Apple ID) si no tienes cuenta de pago de Apple Developer. La opción de API key es para cuentas de pago.
- **SDK:** cuando te pida `Path to Xcode.xip`, pon la ruta del archivo. Espera a que termine.

Verifica con:

```bash
swift sdk list     # debe aparecer "darwin"
```

### 5. Conectar el iPhone por USB

```bash
sudo dnf install usbmuxd libimobiledevice
sudo systemctl enable --now usbmuxd
```

En el iPhone:

1. Conecta el cable y toca **Confiar** en el aviso.
2. **Ajustes → Privacidad y seguridad → Modo de desarrollador → activar** (pide reiniciar).

Comprueba que la PC lo ve:

```bash
xtool devices
```

---

## Parte 2 — Compilar y ejecutar en tu iPhone

```bash
cd MangaReader
```

1. **Edita `xtool.yml`** y cambia `bundleID` por uno único tuyo (ej. `com.tunombre.MangaReader`).
   Haz lo mismo en `project.yml` (`PRODUCT_BUNDLE_IDENTIFIER`) si vas a usar GitHub Actions.
2. Ejecuta:

```bash
xtool dev
```

Compila, firma con tu Apple ID, instala por USB y abre la app. **La primera compilación es lenta** y puede fallar una vez mientras se construyen los módulos del SDK: vuelve a lanzar el comando.

Otros comandos útiles:

```bash
xtool dev build            # solo compilar
xtool dev build --ipa      # generar un .ipa
xtool devices              # listar dispositivos
xtool uninstall            # desinstalar la app del iPhone
xtool auth login           # volver a iniciar sesión si falla la firma
```

**Primera vez en el iPhone:** si dice "Desarrollador no confiable":
**Ajustes → General → VPN y gestión de dispositivos → tu Apple ID → Confiar**.

**Cuenta gratuita:** la app caduca a los **7 días**. Para renovarla, conecta el iPhone y ejecuta otra vez `xtool dev`. Tus datos (biblioteca) se conservan al reinstalar encima.

---

## Parte 3 — Probar la lógica en Linux (sin iPhone)

La carpeta `Sources/MangaCore` no depende de SwiftUI, así que se prueba en tu PC:

```bash
swift test
```

Los tests usan respuestas de MangaDex guardadas en `Tests/MangaCoreTests/Fixtures.swift`, sin internet.
Cuando una fuente deje de funcionar, pega ahí la respuesta nueva y ajusta el parser.

La interfaz (`Sources/MangaReader`) solo se puede probar en el iPhone: no hay simulador ni previews desde Linux.

---

## Parte 4 — GitHub Actions

El workflow `.github/workflows/ci.yml` hace dos cosas en cada `push`:

| Job | Dónde corre | Qué hace |
|---|---|---|
| `test` | Linux | Ejecuta `swift test` |
| `build-ipa` | macOS | Genera un proyecto con XcodeGen, compila **sin firmar** y publica `MangaReader.ipa` |

### Configuración inicial

```bash
cd MangaReader
git init
git add .
git commit -m "Primer commit"
git branch -M main
git remote add origin https://github.com/TU_USUARIO/MangaReader.git
git push -u origin main
```

Crea antes el repositorio vacío en GitHub (puede ser **privado**; los minutos de macOS en repos privados cuentan x10 en el plan gratis).

### Descargar el IPA

1. En GitHub: pestaña **Actions** → último run → sección **Artifacts** → `MangaReader-ipa`.
2. Descomprime el `.zip` y obtendrás `MangaReader.ipa`.
3. También puedes lanzarlo a mano con **Run workflow** (`workflow_dispatch`).

### Instalar el IPA sin firmar desde Linux

El IPA de CI **no está firmado**, hay que firmarlo con tu Apple ID al instalarlo:

```bash
xtool install MangaReader.ipa
```

> No pude comprobar que `xtool install` acepte un IPA sin firmar y lo firme por ti. Si falla, alternativas: **Sideloader** (Linux) o **SideStore**, que firman e instalan IPAs sin firmar con un Apple ID.

### Cuándo usar cada vía

- **Día a día:** `xtool dev` en tu PC (más rápido, ves los errores al momento).
- **GitHub Actions:** para tener tests automáticos y como plan B si xtool falla.

---

## Estructura del proyecto

```
MangaReader/
├── Package.swift           # Paquete SwiftPM (targets MangaCore y MangaReader)
├── xtool.yml               # Config de xtool (bundleID)
├── project.yml             # Solo para CI (XcodeGen)
├── Sources/
│   ├── MangaCore/          # Lógica: modelos, protocolo Source, MangaDex, biblioteca
│   └── MangaReader/        # Interfaz SwiftUI: explorar, biblioteca, detalle, lector
├── Tests/MangaCoreTests/   # Tests con fixtures
└── .github/workflows/ci.yml
```

## Cómo añadir una fuente nueva

1. Crea `Sources/MangaCore/MiFuente.swift` con un `struct MiFuente: Source`.
2. Implementa `popular`, `search`, `chapters` y `pages`.
3. Regístrala en `SourceRegistry` (`Source.swift`).
4. Añade un fixture y un test en `Tests/MangaCoreTests`.

## Importar tus propias fuentes

En **Ajustes → Fuentes importadas → Importar fuente** puedes añadir un archivo `.json` (desde Archivos, un enlace https o el portapapeles) que describe cómo leer una API de manga. Las fuentes se guardan en `Documents/Sources/<id>.json` y aparecen en el selector de Buscar. El formato está explicado en `docs/FUENTES.md`, con un ejemplo en `docs/ejemplo-mangadex.json`.

Hay dos tipos de fuente: `json` (APIs) y `html` (páginas web leídas con selectores CSS; ejemplo en `docs/ejemplo-html.json`). Límites: solo https, sin JavaScript ni protecciones anti-bot (Cloudflare), y las imágenes se piden sin cabeceras personalizadas (algunos sitios exigen `Referer` y no cargarán). `docs/FUENTES.md` explica cómo comprobar con `curl` si un sitio sirve antes de escribir nada.

## Descargas en segundo plano

Al pulsar «Descargar», la app pide a iOS 26 una *tarea continuada* (`BGContinuedProcessingTask`): el sistema muestra su propio progreso y no suspende la app mientras baja capítulos. Para que funcione hace falta un archivo Info.plist con el identificador de la tarea:

```bash
BID=$(awk '/^bundleID:/{print $2}' xtool.yml)
sed -i "s/__BUNDLE_ID__/$BID/" MangaReader-Info.plist
grep -q '^infoPath:' xtool.yml || echo 'infoPath: MangaReader-Info.plist' >> xtool.yml
```

Si no se hace, la app sigue funcionando, pero solo con ~30 s extra al minimizar. En Descargas → «En curso» se ve qué modo está activo.
Si cambias el `bundleID`, repite el `sed` con el nuevo valor (el identificador debe empezar por él).

## Pendiente (siguientes pasos)

- Filtros de búsqueda (más nuevo, popular, A-Z, género).
- Aviso de capítulos nuevos.
- Respaldo de la biblioteca y tracking con AniList.
- Dynamic Island propia (Live Activity): necesita una extensión de widget.
