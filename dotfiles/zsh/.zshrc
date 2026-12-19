# NukaOS Zsh Configuration (<50ms cold start via static antidote bundle)

# History
HISTFILE="${HOME}/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt APPEND_HISTORY SHARE_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_SPACE HIST_REDUCE_BLANKS
setopt AUTO_CD INTERACTIVE_COMMENTS

# Keybindings (Emacs + word jump)
bindkey -e
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^[[3~' delete-char

# Completion cache (rebuild compdump at most once per day)
autoload -Uz compinit
if [[ -f "${HOME}/.zcompdump" ]] && [[ -z ${HOME}/.zcompdump(#qN.mh+24) ]]; then
  compinit -C
else
  compinit
fi
zstyle ':completion:*' menu no
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

# Static Antidote Plugin Bundle (zero runtime git/network overhead)
_nuka_plugins_txt="${HOME}/.config/zsh/plugins.txt"
_nuka_plugins_zsh="${HOME}/.cache/zsh/plugins.zsh"
if [[ -f /usr/share/zsh-antidote/antidote.zsh && -f "${_nuka_plugins_txt}" ]]; then
  mkdir -p "${HOME}/.cache/zsh"
  if [[ ! -f "${_nuka_plugins_zsh}" || "${_nuka_plugins_txt}" -nt "${_nuka_plugins_zsh}" ]]; then
    source /usr/share/zsh-antidote/antidote.zsh
    antidote bundle < "${_nuka_plugins_txt}" >| "${_nuka_plugins_zsh}"
  fi
  source "${_nuka_plugins_zsh}"
fi
unset _nuka_plugins_txt _nuka_plugins_zsh

# Prompt & Modern CLI Tools
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh)"

# Clean Aliases (including 3D Nuka logo fetch for both fastfetch & neofetch)
command -v eza >/dev/null 2>&1 && alias ls='eza --icons --group-directories-first' && alias ll='eza -la --icons --group-directories-first' && alias lt='eza --tree --level=2 --icons'
command -v bat >/dev/null 2>&1 && alias cat='bat --paging=never'
command -v nuka-fetch >/dev/null 2>&1 && alias fastfetch='nuka-fetch' && alias neofetch='nuka-fetch'

alias theme-dark='nuka-theme apply --mode dark'
alias theme-light='nuka-theme apply --mode light'
alias theme-toggle='nuka-theme apply --toggle'
alias proxy-status='nuka-proxy status'
alias snapshots='limine-snapper-list'

# Local user overrides
[[ -f "${HOME}/.zshrc.local" ]] && source "${HOME}/.zshrc.local"
