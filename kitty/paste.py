# Ctrl+Shift+V (see kitty.conf): a copied picture is saved to /tmp and its path is
# pasted. Everything else is pasted as usual; paste-actions.py handles copied files.
import hashlib
import os

from kittens.tui.handler import result_handler

KINDS = {'image/png': 'png', 'image/jpeg': 'jpg', 'image/webp': 'webp', 'image/gif': 'gif'}


def main(args):
    pass


@result_handler(no_ui=True)
def handle_result(args, answer, target_window_id, boss):
    window = boss.window_id_map.get(target_window_id)
    if window is None:
        return
    offered = boss.clipboard.get_available_mime_types_for_paste()
    kind = next((k for k in KINDS if k in offered), None)
    # Programs that read the clipboard themselves get the picture, not a path.
    if kind is None or window.screen.paste_events or boss.clipboard.get_text():
        boss.paste_from_clipboard()
        return
    data = boss.clipboard.get_mime_data(kind)
    if not data:
        return
    # Named after its content, so pasting a picture twice gives the same file.
    path = f'/tmp/picture-{hashlib.sha256(data).hexdigest()[:8]}.{KINDS[kind]}'
    if not os.path.exists(path):
        with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'wb') as f:
            f.write(data)
    window.paste_with_actions(path)
