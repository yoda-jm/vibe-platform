"""Counts visits. The total is kept in DATA_DIR and survives new deployments."""
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

FILE = Path(os.environ.get("DATA_DIR", "/app/data")) / "visits.txt"


class Counter(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/":
            self.send_error(404)
            return
        total = int(FILE.read_text()) + 1 if FILE.exists() else 1
        FILE.write_text(str(total))
        page = f"<!DOCTYPE html><meta charset=utf-8><title>Counter</title><h1>Visits: {total}</h1>"
        body = page.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    FILE.parent.mkdir(parents=True, exist_ok=True)
    HTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8080"))), Counter).serve_forever()
