typeset -U path PATH  # Elimina duplicados en PATH

# ========== PATH y entorno ==========
# Evita errores si Homebrew no está instalado
if command -v brew >/dev/null; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

##export PATH=/run/current-system/sw/bin:$HOME/.nix-profile/bin:$PATH
# if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
#   . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
# fi

eval "$(~/.local/bin/mise activate zsh)"
eval "$(mise env)"

# Aumentar límite de archivos abiertos para Nix, fzf
ulimit -n 4096

# ========== Fix teclas ==========
bindkey "^[[3~" delete-char
bindkey '\C-z' undo

# ========== History ==========
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt share_history
setopt hist_ignore_dups
setopt hist_expire_dups_first
setopt hist_ignore_space
setopt extended_history

# ========== Autosuggestions ==========
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#f8f8f2,bg=#272822,bold"

# ========== zsh-abbr ==========
source /opt/homebrew/share/zsh-abbr/zsh-abbr.zsh

# Abbreviations strategy
source /opt/homebrew/share/zsh-autosuggestions-abbreviations-strategy/zsh-autosuggestions-abbreviations-strategy.zsh
export ZSH_AUTOSUGGEST_STRATEGY=(abbreviations history completion)

# ========== Syntax Highlighting ==========
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
ZSH_HIGHLIGHT_HIGHLIGHTERS=(main brackets pattern regexp cursor root)
ZSH_HIGHLIGHT_PATTERNS=('abbr *' 'fg=blue,bold')

# Regenerar el dump solo si cambia - Esto evita recargar completados innecesariamente
# Si no existe el dump, o si .zshrc fue modificado después del último dump, borra el caché viejo y genera uno nuevo.
setopt local_options no_nomatch  # Evita error si no hay archivos
if [[ ! -f ~/.zcompdump ]] || [[ ~/.zshrc -nt ~/.zcompdump ]]; then
  rm -f ~/.zcompdump*
fi

autoload -Uz compinit && compinit -d ~/.zcompdump
# Habilitar menú de selección en completado
zstyle ':completion:*' menu yes select search
zstyle ':completion:*' complete-options true

# ========== Funciones y extras ==========
[ -f "$HOME/.zsh_func" ] && source "$HOME/.zsh_func"
# ========== Carapace ==========
zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
zstyle ':completion:*' group-order 'main commands' 'alias commands' 'external commands'
source <(carapace _carapace)

# --- Autocompletacion dinamica para jujutsu
source <(COMPLETE=zsh jj)

case "$TERM_PROGRAM" in
    Ghostty)
        if [ -n "${GHOSTTY_RESOURCES_DIR}" ]; then
            source "${GHOSTTY_RESOURCES_DIR}/shell-integration/zsh/ghostty-integration"
        fi
        ;;
    cmux)
        if [ -n "${CMUX_SHELL_INTEGRATION_DIR}" ]; then
            source "${CMUX_SHELL_INTEGRATION_DIR}/cmux-zsh-integration.zsh"
        fi
        ;;
esac

## Variable para nh
#export nh_darwin_flake=/Users/dgarciar/.config/nix-darwin
# export NH_DARWIN_FLAKE="$HOME/.dotfiles-jj/nix-darwin/.config/nix-darwin"

# ========== Aliases ==========

eval "$(zoxide init zsh --cmd cd)"

# ========== Activación de autin ==========
eval "$(atuin init zsh --disable-up-arrow)"

# ========== Starship prompt ==========
eval "$(starship init zsh)"

eval "$(direnv hook zsh)"

# >>> llmtrim >>>
if command -v llmtrim >/dev/null 2>&1 && llmtrim _alive 2>/dev/null; then
    export HTTPS_PROXY="http://127.0.0.1:43117"
    export HTTP_PROXY="http://127.0.0.1:43117"
    export NO_PROXY="localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,169.254.0.0/16,fd00::/8,*.local"
    export no_proxy="localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,169.254.0.0/16,fd00::/8,*.local"
    export NODE_EXTRA_CA_CERTS="/Users/dgarciar/.llmtrim/ca.pem"
    export SSL_CERT_FILE="/Users/dgarciar/.llmtrim/ca-bundle.pem"
    export CURL_CA_BUNDLE="/Users/dgarciar/.llmtrim/ca-bundle.pem"
fi
#zsh llmtrim <<<
