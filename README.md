# dotfiles

My Arch Linux and Hyprland setup. This repository is `~/.config` itself.

- Guide: open `docs/index.html` in a browser.
- To reuse one part, such as Neovim or the browser panel, follow its recipe in `docs/setup.html`.
- Something broke: check `docs/fixes.html` first.

## For agents

- Read `docs/index.html` for the map, then only the page you need.
- Copy only the part you were asked for. Ask before any `sudo` step, and before replacing files that already exist.
- After solving a new problem, add it to `docs/fixes.html`: what you see, cause, fix, where.
- This repository is public. Never commit keys, tokens or private data. `.githooks/pre-commit` stops commits that look like they contain some; turn it on once per clone with `git config core.hooksPath .githooks`.
