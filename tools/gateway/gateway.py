"""One public address for every DramaFlow backend (standard library only, no extra package).

Cloudflare gives ONE tunnel address; this small gateway listens on one local port and hands each request to the right server:

    /news/...    -> AI News Studio   (port 8001, the /news prefix is removed)
    /shorts/...  -> Shorts Studio    (port 8002, the /shorts prefix is removed)
    /r2r/...     -> Recap to Recap   (port 8003, the /r2r prefix is removed: /r2r/api/recap-to-recap/... -> /api/recap-to-recap/...)
    /orig/...    -> Original Recap Studio (port 8004, the /orig prefix is removed: /orig/api/original-recap/... -> /api/original-recap/...)
    /  /api/...  /assets/...  -> Dhamma Studio Hub (port 7860)
    everything else (/health, /recap, /studio, /tts, ...) -> DramaFlow backend (port 8000)

Headers (x-app-token, PIN, Range, ...) and bodies pass through unchanged, replies are streamed. A server that is not running
gives a 502 with a plain message. Run:  python gateway.py 8080
"""
import http.client
import json
import socket
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORTS = {"df": 8000, "news": 8001, "shorts": 8002, "r2r": 8003, "orig": 8004, "dhamma": 7860}
HOP = {"connection", "keep-alive", "proxy-authenticate", "proxy-authorization", "te", "trailers", "transfer-encoding", "upgrade", "host"}


def route(path):
    """(server name, path for that server) for a request path (query string not included)."""
    for name in ("news", "shorts", "r2r", "orig"):
        prefix = "/" + name
        if path == prefix or path.startswith(prefix + "/"):
            return name, path[len(prefix):] or "/"
    if path == "/" or path.startswith("/api/") or path.startswith("/assets/") or path == "/api":
        return "dhamma", path
    return "df", path


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    ports = PORTS

    def log_message(self, *a):  # quiet
        pass

    def _read_body(self):
        te = (self.headers.get("Transfer-Encoding") or "").lower()
        if "chunked" in te:
            out = bytearray()
            while True:
                size = int(self.rfile.readline().split(b";")[0].strip() or b"0", 16)
                if size == 0:
                    while self.rfile.readline().strip():  # trailers
                        pass
                    break
                out += self.rfile.read(size)
                self.rfile.readline()
            return bytes(out)
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n) if n > 0 else b""

    def _fail(self, code, text):
        data = json.dumps({"detail": text}, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def _proxy(self):
        path, _, query = self.path.partition("?")
        name, up_path = route(path)
        port = self.ports[name]
        body = self._read_body() if self.command in ("POST", "PUT", "PATCH", "DELETE") else b""
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP and k.lower() != "content-length"}
        if body or self.command in ("POST", "PUT", "PATCH"):
            headers["Content-Length"] = str(len(body))
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=None)
        try:
            conn.request(self.command, up_path + ("?" + query if query else ""), body=body or None, headers=headers)
            resp = conn.getresponse()
        except (ConnectionRefusedError, socket.timeout, OSError):
            conn.close()
            self._fail(502, f"{name} server (port {port}) မလည်ပတ်ဘူး — Colab Launcher cell မှာ START ပြီး ပြန် run ပါ")
            return
        try:
            self.send_response(resp.status, resp.reason)
            length = resp.getheader("Content-Length")
            for k, v in resp.getheaders():
                if k.lower() not in HOP and k.lower() != "content-length":
                    self.send_header(k, v)
            chunked = length is None and self.command != "HEAD" and resp.status not in (204, 304)
            if length is not None:
                self.send_header("Content-Length", length)
            elif chunked:
                self.send_header("Transfer-Encoding", "chunked")
            else:
                self.send_header("Content-Length", "0")
            self.end_headers()
            if self.command == "HEAD":
                return
            while True:
                block = resp.read(64 * 1024)
                if not block:
                    break
                if chunked:
                    self.wfile.write(b"%x\r\n" % len(block) + block + b"\r\n")
                else:
                    self.wfile.write(block)
            if chunked:
                self.wfile.write(b"0\r\n\r\n")
            self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True
        finally:
            conn.close()

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = _proxy

    def do_OPTIONS(self):
        self._proxy()


def make_server(port, ports=None):
    handler = type("H", (Handler,), {"ports": ports or PORTS})
    srv = ThreadingHTTPServer(("127.0.0.1", port), handler)
    srv.daemon_threads = True
    return srv


if __name__ == "__main__":
    p = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    print(f"gateway on 127.0.0.1:{p}", flush=True)
    make_server(p).serve_forever()
