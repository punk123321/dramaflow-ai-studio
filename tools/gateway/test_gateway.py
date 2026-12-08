"""Tests for gateway.py: routing and a real round trip through the gateway to small fake servers (standard library only)."""
import http.client
import json
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.dirname(__file__))
import gateway  # noqa: E402


def test_route():
    assert gateway.route("/health") == ("df", "/health")
    assert gateway.route("/recap/jobs/1") == ("df", "/recap/jobs/1")
    assert gateway.route("/dhamma/url") == ("df", "/dhamma/url")
    assert gateway.route("/news/jobs") == ("news", "/jobs")
    assert gateway.route("/news") == ("news", "/")
    assert gateway.route("/newsletter") == ("df", "/newsletter")
    assert gateway.route("/shorts/status/ab") == ("shorts", "/status/ab")
    assert gateway.route("/r2r/api/recap-to-recap/status/j1") == ("r2r", "/api/recap-to-recap/status/j1")
    assert gateway.route("/r2r/health") == ("r2r", "/health")
    assert gateway.route("/r2rx") == ("df", "/r2rx")
    assert gateway.route("/orig/api/original-recap/status/j1") == ("orig", "/api/original-recap/status/j1")
    assert gateway.route("/orig/health") == ("orig", "/health")
    assert gateway.route("/original") == ("df", "/original")
    assert gateway.route("/api/original-recap/status/j1")[0] == "dhamma"
    # without the prefix the same path still belongs to Dhamma (/api/...), so the app must use the /r2r address
    assert gateway.route("/api/recap-to-recap/status/j1")[0] == "dhamma"
    assert gateway.route("/") == ("dhamma", "/")
    assert gateway.route("/api/health") == ("dhamma", "/api/health")
    assert gateway.route("/assets/bg_1.jpg") == ("dhamma", "/assets/bg_1.jpg")
    assert gateway.route("/apiary") == ("df", "/apiary")


def _fake(name):
    class H(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *a):
            pass

        def _reply(self):
            n = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(n) if n else b""
            if self.path.startswith("/stream"):
                self.send_response(200)
                self.send_header("Transfer-Encoding", "chunked")
                self.end_headers()
                for part in (b"abc", b"defg"):
                    self.wfile.write(b"%x\r\n" % len(part) + part + b"\r\n")
                self.wfile.write(b"0\r\n\r\n")
                return
            out = json.dumps({"server": name, "method": self.command, "path": self.path, "token": self.headers.get("x-app-token"), "body": body.decode()}).encode()
            self.send_response(201 if self.command == "POST" else 200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(out)))
            self.end_headers()
            self.wfile.write(out)

        do_GET = do_POST = do_DELETE = _reply

    srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv


def test_round_trip():
    fakes = {n: _fake(n) for n in ("df", "news", "shorts", "r2r", "orig", "dhamma")}
    ports = {n: s.server_address[1] for n, s in fakes.items()}
    ports["news"] = ports["news"]
    gw = gateway.make_server(0, ports)
    threading.Thread(target=gw.serve_forever, daemon=True).start()
    gp = gw.server_address[1]

    def call(method, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", gp, timeout=5)
        c.request(method, path, body=body, headers=headers or {})
        r = c.getresponse()
        data = r.read()
        c.close()
        return r.status, data

    st, data = call("GET", "/health")
    assert st == 200 and json.loads(data)["server"] == "df"
    st, data = call("POST", "/news/jobs?x=1", body=b'{"a":1}', headers={"x-app-token": "T", "Content-Type": "application/json"})
    j = json.loads(data)
    assert st == 201 and j["server"] == "news" and j["path"] == "/jobs?x=1" and j["token"] == "T" and j["body"] == '{"a":1}'
    st, data = call("GET", "/shorts/health")
    assert json.loads(data) == {"server": "shorts", "method": "GET", "path": "/health", "token": None, "body": ""}
    st, data = call("POST", "/r2r/api/recap-to-recap/render", body=b"{}", headers={"ngrok-skip-browser-warning": "true"})
    j = json.loads(data)
    assert j["server"] == "r2r" and j["path"] == "/api/recap-to-recap/render"
    st, data = call("POST", "/orig/api/original-recap/render", body=b"{}", headers={"ngrok-skip-browser-warning": "true"})
    j = json.loads(data)
    assert j["server"] == "orig" and j["path"] == "/api/original-recap/render"
    st, data = call("GET", "/api/exports")
    assert json.loads(data)["server"] == "dhamma" and json.loads(data)["path"] == "/api/exports"
    st, data = call("DELETE", "/api/exports/a%20b.mp4")
    assert json.loads(data)["path"] == "/api/exports/a%20b.mp4"
    # a chunked reply from a server is passed on whole
    st, data = call("GET", "/stream")
    assert st == 200 and data == b"abcdefg"
    # big body
    big = b"x" * 3_000_000
    st, data = call("POST", "/recap/jobs", body=big)
    assert len(json.loads(data)["body"]) == len(big)
    gw.shutdown()
    for s in fakes.values():
        s.shutdown()


def test_server_down_is_a_502():
    gw = gateway.make_server(0, {"df": 1, "news": 1, "shorts": 1, "r2r": 1, "orig": 1, "dhamma": 1})
    threading.Thread(target=gw.serve_forever, daemon=True).start()
    c = http.client.HTTPConnection("127.0.0.1", gw.server_address[1], timeout=5)
    c.request("GET", "/shorts/health")
    r = c.getresponse()
    body = json.loads(r.read())
    assert r.status == 502 and "shorts" in body["detail"]
    gw.shutdown()
