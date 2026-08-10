# ================= ENVIRONMENT & PATH =================
# Variables de entorno globales
#set -gx NH_DARWIN_FLAKE "$HOME/.config/nix-darwin"
#set -gx NH_DARWIN_FLAKE "$HOME/.dotfiles-jj/nix-darwin/.config/nix-darwin"

# PATH moderno (fish_add_path evita duplicados automáticamente)
# fish_add_path /run/current-system/sw/bin  # Nix-darwi  # Nix-darwinn
#fish_add_path "$HOME/.nix-profile/bin"

# Homebrew (detecta shell y exporta set -gx automáticamente)
if command -q brew
    eval (/opt/homebrew/bin/brew shellenv)
end

# Nix daemon (Bass para compatibilidad con script Bash)
#if test -f '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
#    bass source '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
#end

# Límite de archivos abiertos
ulimit -n 4096

# ================= ALIASES & ABBREVIATIONS =================
# Abbreviations (se expanden al presionar espacio, solo interactivas)
abbr -a v nvim
# abbr -a dots 'git --git-dir=$HOME/.my-dotfiles --work-tree=$HOME'
# abbr -a gco "git checkout"

# Aliases (disponibles también en scripts/sesiones no interactivas)
#alias dots='git --git-dir=$HOME/.my-dotfiles --work-tree=$HOME'
# alias mr='mise run'

# ================= INTERACTIVE SESSIONS ONLY =================
if status is-interactive
    # Inicialización de herramientas
    mise activate fish | source
    atuin init fish --disable-up-arrow | source
    starship init fish | source
    zoxide init fish --cmd cd | source
    direnv hook fish | source
    carapace _carapace | source

    # Autocompletado de jj (dinámico)
    COMPLETE=fish jj | source

 end

