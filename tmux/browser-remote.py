#!/usr/bin/env python3
"""Control terminal-browser on another computer, through an SSH tunnel.

    browser-remote.py open <file|url>            show a page in the current tab
    browser-remote.py shot [selector] [out.png]  screenshot the page or one part
    browser-remote.py eval <javascript>          run code in the page
    browser-remote.py tabs                       list open tabs

Runs where Claude runs (a container or server). Needs only Python 3.8+.
The tunnel is made from the computer with the screen:

    terminal-browser cdp --port 9222
    ssh -R 9222:127.0.0.1:9222 -L 8765:127.0.0.1:8765 you@container

9222 carries control to the browser. 8765 carries local files to it: only the
folders of pages that were opened are served, each under a random name.
Change the ports with BROWSER_REMOTE_PORT and BROWSER_REMOTE_FILES.
See docs/setup.html#remote.
"""
import base64, functools, http.server, json, os, secrets, socket, struct
import subprocess, sys, time, urllib.parse, urllib.request

PORT = int(os.environ.get("BROWSER_REMOTE_PORT", "9222"))
FILES = int(os.environ.get("BROWSER_REMOTE_FILES", "8765"))
STATE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "browser-remote")
FOLDERS = os.path.join(STATE, "folders.json")
CURRENT = os.path.join(STATE, "tab")
NO_TUNNEL = f"""browser-remote: no browser on localhost:{PORT}. On the computer with the screen, run:
  terminal-browser open about:blank      # in one pane
  terminal-browser cdp --port {PORT}       # in another, leave it running
  ssh -R {PORT}:127.0.0.1:{PORT} -L {FILES}:127.0.0.1:{FILES} <this machine>"""


class Socket:
    """Just enough of a WebSocket client for the DevTools protocol."""

    def __init__(self, path):
        self.sock = socket.create_connection(("127.0.0.1", PORT), timeout=20)
        self.buffer = b""
        self.next_id = 0
        key = base64.b64encode(os.urandom(16)).decode()
        self.sock.sendall((f"GET {path} HTTP/1.1\r\nHost: 127.0.0.1:{PORT}\r\nUpgrade: websocket\r\n"
                           f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        while b"\r\n\r\n" not in self.buffer:
            self._fill()
        head, self.buffer = self.buffer.split(b"\r\n\r\n", 1)
        if b" 101 " not in head.split(b"\r\n")[0]:
            raise RuntimeError("the browser refused the connection: " + head.decode(errors="replace").split("\r\n")[0])

    def _fill(self):
        data = self.sock.recv(65536)
        if not data:
            raise RuntimeError("the browser closed the connection")
        self.buffer += data

    def _take(self, size):
        while len(self.buffer) < size:
            self._fill()
        data, self.buffer = self.buffer[:size], self.buffer[size:]
        return data

    def _send(self, opcode, data):
        size = len(data)
        head = bytes([0x80 | opcode])
        if size < 126:
            head += bytes([0x80 | size])
        elif size < 65536:
            head += b"\xfe" + struct.pack(">H", size)
        else:
            head += b"\xff" + struct.pack(">Q", size)
        mask = os.urandom(4)
        self.sock.sendall(head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

    def _message(self):
        whole = b""
        while True:
            first, second = self._take(2)
            size = second & 0x7F
            if size == 126:
                size = struct.unpack(">H", self._take(2))[0]
            elif size == 127:
                size = struct.unpack(">Q", self._take(8))[0]
            data = self._take(size)
            opcode = first & 0x0F
            if opcode == 8:
                raise RuntimeError("the browser closed the connection")
            if opcode == 9:
                self._send(10, data)
            elif opcode in (0, 1, 2):
                whole += data
                if first & 0x80:
                    return json.loads(whole)

    def call(self, method, **params):
        self.next_id += 1
        self._send(1, json.dumps({"id": self.next_id, "method": method, "params": params}).encode())
        while True:
            message = self._message()
            if message.get("id") == self.next_id:
                if "error" in message:
                    raise RuntimeError(f"{method}: {message['error'].get('message')}")
                return message["result"]

    def run(self, code):
        result = self.call("Runtime.evaluate", expression=code, returnByValue=True, awaitPromise=True)
        if "exceptionDetails" in result:
            details = result["exceptionDetails"]
            raise RuntimeError(details.get("exception", {}).get("description") or details.get("text"))
        return result["result"].get("value")


def tabs():
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/json/list", timeout=10) as reply:
            return [t for t in json.load(reply) if t.get("type") == "page"]
    except (OSError, ValueError):
        sys.exit(NO_TUNNEL)


def attach(tab):
    return Socket(urllib.parse.urlsplit(tab["webSocketDebuggerUrl"]).path)


def current():
    found = tabs()
    if not found:
        sys.exit("browser-remote: the browser has no open tab")
    try:
        with open(CURRENT) as f:
            wanted = f.read()
    except OSError:
        wanted = ""
    return next((t for t in found if t["id"] == wanted), found[0])


class Handler(http.server.SimpleHTTPRequestHandler):
    def translate_path(self, path):
        name, _, rest = urllib.parse.urlsplit(path).path.lstrip("/").partition("/")
        try:
            with open(FOLDERS) as f:
                self.directory = json.load(f)[name]
        except (OSError, ValueError, KeyError):
            return os.path.join(STATE, "nothing-here")
        return super().translate_path("/" + rest)

    def list_directory(self, path):
        self.send_error(404)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, *args):
        pass


def share(path):
    """Serve the folder of a local file, and return the file's address."""
    folder, name = os.path.split(os.path.realpath(path))
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    try:
        with open(FOLDERS) as f:
            folders = json.load(f)
    except (OSError, ValueError):
        folders = {}
    token = next((k for k, v in folders.items() if v == folder), None)
    if not token:
        token = secrets.token_hex(8)
        folders[token] = folder
        with open(FOLDERS + ".new", "w") as f:
            json.dump(folders, f)
        os.replace(FOLDERS + ".new", FOLDERS)
    url = f"http://localhost:{FILES}/{token}/{urllib.parse.quote(name)}"
    for attempt in range(30):
        try:
            urllib.request.urlopen(url.replace("localhost", "127.0.0.1"), timeout=5).close()
            return url
        except urllib.error.HTTPError:
            sys.exit(f"browser-remote: another program is using port {FILES}; set BROWSER_REMOTE_FILES")
        except OSError:
            if attempt == 0:
                subprocess.Popen([sys.executable, os.path.realpath(__file__), "_serve"], start_new_session=True,
                                 stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(0.1)
    sys.exit("browser-remote: could not start the file server")


def wait_loaded(page):
    for _ in range(100):
        try:
            if page.run("document.readyState") == "complete":
                return
        except RuntimeError:
            pass  # the page is being replaced
        time.sleep(0.1)


def open_page(target):
    found = tabs()
    local = os.path.exists(target)
    if local:
        url = share(target)
    else:
        url = target if "://" in target or target.startswith("about:") else "https://" + target
    tab = next((t for t in found if t["url"].split("#")[0] == url.split("#")[0]), None)
    if tab:
        page = attach(tab)
        page.call("Page.reload")
    else:
        # The control port cannot open tabs, so the page replaces the current one.
        tab = current()
        page = attach(tab)
        page.call("Page.navigate", url=url)
    try:
        page.call("Page.bringToFront")
    except RuntimeError:
        pass
    time.sleep(0.2)
    wait_loaded(page)
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    with open(CURRENT, "w") as f:
        f.write(tab["id"])
    shown = page.run("location.href")
    if shown.startswith("chrome-error:"):
        sys.exit(f"browser-remote: the browser could not load {url}"
                 + (f"\nIs the file tunnel missing? Add -L {FILES}:127.0.0.1:{FILES} to the ssh command." if local else ""))
    print(f"opened {target}")


def shot(selector="", out=""):
    if selector.endswith(".png") and not out:
        selector, out = "", selector
    out = out or os.path.join(STATE, "shot.png")
    page = attach(current())
    options = {}
    if selector:
        box = page.run("(() => { const e = document.querySelector(%s); if (!e) return null;"
                       "e.scrollIntoView({block: 'center', behavior: 'instant'}); const b = e.getBoundingClientRect();"
                       "return [b.x + scrollX - 8, b.y + scrollY - 8, b.width + 16, b.height + 16] })()" % json.dumps(selector))
        if not box:
            sys.exit(f"browser-remote: nothing matches {selector}")
        x, y, width, height = box
        options["clip"] = {"x": max(0, x), "y": max(0, y), "width": width, "height": height, "scale": 1}
        view_width, view_height = page.run("[innerWidth, innerHeight]")
        if height > view_height:  # taller than the screen: lay the page out taller for a moment
            page.call("Emulation.setDeviceMetricsOverride", width=int(view_width), height=int(height) + 40,
                      deviceScaleFactor=0, mobile=False)
            page.run("scrollTo({top: %f, behavior: 'instant'})" % max(0, y - 10))
            time.sleep(0.3)
    try:
        data = page.call("Page.captureScreenshot", format="png", **options)["data"]
    finally:
        if selector:
            page.call("Emulation.clearDeviceMetricsOverride")
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "wb") as f:
        f.write(base64.b64decode(data))
    print(out)


def main(args):
    command, rest = (args[0] if args else ""), args[1:]
    if command == "_serve":
        http.server.ThreadingHTTPServer(("127.0.0.1", FILES), functools.partial(Handler, directory=STATE)).serve_forever()
    elif command == "open" and len(rest) == 1:
        open_page(rest[0])
    elif command == "shot" and len(rest) <= 2:
        shot(*rest)
    elif command == "eval" and len(rest) == 1:
        print(json.dumps(attach(current()).run(rest[0]), ensure_ascii=False))
    elif command == "tabs" and not rest:
        for tab in tabs():
            print(f"{tab['title']}\t{tab['url']}")
    else:
        sys.exit(__doc__.split("\n\nRuns")[0])


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (RuntimeError, OSError) as problem:
        sys.exit(f"browser-remote: {problem}")
