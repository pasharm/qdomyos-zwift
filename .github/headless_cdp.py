"""Headless Chrome driven over the DevTools protocol (CDP) – Python stdlib only, real time.

    from headless_cdp import Browser
    with Browser(chrome, profile, ["--window-size=500,1000"]) as b:
        page = b.open(url)                      # a websocket to the page target
        value = page.wait_for("document.title === 'done' && document.body.innerText", timeout=40)
        png = page.screenshot()                 # bytes of a PNG

Why not --dump-dom with --virtual-time-budget (T-735): with a page full of timers and canvases (the chart
pages of QZ) headless Chrome now and then never ended the virtual time – one variant of the chart check
hung in 2 runs out of 4, a retry did not help. Here the page runs in real time and the caller asks for
what it wants once it is there.

The profile is seeded with headless_chrome.seed_profile (T-621: no blank-password check of Windows).

JS errors (T-922, lesson 1): Browser.open puts a trap on the page before it loads (window.error,
unhandledrejection, console.error); page.js_errors() gives them, and page.close() prints to stderr the ones
nobody read. A scenario that only prints numbers does not hide a half-broken page that way: T-922 ran the
editor of master from a sparse worktree of a test/… build – no chartjs/, MainWSQueueElement undefined, and the
numbers came out without a word. The root of a page is the files of the revision
(check_editor_render.export_ref(clone, ref, dest) or `git archive <rev> src/inner_templates`), not a worktree
of a build.
"""
import base64
import json
import os
import socket
import struct
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

from headless_chrome import NO_EXTENSIONS, seed_profile


class CdpError(Exception):
    pass


class WebSocket:
    """A minimal client: text frames out (masked), text frames in; enough for CDP on 127.0.0.1."""

    def __init__(self, url, timeout=30):
        if not url.startswith("ws://"):
            raise CdpError(f"not a ws:// url: {url}")
        rest = url[len("ws://"):]
        hostport, path = rest.split("/", 1)
        host, port = hostport.rsplit(":", 1)
        self.sock = socket.create_connection((host, int(port)), timeout=timeout)
        key = base64.b64encode(os.urandom(16)).decode()
        req = (f"GET /{path} HTTP/1.1\r\nHost: {hostport}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
               f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n")
        try:
            self.sock.sendall(req.encode())
            head = b""
            while b"\r\n\r\n" not in head:
                chunk = self.sock.recv(4096)
                if not chunk:
                    raise CdpError("websocket handshake: connection closed")
                head += chunk
            status = head.split(b"\r\n", 1)[0]
            if b" 101 " not in status + b" ":
                raise CdpError(f"websocket handshake: {status.decode(errors='replace')}")
        except (CdpError, OSError):
            self.sock.close()
            raise
        self.buf = head.split(b"\r\n\r\n", 1)[1]

    def _read(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise CdpError("websocket closed")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def send(self, text):
        data = text.encode("utf-8")
        head = bytes([0x81])
        n = len(data)
        if n < 126:
            head += bytes([0x80 | n])
        elif n < 65536:
            head += bytes([0x80 | 126]) + struct.pack(">H", n)
        else:
            head += bytes([0x80 | 127]) + struct.pack(">Q", n)
        mask = os.urandom(4)
        self.sock.sendall(head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

    def recv(self):
        """The next text message (continuation frames joined); ping and binary frames are skipped."""
        parts = []
        while True:
            b0, b1 = self._read(2)
            fin, opcode, n = b0 & 0x80, b0 & 0x0F, b1 & 0x7F
            if n == 126:
                n = struct.unpack(">H", self._read(2))[0]
            elif n == 127:
                n = struct.unpack(">Q", self._read(8))[0]
            mask = self._read(4) if b1 & 0x80 else None
            payload = self._read(n)
            if mask:
                payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
            if opcode == 0x8:
                raise CdpError("websocket closed by Chrome")
            if opcode in (0x1, 0x0):
                parts.append(payload)
                if fin:
                    return b"".join(parts).decode("utf-8", errors="replace")

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


ERROR_TRAP = """(function () {
  if (window.__cdpErrors) return;
  window.__cdpErrors = [];
  function text(v) { try { return v && v.stack ? String(v.stack) : String(v); } catch (e) { return '?'; } }
  window.addEventListener('error', function (e) {
    window.__cdpErrors.push('error: ' + (e.message || text(e.error)) + (e.filename ? ' @ ' + e.filename + ':' + e.lineno : ''));
  });
  window.addEventListener('unhandledrejection', function (e) { window.__cdpErrors.push('unhandledrejection: ' + text(e.reason)); });
  var orig = console.error;
  console.error = function () {
    window.__cdpErrors.push('console.error: ' + Array.prototype.map.call(arguments, text).join(' '));
    return orig.apply(console, arguments);
  };
})();"""


class Page:
    def __init__(self, ws_url):
        self.ws = WebSocket(ws_url)
        self.next_id = 0
        self.trapped = False      # Browser.open put ERROR_TRAP on the page
        self.errors_read = False
        self.url = ""

    def call(self, method, params=None, timeout=30):
        self.next_id += 1
        my_id = self.next_id
        self.ws.sock.settimeout(timeout)
        self.ws.send(json.dumps({"id": my_id, "method": method, "params": params or {}}))
        while True:
            msg = json.loads(self.ws.recv())
            if msg.get("id") == my_id:
                if "error" in msg:
                    raise CdpError(f"{method}: {msg['error']}")
                return msg.get("result", {})

    def evaluate(self, expression):
        res = self.call("Runtime.evaluate", {"expression": expression, "returnByValue": True})
        if "exceptionDetails" in res:
            return None
        return res.get("result", {}).get("value")

    def wait_for(self, expression, timeout=40, every=0.25):
        """The value of expression once it is truthy; None after timeout seconds."""
        end = time.time() + timeout
        while time.time() < end:
            value = self.evaluate(expression)
            if value:
                return value
            time.sleep(every)
        return None

    def screenshot(self):
        return base64.b64decode(self.call("Page.captureScreenshot", {"format": "png"})["data"])

    def js_errors(self):
        """The JS errors the trap of Browser.open caught so far (a list of strings); [] without the trap."""
        self.errors_read = True
        if not self.trapped:
            return []
        return self.evaluate("window.__cdpErrors || []") or []

    def close(self):
        """Closes the socket; errors of the trap that nobody read – to stderr first."""
        if self.trapped and not self.errors_read:
            try:
                errors = self.evaluate("window.__cdpErrors || []") or []
            except (CdpError, OSError):
                errors = []
            if errors:
                shown = "; ".join(str(e)[:200] for e in errors[:3])
                print(f"headless_cdp: {len(errors)} JS error(s) on {self.url}: {shown}", file=sys.stderr, flush=True)
        self.ws.close()


def read_port(port_file):
    """The port from DevToolsActivePort; None while it is missing, half-written or locked.

    Chrome on Windows writes the file with an exclusive handle: a read at that moment raises
    PermissionError (errno 13) – T-735 saw it in 1–2 of 32 parallel starts. That is "not yet", not a failure.
    """
    try:
        text = port_file.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    first = text.split("\n", 1)[0].strip()
    return int(first) if first.isdigit() else None


class Browser:
    """Chrome --headless=new with a DevTools port; the port is read from DevToolsActivePort of the profile."""

    def __init__(self, chrome, profile, args=(), start_timeout=20):
        self.profile = Path(profile)
        seed_profile(self.profile)
        port_file = self.profile / "DevToolsActivePort"
        try:
            port_file.unlink()   # one left by an earlier Chrome of this profile names a dead port
        except FileNotFoundError:
            pass
        cmd = [chrome, "--headless=new", "--remote-debugging-port=0", f"--user-data-dir={self.profile}",
               "--no-first-run", "--no-default-browser-check", NO_EXTENSIONS, *args, "about:blank"]
        self.proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        # Any failure from here on closes Chrome: an exception out of __init__ leaves no object for the
        # caller's `with` – T-735 left 64 headless Chrome processes alive that way (a read of the port file
        # raised PermissionError before read_port).
        try:
            end = time.time() + start_timeout
            self.port = None
            while time.time() < end and self.proc.poll() is None:
                port = read_port(port_file)
                if port:
                    self.port = port
                    break
                time.sleep(0.1)
            if not self.port:
                raise CdpError("Chrome did not open its DevTools port")
        except BaseException:
            self.close()
            raise

    def open(self, url):
        """A new tab with url, ERROR_TRAP on it before the page loads; its Page."""
        req = urllib.request.Request(f"http://127.0.0.1:{self.port}/json/new?about:blank", method="PUT")
        with urllib.request.urlopen(req, timeout=20) as r:
            target = json.loads(r.read().decode("utf-8"))
        page = Page(target["webSocketDebuggerUrl"])
        try:
            page.call("Page.enable")
            page.call("Page.addScriptToEvaluateOnNewDocument", {"source": ERROR_TRAP})
            page.trapped = True
            page.url = url
            page.call("Page.navigate", {"url": url})
        except BaseException:
            page.ws.close()
            raise
        return page

    def close(self):
        """Chrome with its child processes: on Windows terminate() ends only the main one."""
        if self.proc.poll() is None and os.name == "nt":
            subprocess.run(["taskkill", "/PID", str(self.proc.pid), "/T", "/F"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                try:
                    self.proc.wait(timeout=10)   # reaped: no ResourceWarning from Popen.__del__
                except subprocess.TimeoutExpired:
                    pass

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
