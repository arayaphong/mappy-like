#!/usr/bin/env python3
"""Relays requests from this machine to https://build.defold.com through the proxy of HTTPS_PROXY,
which bob's own client ignores. Used by tools/defold/android-engine.sh.

    python3 tools/defold/build-server-relay.py PORT_FILE     writes the port it listens on
"""

import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

SERVER = "https://build.defold.com"
HOP = {"host", "connection", "transfer-encoding", "content-length", "accept-encoding", "expect", "server", "date"}


class Relay(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def body(self):
        if "chunked" not in self.headers.get("Transfer-Encoding", ""):
            return self.rfile.read(int(self.headers.get("Content-Length") or 0))
        data = b""
        while True:
            size = int(self.rfile.readline().split(b";")[0], 16)
            data += self.rfile.read(size)
            self.rfile.readline()
            if size == 0:
                return data

    def relay(self):
        data = self.body()
        request = urllib.request.Request(SERVER + self.path, data=data if self.command == "POST" else None,
                                         headers={k: v for k, v in self.headers.items() if k.lower() not in HOP},
                                         method=self.command)
        try:
            answer = urllib.request.urlopen(request, timeout=300)
        except urllib.error.HTTPError as error:
            answer = error
        content = answer.read()
        self.send_response(answer.status)
        for name, value in answer.headers.items():
            if name.lower() not in HOP:
                self.send_header(name, value)
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    do_GET = do_POST = relay

    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Relay)
Path(sys.argv[1]).write_text(str(server.server_port))
server.serve_forever()
