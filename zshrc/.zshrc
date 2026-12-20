# XDG base
export XDG_CONFIG_HOME="$HOME/.config"

# OS-specific paths & defaults
case "$OSTYPE" in
  darwin*)
    export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
    export PNPM_HOME="$HOME/Library/pnpm"
    ;;
  linux*)
    export PNPM_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/pnpm"
    ;;
esac

export PATH="$HOME/.local/bin:$PATH"

# pnpm
if [ -d "$PNPM_HOME" ]; then
  case ":$PATH:" in
    *":$PNPM_HOME:"*) ;;
    *) export PATH="$PNPM_HOME:$PATH" ;;
  esac
  if [ -d "$PNPM_HOME/bin" ]; then
    case ":$PATH:" in
      *":$PNPM_HOME/bin:"*) ;;
      *) export PATH="$PNPM_HOME/bin:$PATH" ;;
    esac
  fi
fi

# bun
export BUN_INSTALL="$HOME/.bun"
[ -d "$BUN_INSTALL/bin" ] && export PATH="$BUN_INSTALL/bin:$PATH"

# Go
export GOPATH="$HOME/go"
export PATH="$GOPATH/bin:$PATH"
command -v go >/dev/null 2>&1 && export GOROOT="$(go env GOROOT)"

# zinit plugin manager
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
if [ ! -d "$ZINIT_HOME" ]; then
  mkdir -p "$(dirname "$ZINIT_HOME")"
  git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi
source "${ZINIT_HOME}/zinit.zsh"

# Plugins
zinit light zsh-users/zsh-completions
zinit light Aloxaf/fzf-tab
zinit light zsh-users/zsh-autosuggestions
zinit light zsh-users/zsh-syntax-highlighting

# Snippets
zinit snippet OMZP::git
zinit snippet OMZP::sudo
[[ "$OSTYPE" == linux* ]] && [ -f /etc/arch-release ] && zinit snippet OMZP::archlinux
zinit snippet OMZP::aws
zinit snippet OMZP::kubectl
zinit snippet OMZP::kubectx
zinit snippet OMZP::command-not-found

# Extra completions (must be on fpath before compinit)
[ -d "$HOME/.docker/completions" ] && fpath=("$HOME/.docker/completions" $fpath)

autoload -Uz compinit && compinit
zinit cdreplay -q

[ -s "$BUN_INSTALL/_bun" ] && source "$BUN_INSTALL/_bun"

# NVM
export NVM_DIR="$HOME/.nvm"
if [[ "$OSTYPE" == darwin* ]]; then
  [ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh"
  [ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"
elif [ -s "/usr/share/nvm/init-nvm.sh" ]; then
  source /usr/share/nvm/init-nvm.sh
elif [ -s "$NVM_DIR/nvm.sh" ]; then
  \. "$NVM_DIR/nvm.sh"
fi

# History
HISTSIZE=5000
HISTFILE=~/.zsh_history
SAVEHIST=$HISTSIZE
HISTDUP=erase
setopt append_history
setopt share_history
setopt hist_ignore_space
setopt hist_ignore_all_dups
setopt hist_save_no_dups
setopt hist_ignore_dups
setopt hist_find_no_dups
setopt hist_expire_dups_first
setopt hist_verify

# Keybindings
bindkey -e
bindkey '^[[A' history-search-backward
bindkey '^[[B' history-search-forward

# Completion styling
# zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
# zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
# zstyle ':completion:*' menu no
# zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'
# zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'ls --color $realpath'

# Aliases & functions
alias ls='eza -lah --icons=always --group-directories-first --git --color=always'
alias reload-zsh="source ~/.zshrc"
alias edit-zsh="nvim ~/.zshrc"
alias fabric='fabric-ai'
if [[ "$OSTYPE" == darwin* ]]; then
  alias brew-update="brew update && brew upgrade && brew cleanup -s && brew doctor"
elif command -v pacman >/dev/null 2>&1; then
  alias pac-update="sudo pacman -Syu"
fi

inv() {
  local -a files
  files=("${(@f)$(fzf -m --preview='bat --color=always {}')}")
  (( ${#files[@]} )) && [[ -n "${files[1]}" ]] && nvim "${files[@]}"
}

# Shell integrations
command -v fzf >/dev/null 2>&1 && eval "$(fzf --zsh)"
command -v atuin >/dev/null 2>&1 && eval "$(atuin init zsh --disable-up-arrow)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init --cmd cd zsh)"
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"
command -v thefuck >/dev/null 2>&1 && eval "$(thefuck --alias fk)"

# Machine-local overrides and secrets (untracked)
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"
