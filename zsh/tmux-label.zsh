# tmux shows the running program above each split (pane-border-format in
# tmux.conf). Commands that end quickly would make that label blink, so it stays
# on "zsh" until a command has run for a second. Fast commands cost no tmux call.

# Only for the shell that owns the pane, not one inside nvim's terminal.
[[ -n $TMUX && -n $TMUX_PANE && $TTY == "$(tmux display -p -t $TMUX_PANE '#{pane_tty}' 2>/dev/null)" ]] || return 0

zmodload zsh/datetime
autoload -Uz add-zsh-hook
typeset -g _label_timer= _label_start=0

_label_idle() { tmux set -p -t $TMUX_PANE @idle 1 2>/dev/null }

_label_preexec() {
  _label_start=$EPOCHREALTIME
  sh -c 'sleep 1; exec tmux set -pu -t "$TMUX_PANE" @idle' </dev/null &>/dev/null &!
  _label_timer=$!
}

_label_precmd() {
  [[ -n $_label_timer ]] || return 0
  kill $_label_timer 2>/dev/null
  _label_timer=
  (( EPOCHREALTIME - _label_start > 0.9 )) && _label_idle
  return 0
}

_label_exit() { tmux set -pu -t $TMUX_PANE @idle 2>/dev/null }

add-zsh-hook preexec _label_preexec
add-zsh-hook precmd _label_precmd
add-zsh-hook zshexit _label_exit
_label_idle
