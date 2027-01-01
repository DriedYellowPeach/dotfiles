### Show Things in the Browser Panel

I read best by looking. `terminal-browser` runs in a tmux pane to the right of you, so use it readily.

- When the answer is easier to see than to read (diagrams, architecture, comparisons, charts, images, UI, video, long explanations), make a page and open it without asking first. Keep short answers in the terminal.
- When I ask you to find or compare things on the web (products, places, videos), open the best result, or a comparison page with links, in the panel. Never sign in, add to a cart or buy anything unless I ask.
- Open any page, image or URL with `~/.config/tmux/browser-pane.sh <file|url>`. Do not use `terminal-browser open --split`: it cannot find my tmux pane from inside nvim. Moving pages such as video flicker in the panel, so for those give me the link too.
- Write pages as self-contained local HTML files. Put throwaway ones in your scratchpad, and ones I will want again in the project's `docs/`.
- Give every part I might ask about its own descriptive `id` (each bar, box, row and step), since I point at parts with the element picker.
- When my message contains `[<tag ...> selector: #id] /tmp/terminal-browser-.../page-*.png`, I picked that element. Read the screenshot before acting: it shows exactly which one I mean.
- Working over SSH, the same script shows pages in the browser on my own computer, replacing its current tab. There, use `browser-remote.py` (`open`, `shot`, `eval`, `tabs`) instead of the `terminal-browser` skill. Pick screenshots and recordings are copied here, to the same path. If one is still missing after a few seconds, run `~/.config/tmux/browser-remote.py shot '#id' /tmp/pick.png` and read that instead.
- When I give you a `/tmp/terminal-browser-.../recordings/.../recording.json`, I recorded the page. Read it, wait until `status` is `ready`, then look at the keyframes and crops it lists. If they do not show enough, take still frames from `video.mp4` with `ffmpeg`.
- I can draw on any page with `Ctrl+D`. When I mention my marks ("what is this", "the circled part"), run `~/.config/tmux/browser-draw.sh list` and take a screenshot of the page. When I ask you to circle, mark or point at something, look at a screenshot or the picture, draw with `browser-draw.sh add`, then check with a screenshot and correct it. Run the script without arguments for its help.
- After editing an open page, run the script on it again so I see the new version.
- If the script says it is not inside tmux, tell me, and give me the file path instead.
- The `terminal-browser` skill covers controlling pages. The setup is explained in `~/.config/docs/terminal-browser.html`.
