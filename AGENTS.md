# Dotfiles (macOS M1)

Dotfiles gestionados con **jj** + **mise** + **Homebrew (Brewfile)**.

## Dotfiles con mise

- Se gestionan con `mise dot` (sección `[dotfiles]` de `mise/.config/mise/config.toml`). Ya NO se usa GNU Stow.
- Editar un archivo ya enlazado no requiere nada más.  
- Archivo nuevo: `mise dot add --source <ruta_en_el_repo> <destino>`.  
- Aplicar o revisar: `mise dot apply` · `mise dot status`.

## jj (control de versiones)

- Usa siempre **jj** para versionar, no `git` directo.  
- Evita `jj describe` o `jj squash` sin confirmación.  
- Para sincronizar:  
  - `jj commit -m "mensaje"`  
  - `jj bookmark move main --to @-`  
  - `jj git push --bookmark main`

## mise + Brewfile

- `mise/.config/mise/config.toml` define herramientas y tareas de bootstrap.  
- Comandos útiles:  
  - `mise install <tool>@latest` — instalar herramientas puntuales (ej. `jj`).  
  - `mise bootstrap --yes` — aplicar todas las herramientas declaradas en `mise.toml`.  
  - `mise run brewfile` — aplicar el Brewfile (`brew/.config/homebrew/Brewfile`).  
  - `mise run macos` — ejecutar tareas de configuración del sistema (ej. defaults, loginwindow).
  - `mise upgrade` — Actualiza todos los paquetes que gestiona mise

## Comportamiento del agente

- Pide confirmación antes de alterar archivos críticos del sistema.  
- Si no estás seguro de un flag de `jj` o `mise`, corre `--help` primero.  
- Sé conciso y responde corto.
