# Used by "paste_actions filter" in kitty.conf: copied files are pasted as their paths.
import os
import shlex
from urllib.parse import unquote


def filter_paste(text: str) -> str:
    lines = text.split()
    if not lines or not all(line.startswith('file:///') for line in lines):
        return text
    paths = [unquote(line[len('file://'):]) for line in lines]
    if not all(map(os.path.exists, paths)):
        return text
    return ' '.join(map(shlex.quote, paths))
