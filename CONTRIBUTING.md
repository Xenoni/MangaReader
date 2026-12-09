# Cómo contribuir

Gracias por el interés. Es un proyecto personal pequeño: antes de un cambio grande, abre un issue
para hablarlo.

## Reglas

- **Todo cambio pasa por un pull request** y lo revisa el mantenedor (ver `.github/CODEOWNERS`).
  La rama `main` no admite force push.
- **Los tests deben pasar:** `swift test` en Linux o macOS. Si cambias cómo se lee una web o una
  API, añade un test con una respuesta guardada (sin internet).
- **Sin dependencias nuevas** sin hablarlo antes. Las versiones están fijadas en `Package.swift`
  (versión exacta) y `Package.resolved` (commit).
- **Nada de secretos ni datos personales**: claves, certificados (`.p12`, `.mobileprovision`),
  correos o rutas de tu equipo. El CI revisa todo el historial con gitleaks; puedes hacer lo mismo
  antes de cada commit activando el hook:

  ```bash
  git config core.hooksPath .githooks   # necesita gitleaks instalado
  ```

- **Workflows de GitHub Actions:** solo acciones de GitHub (`actions/*`) fijadas a un commit
  completo, permisos de solo lectura salvo donde haga falta escribir, nada de
  `pull_request_target`, y las herramientas descargadas se comprueban con su SHA-256.
- **Fuentes nuevas incluidas en la app:** solo de sitios que permitan este uso (API pública con
  condiciones que lo admitan). Para cualquier otro sitio, publica tu fuente como archivo JSON aparte:
  la app permite importarla.

## Seguridad

Los problemas de seguridad no van en issues públicos: ver [SECURITY.md](SECURITY.md).
