# For kitty on the Mac: lets Ctrl+B z in the remote tmux show its split full size.
# The remote tmux sends the user variable "tmux_zoom"; see remote-tmux.conf.
# Programs can only switch the zoom on and off with it.


def on_set_user_var(boss, window, data):
    if data.get("key") == "tmux_zoom" and data.get("value"):
        tab = window.tabref()
        if tab is not None:
            tab.toggle_layout("stack")
