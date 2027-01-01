alias q='exit'
alias v='nvim'
alias vi='nvim'

# pacman alias
if (( $+commands[pacman] )); then
  alias pacup='sudo pacman -Syu'
  alias pacin='sudo pacman -S'
  alias pacadd='sudo pacman -S'
  alias pacrm='sudo pacman -Rns'
  alias pacfind='pacman -Ss'
  alias pacorphans='pacman -Qdtq'
fi

# Better ls command: eza
if (( $+commands[eza] )); then
  alias ls='eza --icons --group-directories-first --git'
  alias lt='eza --tree --level=2 --icons'
fi
alias ll='ls -alF'

if (( $+commands[bat] )); then
  alias cat='bat --paging=never'
  alias less='bat --paging=always'
fi

# Better cd command: zoxide
(( $+commands[zoxide] )) && alias cd='z'

# Have my open back (macOS has its own)
[[ $OSTYPE == linux* ]] && alias open='xdg-open'
true

# Show a picture in kitty, also inside tmux
(( $+commands[kitten] )) && alias icat='kitten icat'
