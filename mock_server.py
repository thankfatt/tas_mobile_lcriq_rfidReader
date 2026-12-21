#!/usr/bin/env python3
"""Server giả lập "ứng dụng bên ngoài" để thử app RFID.

Chạy:  python mock_server.py            (cổng 8000)
       python mock_server.py 9000       (cổng khác)
Sau đó trong app: IP = IP máy tính, cổng 8000, path /api/rfid/scan
"""
import json
import sys
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length).decode("utf-8", errors="replace")
        try:
            data = json.loads(raw)
        except ValueError:
            data = raw
        stamp = datetime.now().strftime("%H:%M:%S")
        print(f"[{stamp}] POST {self.path}  key={self.headers.get('X-API-Key')}")
        print(json.dumps(data, ensure_ascii=False, indent=2))
        body = json.dumps({"ok": True}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
    print(f"Mock server lắng nghe 0.0.0.0:{port} ... (Ctrl+C để dừng)")
    HTTPServer(("0.0.0.0", port), Handler).serve_forever()
